using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Text;
using System.Text.RegularExpressions;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;
using Svg.Pathing;

namespace Svg.Skia;

internal static partial class SvgSceneTextCompiler
{

    private static void AddCachedTextPathGeometry(
        TextPathGeometryCacheKey cacheKey,
        SvgPath? svgPath,
        SKPath skPath,
        SKRect geometryBounds,
        List<PathSample> pathSamples,
        float pathLength,
        bool isClosedLoop)
    {
        lock (s_textPathGeometryCacheLock)
        {
            if (s_textPathGeometryCache.ContainsKey(cacheKey))
            {
                return;
            }

            s_textPathGeometryCache[cacheKey] = new TextPathGeometryCacheEntry(
                svgPath,
                skPath,
                geometryBounds,
                pathSamples,
                pathLength,
                isClosedLoop);
            s_textPathGeometryCacheOrder.Enqueue(cacheKey);

            while (s_textPathGeometryCache.Count > TextPathGeometryCacheLimit &&
                   s_textPathGeometryCacheOrder.Count > 0)
            {
                s_textPathGeometryCache.Remove(s_textPathGeometryCacheOrder.Dequeue());
            }
        }
    }

    private static long CreateReferencedElementGeometrySignature(SvgElement referencedElement)
    {
        var signature = MixSignature(17, referencedElement.GetType().FullName);
        signature = referencedElement switch
        {
            SvgPath svgPath => MixSvgPathGeometrySignature(signature, svgPath),
            SvgRectangle svgRectangle => MixSvgRectangleGeometrySignature(signature, svgRectangle),
            SvgCircle svgCircle => MixSvgCircleGeometrySignature(signature, svgCircle),
            SvgEllipse svgEllipse => MixSvgEllipseGeometrySignature(signature, svgEllipse),
            SvgLine svgLine => MixSvgLineGeometrySignature(signature, svgLine),
            SvgPolyline svgPolyline => MixSvgPolylineGeometrySignature(signature, svgPolyline),
            SvgPolygon svgPolygon => MixSvgPolygonGeometrySignature(signature, svgPolygon),
            _ => signature
        };

        return signature;
    }

    private static long MixSvgPathGeometrySignature(long signature, SvgPath svgPath)
    {
        signature = MixSignature(signature, (int)svgPath.FillRule);
        signature = MixSignature(signature, svgPath.PathLength);
        signature = MixPathSegmentListGeometrySignature(signature, GetRawPathData(svgPath) ?? svgPath.PathData);
        signature = MixCascadedCssPropertySignature(signature, svgPath, "d");
        return signature;
    }

    private static SvgPathSegmentList? GetRawPathData(SvgPath svgPath)
    {
        return svgPath.Attributes.TryGetValue("d", out var pathData) && pathData is SvgPathSegmentList segments
            ? segments
            : null;
    }

    private static long MixSvgRectangleGeometrySignature(long signature, SvgRectangle svgRectangle)
    {
        signature = MixPathBasedGeometrySignature(signature, svgRectangle);
        signature = MixGeometryUnitPropertySignature(signature, svgRectangle, "x", svgRectangle.X);
        signature = MixGeometryUnitPropertySignature(signature, svgRectangle, "y", svgRectangle.Y);
        signature = MixGeometryUnitPropertySignature(signature, svgRectangle, "width", svgRectangle.Width);
        signature = MixGeometryUnitPropertySignature(signature, svgRectangle, "height", svgRectangle.Height);
        signature = MixGeometryUnitPropertySignature(signature, svgRectangle, "rx", svgRectangle.CornerRadiusX);
        signature = MixGeometryUnitPropertySignature(signature, svgRectangle, "ry", svgRectangle.CornerRadiusY);
        return signature;
    }

    private static long MixSvgCircleGeometrySignature(long signature, SvgCircle svgCircle)
    {
        signature = MixPathBasedGeometrySignature(signature, svgCircle);
        signature = MixGeometryUnitPropertySignature(signature, svgCircle, "cx", svgCircle.CenterX);
        signature = MixGeometryUnitPropertySignature(signature, svgCircle, "cy", svgCircle.CenterY);
        signature = MixGeometryUnitPropertySignature(signature, svgCircle, "r", svgCircle.Radius);
        return signature;
    }

    private static long MixSvgEllipseGeometrySignature(long signature, SvgEllipse svgEllipse)
    {
        signature = MixPathBasedGeometrySignature(signature, svgEllipse);
        signature = MixGeometryUnitPropertySignature(signature, svgEllipse, "cx", svgEllipse.CenterX);
        signature = MixGeometryUnitPropertySignature(signature, svgEllipse, "cy", svgEllipse.CenterY);
        signature = MixGeometryUnitPropertySignature(signature, svgEllipse, "rx", svgEllipse.RadiusX);
        signature = MixGeometryUnitPropertySignature(signature, svgEllipse, "ry", svgEllipse.RadiusY);
        return signature;
    }

    private static long MixSvgLineGeometrySignature(long signature, SvgLine svgLine)
    {
        signature = MixPathBasedGeometrySignature(signature, svgLine);
        signature = MixGeometryUnitPropertySignature(signature, svgLine, "x1", svgLine.StartX);
        signature = MixGeometryUnitPropertySignature(signature, svgLine, "y1", svgLine.StartY);
        signature = MixGeometryUnitPropertySignature(signature, svgLine, "x2", svgLine.EndX);
        signature = MixGeometryUnitPropertySignature(signature, svgLine, "y2", svgLine.EndY);
        return signature;
    }

    private static long MixSvgPolylineGeometrySignature(long signature, SvgPolyline svgPolyline)
    {
        signature = MixPathBasedGeometrySignature(signature, svgPolyline);
        return MixPointCollectionSignature(signature, svgPolyline.Points);
    }

    private static long MixSvgPolygonGeometrySignature(long signature, SvgPolygon svgPolygon)
    {
        signature = MixPathBasedGeometrySignature(signature, svgPolygon);
        return MixPointCollectionSignature(signature, svgPolygon.Points);
    }

    private static long MixPathBasedGeometrySignature(long signature, SvgElement element)
    {
        signature = MixSignature(signature, element switch
        {
            SvgPath svgPath => (int)svgPath.FillRule,
            SvgRectangle svgRectangle => (int)svgRectangle.FillRule,
            SvgCircle svgCircle => (int)svgCircle.FillRule,
            SvgEllipse svgEllipse => (int)svgEllipse.FillRule,
            SvgLine svgLine => (int)svgLine.FillRule,
            SvgPolyline svgPolyline => (int)svgPolyline.FillRule,
            SvgPolygon svgPolygon => (int)svgPolygon.FillRule,
            _ => (int)SvgFillRule.NonZero
        });

        signature = MixSignature(signature, element switch
        {
            SvgPath svgPath => svgPath.PathLength,
            SvgRectangle svgRectangle => svgRectangle.PathLength,
            SvgCircle svgCircle => svgCircle.PathLength,
            SvgEllipse svgEllipse => svgEllipse.PathLength,
            SvgLine svgLine => svgLine.PathLength,
            SvgPolyline svgPolyline => svgPolyline.PathLength,
            SvgPolygon svgPolygon => svgPolygon.PathLength,
            _ => 0f
        });
        return signature;
    }

    private static long MixGeometryUnitPropertySignature(long signature, SvgElement element, string propertyName, SvgUnit fallback)
    {
        signature = MixSignature(signature, fallback.Type.GetHashCode());
        signature = MixSignature(signature, fallback.Value);
        signature = MixSignature(signature, fallback.IsEmpty ? 1 : 0);
        return MixComputedPropertySignature(signature, element, propertyName);
    }

    private static long MixCascadedCssPropertySignature(long signature, SvgElement element, string propertyName)
    {
        if (element.TryGetOwnCascadedCssDeclarationValue(propertyName, out var ownCssValue))
        {
            signature = MixSignature(signature, 1);
            signature = MixSignature(signature, ownCssValue);
            if (string.Equals(ownCssValue.Trim(), "inherit", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(ownCssValue.Trim(), "unset", StringComparison.OrdinalIgnoreCase))
            {
                signature = MixComputedStylePropertySignature(signature, element, propertyName);
            }
        }
        else
        {
            signature = MixSignature(signature, 0);
        }

        return signature;
    }

    private static long MixComputedPropertySignature(long signature, SvgElement element, string propertyName)
    {
        if (element.TryGetAttribute(propertyName, out var attributeValue))
        {
            signature = MixSignature(signature, 1);
            signature = MixSignature(signature, attributeValue);
        }
        else
        {
            signature = MixSignature(signature, 0);
        }

        if (element.TryGetOwnCascadedCssDeclarationValue(propertyName, out var ownCssValue))
        {
            signature = MixSignature(signature, 1);
            signature = MixSignature(signature, ownCssValue);
            if (string.Equals(ownCssValue.Trim(), "inherit", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(ownCssValue.Trim(), "unset", StringComparison.OrdinalIgnoreCase))
            {
                signature = MixComputedStylePropertySignature(signature, element, propertyName);
            }
        }
        else
        {
            signature = MixSignature(signature, 0);
        }

        return signature;
    }

    private static long MixComputedStylePropertySignature(long signature, SvgElement element, string propertyName)
    {
        if (element.ComputedStyle.TryGetPropertyValue(propertyName, out var computedValue))
        {
            signature = MixSignature(signature, 1);
            signature = MixSignature(signature, computedValue);
        }
        else
        {
            signature = MixSignature(signature, 0);
        }

        return signature;
    }

    private static long CreatePathSegmentListGeometrySignature(SvgPathSegmentList pathData)
    {
        return MixPathSegmentListGeometrySignature(23, pathData);
    }

    private static long MixPathSegmentListGeometrySignature(long signature, SvgPathSegmentList? pathData)
    {
        if (pathData is null)
        {
            return MixSignature(signature, 0);
        }

        signature = MixSignature(signature, pathData.Count);
        for (var i = 0; i < pathData.Count; i++)
        {
            signature = MixPathSegmentSignature(signature, pathData[i]);
        }

        return signature;
    }

    private static long MixPathSegmentSignature(long signature, SvgPathSegment segment)
    {
        signature = segment switch
        {
            SvgMoveToSegment => MixSignature(signature, 1),
            SvgLineSegment => MixSignature(signature, 2),
            SvgCubicCurveSegment => MixSignature(signature, 3),
            SvgQuadraticCurveSegment => MixSignature(signature, 4),
            SvgArcSegment => MixSignature(signature, 5),
            SvgClosePathSegment => MixSignature(signature, 6),
            _ => MixSignature(signature, segment.GetType().FullName)
        };

        signature = MixSignature(signature, segment.IsRelative ? 1 : 0);
        signature = MixPointSignature(signature, segment.End);
        signature = segment switch
        {
            SvgCubicCurveSegment cubic => MixPointSignature(MixPointSignature(signature, cubic.FirstControlPoint), cubic.SecondControlPoint),
            SvgQuadraticCurveSegment quadratic => MixPointSignature(signature, quadratic.ControlPoint),
            SvgArcSegment arc => MixArcSegmentSignature(signature, arc),
            _ => signature
        };
        return signature;
    }

    private static long MixArcSegmentSignature(long signature, SvgArcSegment arc)
    {
        signature = MixSignature(signature, arc.RadiusX);
        signature = MixSignature(signature, arc.RadiusY);
        signature = MixSignature(signature, arc.Angle);
        signature = MixSignature(signature, (int)arc.Sweep);
        signature = MixSignature(signature, (int)arc.Size);
        return signature;
    }

    private static long MixPointCollectionSignature(long signature, SvgPointCollection? points)
    {
        if (points is null)
        {
            return MixSignature(signature, 0);
        }

        signature = MixSignature(signature, points.Count);
        for (var i = 0; i < points.Count; i++)
        {
            signature = MixSignature(signature, points[i].Type.GetHashCode());
            signature = MixSignature(signature, points[i].Value);
            signature = MixSignature(signature, points[i].IsEmpty ? 1 : 0);
        }

        return signature;
    }

    private static long MixPointSignature(long signature, System.Drawing.PointF point)
    {
        signature = MixSignature(signature, point.X);
        signature = MixSignature(signature, point.Y);
        return signature;
    }

    private static long MixSignature(long signature, string? value)
    {
        if (value is null)
        {
            return MixSignature(signature, 0);
        }

        signature = MixSignature(signature, value.Length);
        for (var i = 0; i < value.Length; i++)
        {
            signature = MixSignature(signature, value[i]);
        }

        return signature;
    }

    private static long MixSignature(long signature, float value)
    {
        return MixSignature(signature, value.GetHashCode());
    }

    private static long MixSignature(long signature, int value)
    {
        unchecked
        {
            return (signature * 397L) ^ (uint)value;
        }
    }

    private static int CombineHash(int hash, int value)
    {
        unchecked
        {
            return (hash * 397) ^ value;
        }
    }

    private static bool MatrixEquals(SKMatrix left, SKMatrix right)
    {
        return left.ScaleX == right.ScaleX &&
               left.SkewX == right.SkewX &&
               left.TransX == right.TransX &&
               left.SkewY == right.SkewY &&
               left.ScaleY == right.ScaleY &&
               left.TransY == right.TransY &&
               left.Persp0 == right.Persp0 &&
               left.Persp1 == right.Persp1 &&
               left.Persp2 == right.Persp2;
    }

    private static bool TryResolveTextPathGeometry(
        SvgTextPath svgTextPath,
        SKRect viewport,
        out SvgPath? svgPath,
        out SKPath skPath,
        out SKRect geometryBounds,
        out List<PathSample> pathSamples,
        out float pathLength,
        out bool isClosedLoop)
    {
        if (!TryCreateTextPathGeometryCacheKey(
                svgTextPath,
                viewport,
                out var cacheKey,
                out var referencedElement,
                out svgPath,
                out var referencedVisualElement,
                out var transform,
                out var samplingScale))
        {
            skPath = new SKPath();
            geometryBounds = SKRect.Empty;
            pathSamples = new List<PathSample>();
            pathLength = 0f;
            isClosedLoop = false;
            return false;
        }

        if (TryGetCachedTextPathGeometry(
                cacheKey,
                out svgPath,
                out skPath,
                out geometryBounds,
                out pathSamples,
                out pathLength,
                out isClosedLoop))
        {
            return true;
        }

        if (HasInlineTextPathGeometry(svgTextPath))
        {
            skPath = svgTextPath.PathData.ToPath(SvgFillRule.NonZero) ?? new SKPath();
        }
        else
        {
            skPath = referencedElement is not null &&
                     SvgSceneCompiler.TryGetDirectVisualPath(referencedElement, viewport, out var referencedPath) &&
                     referencedPath is not null
                ? referencedPath
                : new SKPath();
        }

        geometryBounds = SKRect.Empty;
        pathSamples = new List<PathSample>();
        pathLength = 0f;
        isClosedLoop = false;
        if (skPath.IsEmpty)
        {
            return false;
        }

        pathSamples = BuildPathSamples(skPath, samplingScale);
        if (pathSamples.Count < 2)
        {
            return false;
        }

        if (!IsIdentityTransform(transform))
        {
            pathSamples = TransformPathSamples(pathSamples, transform);
        }

        pathLength = pathSamples[pathSamples.Count - 1].Distance;
        if (TryGetAuthorPathLength(svgPath ?? referencedVisualElement, out var authorPathLength))
        {
            pathSamples = ScalePathSampleDistances(pathSamples, authorPathLength);
            pathLength = authorPathLength;
        }

        if (svgTextPath.Side == SvgTextPathSide.Right)
        {
            pathSamples = ReversePathSamples(pathSamples);
            pathLength = pathSamples[pathSamples.Count - 1].Distance;
        }

        isClosedLoop = IsSingleClosedSubpath(pathSamples);
        geometryBounds = GetPathSampleBounds(pathSamples);
        if (pathLength <= 0f)
        {
            return false;
        }

        AddCachedTextPathGeometry(
            cacheKey,
            svgPath,
            skPath,
            geometryBounds,
            pathSamples,
            pathLength,
            isClosedLoop);
        return true;
    }

    private static SKMatrix GetTextPathReferenceTransform(SvgVisualElement? svgVisualElement)
    {
        return svgVisualElement is { Transforms.Count: > 0 }
            ? TransformsService.ToMatrix(svgVisualElement.Transforms)
            : SKMatrix.Identity;
    }

    private static float GetTextPathSamplingScale(SvgTextPath svgTextPath, SKMatrix referenceTransform)
    {
        var scale = GetTransformMaxScale(referenceTransform);
        for (SvgElement? current = svgTextPath; current is not null; current = current.Parent)
        {
            if (current is SvgVisualElement { Transforms.Count: > 0 } visualElement)
            {
                scale *= GetTransformMaxScale(TransformsService.ToMatrix(visualElement.Transforms));
            }
        }

        return NormalizeTextPathSamplingScale(scale);
    }

    private static float GetTransformMaxScale(SKMatrix matrix)
    {
        if (IsIdentityTransform(matrix))
        {
            return 1f;
        }

        var scaleX = (float)Math.Sqrt((matrix.ScaleX * matrix.ScaleX) + (matrix.SkewY * matrix.SkewY));
        var scaleY = (float)Math.Sqrt((matrix.SkewX * matrix.SkewX) + (matrix.ScaleY * matrix.ScaleY));
        var scale = Math.Max(scaleX, scaleY);
        return scale > 0f ? scale : 1f;
    }

    private static bool IsIdentityTransform(SKMatrix matrix)
    {
        return matrix.ScaleX == SKMatrix.Identity.ScaleX &&
               matrix.SkewX == SKMatrix.Identity.SkewX &&
               matrix.TransX == SKMatrix.Identity.TransX &&
               matrix.SkewY == SKMatrix.Identity.SkewY &&
               matrix.ScaleY == SKMatrix.Identity.ScaleY &&
               matrix.TransY == SKMatrix.Identity.TransY &&
               matrix.Persp0 == SKMatrix.Identity.Persp0 &&
               matrix.Persp1 == SKMatrix.Identity.Persp1 &&
               matrix.Persp2 == SKMatrix.Identity.Persp2;
    }

    private static List<PathSample> TransformPathSamples(IReadOnlyList<PathSample> pathSamples, SKMatrix transform)
    {
        var transformed = new List<PathSample>(pathSamples.Count);
        var totalDistance = 0f;
        for (var i = 0; i < pathSamples.Count; i++)
        {
            var mappedPoint = transform.MapPoint(pathSamples[i].Point);
            if (i > 0 && !pathSamples[i].StartsSubpath)
            {
                totalDistance += Distance(transformed[i - 1].Point, mappedPoint);
            }

            transformed.Add(new PathSample(mappedPoint, totalDistance, pathSamples[i].StartsSubpath, pathSamples[i].ClosesSubpath));
        }

        return transformed;
    }

    private static List<PathSample> ReversePathSamples(IReadOnlyList<PathSample> pathSamples)
    {
        var reversed = new List<PathSample>(pathSamples.Count);
        if (pathSamples.Count == 0)
        {
            return reversed;
        }

        var totalDistance = pathSamples[pathSamples.Count - 1].Distance;
        var isClosedLoop = IsSingleClosedSubpath(pathSamples);
        for (var i = pathSamples.Count - 1; i >= 0; i--)
        {
            var startsSubpath = i < pathSamples.Count - 1 && pathSamples[i + 1].StartsSubpath;
            var closesSubpath = isClosedLoop && i == 0;
            reversed.Add(new PathSample(
                pathSamples[i].Point,
                totalDistance - pathSamples[i].Distance,
                startsSubpath,
                closesSubpath));
        }

        return reversed;
    }
}

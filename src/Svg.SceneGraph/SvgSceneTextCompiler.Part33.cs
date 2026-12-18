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

    private static List<PathSample> BuildPathSamples(SKPath path, float samplingScale = 1f)
    {
        var samples = new List<PathSample>(EstimatePathSampleCapacity(path, samplingScale));
        if (path.Commands is null || path.Commands.Count == 0)
        {
            return samples;
        }

        samplingScale = NormalizeTextPathSamplingScale(samplingScale);
        var current = default(SKPoint);
        var figureStart = default(SKPoint);
        var hasCurrent = false;
        var totalDistance = 0f;

        void AppendSample(SKPoint next)
        {
            if (!hasCurrent)
            {
                current = next;
                figureStart = next;
                samples.Add(new PathSample(next, totalDistance, false, false));
                hasCurrent = true;
                return;
            }

            totalDistance += Distance(current, next);
            current = next;
            samples.Add(new PathSample(next, totalDistance, false, false));
        }

        void MoveToSample(SKPoint next)
        {
            current = next;
            figureStart = next;
            samples.Add(new PathSample(current, totalDistance, samples.Count > 0, false));
            hasCurrent = true;
        }

        void CloseCurrentSample()
        {
            totalDistance += Distance(current, figureStart);
            current = figureStart;
            samples.Add(new PathSample(figureStart, totalDistance, false, true));
        }

        void AppendEllipseSamples(float cx, float cy, float rx, float ry)
        {
            if (rx <= 0f || ry <= 0f)
            {
                return;
            }

            var steps = ResolveTextPathFixedSteps(MaxEllipseSteps, samplingScale, MaxEllipseSteps, MaxTextPathCurveSteps);
            MoveToSample(new SKPoint(cx + rx, cy));
            for (var step = 1; step <= steps; step++)
            {
                var radians = step * (2f * (float)Math.PI / steps);
                AppendSample(new SKPoint(
                    cx + (rx * (float)Math.Cos(radians)),
                    cy + (ry * (float)Math.Sin(radians))));
            }

            samples[samples.Count - 1] = samples[samples.Count - 1] with
            {
                ClosesSubpath = true
            };
        }

        void AppendRoundRectSamples(SKRect rect, float rx, float ry)
        {
            if (rect.Width <= 0f || rect.Height <= 0f)
            {
                return;
            }

            rx = Math.Min(Math.Abs(rx), rect.Width / 2f);
            ry = Math.Min(Math.Abs(ry), rect.Height / 2f);
            if (rx <= 0f || ry <= 0f)
            {
                MoveToSample(rect.TopLeft);
                AppendSample(rect.TopRight);
                AppendSample(rect.BottomRight);
                AppendSample(rect.BottomLeft);
                CloseCurrentSample();
                return;
            }

            var arcSteps = ResolveTextPathFixedSteps(32, samplingScale, 32, MaxTextPathCurveSteps);

            void AppendCorner(float cx, float cy, float startRadians, float sweepRadians)
            {
                for (var step = 1; step <= arcSteps; step++)
                {
                    var radians = startRadians + (sweepRadians * step / arcSteps);
                    AppendSample(new SKPoint(
                        cx + (rx * (float)Math.Cos(radians)),
                        cy + (ry * (float)Math.Sin(radians))));
                }
            }

            MoveToSample(new SKPoint(rect.Left + rx, rect.Top));
            AppendSample(new SKPoint(rect.Right - rx, rect.Top));
            AppendCorner(rect.Right - rx, rect.Top + ry, -0.5f * (float)Math.PI, 0.5f * (float)Math.PI);
            AppendSample(new SKPoint(rect.Right, rect.Bottom - ry));
            AppendCorner(rect.Right - rx, rect.Bottom - ry, 0f, 0.5f * (float)Math.PI);
            AppendSample(new SKPoint(rect.Left + rx, rect.Bottom));
            AppendCorner(rect.Left + rx, rect.Bottom - ry, 0.5f * (float)Math.PI, 0.5f * (float)Math.PI);
            AppendSample(new SKPoint(rect.Left, rect.Top + ry));
            AppendCorner(rect.Left + rx, rect.Top + ry, (float)Math.PI, 0.5f * (float)Math.PI);
            CloseCurrentSample();
        }

        for (var i = 0; i < path.Commands.Count; i++)
        {
            switch (path.Commands[i])
            {
                case MoveToPathCommand moveTo:
                    current = new SKPoint(moveTo.X, moveTo.Y);
                    figureStart = current;
                    samples.Add(new PathSample(current, totalDistance, true, false));
                    hasCurrent = true;
                    break;

                case LineToPathCommand lineTo when hasCurrent:
                    AppendSample(new SKPoint(lineTo.X, lineTo.Y));
                    break;

                case QuadToPathCommand quadTo when hasCurrent:
                    {
                        var start = current;
                        var control = new SKPoint(quadTo.X0, quadTo.Y0);
                        var end = new SKPoint(quadTo.X1, quadTo.Y1);
                        var steps = ResolveTextPathCurveSteps(ApproximateQuadraticLength(start, control, end), samplingScale, 96);
                        for (var step = 1; step <= steps; step++)
                        {
                            AppendSample(EvaluateQuadratic(start, control, end, step / (float)steps));
                        }
                    }
                    break;

                case CubicToPathCommand cubicTo when hasCurrent:
                    {
                        var start = current;
                        var control1 = new SKPoint(cubicTo.X0, cubicTo.Y0);
                        var control2 = new SKPoint(cubicTo.X1, cubicTo.Y1);
                        var end = new SKPoint(cubicTo.X2, cubicTo.Y2);
                        var steps = ResolveTextPathCurveSteps(ApproximateCubicLength(start, control1, control2, end), samplingScale, 128);
                        for (var step = 1; step <= steps; step++)
                        {
                            AppendSample(EvaluateCubic(start, control1, control2, end, step / (float)steps));
                        }
                    }
                    break;

                case ArcToPathCommand arcTo when hasCurrent:
                    if (!TryAppendArcSamples(current, arcTo, samplingScale, AppendSample))
                    {
                        AppendSample(new SKPoint(arcTo.X, arcTo.Y));
                    }

                    break;

                case ClosePathCommand _ when hasCurrent:
                    CloseCurrentSample();
                    break;

                case AddRectPathCommand addRect:
                    if (addRect.Rect.Width > 0f && addRect.Rect.Height > 0f)
                    {
                        MoveToSample(addRect.Rect.TopLeft);
                        AppendSample(addRect.Rect.TopRight);
                        AppendSample(addRect.Rect.BottomRight);
                        AppendSample(addRect.Rect.BottomLeft);
                        CloseCurrentSample();
                    }

                    break;

                case AddRoundRectPathCommand addRoundRect:
                    AppendRoundRectSamples(addRoundRect.Rect, addRoundRect.Rx, addRoundRect.Ry);
                    break;

                case AddOvalPathCommand addOval:
                    AppendEllipseSamples(
                        (addOval.Rect.Left + addOval.Rect.Right) / 2f,
                        (addOval.Rect.Top + addOval.Rect.Bottom) / 2f,
                        addOval.Rect.Width / 2f,
                        addOval.Rect.Height / 2f);
                    break;

                case AddCirclePathCommand addCircle:
                    AppendEllipseSamples(addCircle.X, addCircle.Y, Math.Abs(addCircle.Radius), Math.Abs(addCircle.Radius));
                    break;

                case AddPolyPathCommand addPoly when addPoly.Points is { Count: > 0 } points:
                    MoveToSample(points[0]);
                    for (var pointIndex = 1; pointIndex < points.Count; pointIndex++)
                    {
                        AppendSample(points[pointIndex]);
                    }

                    if (addPoly.Close)
                    {
                        CloseCurrentSample();
                    }

                    break;
            }
        }

        return samples;
    }

    private static bool TryGetPathPointAndTangent(
        IReadOnlyList<PathSample> pathSamples,
        float distance,
        out SKPoint point,
        out SKPoint tangent)
    {
        point = default;
        tangent = new SKPoint(1f, 0f);
        if (pathSamples.Count == 0)
        {
            return false;
        }

        if (pathSamples.Count == 1)
        {
            point = pathSamples[0].Point;
            return true;
        }

        if (distance <= 0f)
        {
            point = pathSamples[0].Point;
            tangent = GetPathStartTangent(pathSamples);
            return true;
        }

        for (var i = 1; i < pathSamples.Count; i++)
        {
            var previous = pathSamples[i - 1];
            var current = pathSamples[i];
            if (current.StartsSubpath)
            {
                continue;
            }

            if (distance > current.Distance)
            {
                continue;
            }

            var segmentLength = current.Distance - previous.Distance;
            if (segmentLength <= 0f)
            {
                point = current.Point;
                tangent = ResolvePathSegmentTangent(pathSamples, i);
                return true;
            }

            var t = (distance - previous.Distance) / segmentLength;
            var deltaX = current.Point.X - previous.Point.X;
            var deltaY = current.Point.Y - previous.Point.Y;
            point = new SKPoint(
                previous.Point.X + (deltaX * t),
                previous.Point.Y + (deltaY * t));
            tangent = ResolvePathSegmentTangent(pathSamples, i);
            return true;
        }

        point = pathSamples[pathSamples.Count - 1].Point;
        tangent = GetPathEndTangent(pathSamples);
        return true;
    }

    private static bool TryGetPathPointAndTangent(
        IReadOnlyList<PathSample> pathSamples,
        float distance,
        ref int preferredSegmentIndex,
        out SKPoint point,
        out SKPoint tangent)
    {
        point = default;
        tangent = new SKPoint(1f, 0f);
        if (pathSamples.Count == 0)
        {
            return false;
        }

        if (pathSamples.Count == 1)
        {
            point = pathSamples[0].Point;
            preferredSegmentIndex = 1;
            return true;
        }

        if (distance <= 0f)
        {
            point = pathSamples[0].Point;
            tangent = GetPathStartTangent(pathSamples);
            preferredSegmentIndex = FindNextUsablePathSegmentIndex(pathSamples, 1);
            return true;
        }

        var lastIndex = pathSamples.Count - 1;
        if (distance >= pathSamples[lastIndex].Distance)
        {
            point = pathSamples[lastIndex].Point;
            tangent = GetPathEndTangent(pathSamples);
            preferredSegmentIndex = lastIndex;
            return true;
        }

        preferredSegmentIndex = ResolvePathSegmentIndex(pathSamples, distance, preferredSegmentIndex);
        var previous = pathSamples[preferredSegmentIndex - 1];
        var current = pathSamples[preferredSegmentIndex];
        var segmentLength = current.Distance - previous.Distance;
        if (segmentLength <= 0f)
        {
            point = current.Point;
            tangent = ResolvePathSegmentTangent(pathSamples, preferredSegmentIndex);
            return true;
        }

        var t = (distance - previous.Distance) / segmentLength;
        var deltaX = current.Point.X - previous.Point.X;
        var deltaY = current.Point.Y - previous.Point.Y;
        point = new SKPoint(
            previous.Point.X + (deltaX * t),
            previous.Point.Y + (deltaY * t));
        tangent = ResolvePathSegmentTangent(pathSamples, preferredSegmentIndex);
        return true;
    }

    private static int ResolvePathSegmentIndex(IReadOnlyList<PathSample> pathSamples, float distance, int preferredSegmentIndex)
    {
        var count = pathSamples.Count;
        preferredSegmentIndex = FindNextUsablePathSegmentIndex(pathSamples, preferredSegmentIndex < 1 ? 1 : preferredSegmentIndex);
        if (preferredSegmentIndex < count)
        {
            var previous = pathSamples[preferredSegmentIndex - 1];
            var current = pathSamples[preferredSegmentIndex];
            if (distance >= previous.Distance && distance <= current.Distance)
            {
                return preferredSegmentIndex;
            }

            if (distance > current.Distance)
            {
                return BinarySearchPathSegmentIndex(pathSamples, distance, preferredSegmentIndex + 1, count - 1);
            }
        }

        return BinarySearchPathSegmentIndex(pathSamples, distance, 1, count - 1);
    }

    private static int BinarySearchPathSegmentIndex(IReadOnlyList<PathSample> pathSamples, float distance, int low, int high)
    {
        if (low > high)
        {
            return pathSamples.Count - 1;
        }

        while (low < high)
        {
            var mid = low + ((high - low) / 2);
            if (pathSamples[mid].Distance < distance)
            {
                low = mid + 1;
            }
            else
            {
                high = mid;
            }
        }

        return FindNextUsablePathSegmentIndex(pathSamples, low);
    }

    private static int FindNextUsablePathSegmentIndex(IReadOnlyList<PathSample> pathSamples, int startIndex)
    {
        for (var i = Math.Max(1, startIndex); i < pathSamples.Count; i++)
        {
            if (!pathSamples[i].StartsSubpath)
            {
                return i;
            }
        }

        return pathSamples.Count - 1;
    }

    private static float ResolveTextPathStartOffset(SvgTextPath svgTextPath, SKPath skPath, SKRect viewport, float pathLength)
    {
        var startOffset = svgTextPath.StartOffset;
        if (startOffset == SvgUnit.None || startOffset == SvgUnit.Empty)
        {
            return 0f;
        }

        if (IsPercentageStartOffset(svgTextPath, startOffset))
        {
            var effectivePathLength = pathLength > 0f
                ? pathLength
                : EstimatePathLength(skPath);
            return effectivePathLength * (startOffset.Value / 100f);
        }

        return startOffset.ToDeviceValue(UnitRenderingType.Other, svgTextPath, viewport);
    }

    private static bool TryCreateTextPathGeometryCacheKey(
        SvgTextPath svgTextPath,
        SKRect viewport,
        out TextPathGeometryCacheKey cacheKey,
        out SvgElement? referencedElement,
        out SvgPath? svgPath,
        out SvgVisualElement? referencedVisualElement,
        out SKMatrix transform,
        out float samplingScale)
    {
        cacheKey = default;
        referencedElement = null;
        svgPath = null;
        referencedVisualElement = null;

        if (HasInlineTextPathGeometry(svgTextPath))
        {
            var pathData = svgTextPath.PathData;
            transform = SKMatrix.Identity;
            samplingScale = GetTextPathSamplingScale(svgTextPath, transform);
            cacheKey = new TextPathGeometryCacheKey(
                TextPathGeometrySourceKind.InlinePathData,
                pathData,
                CreatePathSegmentListGeometrySignature(pathData),
                transform,
                svgTextPath.Side,
                samplingScale,
                viewport);
            return true;
        }

        transform = SKMatrix.Identity;
        samplingScale = 1f;
        referencedElement = ResolveTextPathGeometryReference(svgTextPath);
        if (referencedElement is null)
        {
            return false;
        }

        svgPath = referencedElement as SvgPath;
        referencedVisualElement = referencedElement as SvgVisualElement;
        transform = GetTextPathReferenceTransform(referencedVisualElement);
        samplingScale = GetTextPathSamplingScale(svgTextPath, transform);
        cacheKey = new TextPathGeometryCacheKey(
            TextPathGeometrySourceKind.ReferencedElement,
            referencedElement,
            CreateReferencedElementGeometrySignature(referencedElement),
            transform,
            svgTextPath.Side,
            samplingScale,
            viewport);
        return true;
    }

    private static SvgElement? ResolveTextPathGeometryReference(SvgTextPath svgTextPath)
    {
        var referencedElement = TryResolveSameDocumentTextPathReference(svgTextPath, out var sameDocumentElement)
            ? sameDocumentElement
            : SvgService.GetReference<SvgElement>(svgTextPath, SvgService.GetEffectiveReferenceUri(svgTextPath, svgTextPath.ReferencedPath));

        // SVG 1.1 10.13 (text.TextPathElement#6, linking.processingIRI#20): textPath must
        // reference a 'path' element; any other target is in error and renders nothing (as in Chrome).
        return referencedElement as SvgPath;
    }

    private static bool TryResolveSameDocumentTextPathReference(SvgTextPath svgTextPath, out SvgElement? referencedElement)
    {
        referencedElement = null;
        if (svgTextPath.TryGetEffectiveHrefString(out var hrefText))
        {
            return TryResolveSameDocumentFragmentReference(svgTextPath, hrefText, out referencedElement);
        }

        var referencedPath = svgTextPath.ReferencedPath;
        if (referencedPath is null ||
            !TryGetSameDocumentFragmentReferenceId(referencedPath, out var referenceId))
        {
            return false;
        }

        referencedElement = svgTextPath.OwnerDocument?.IdManager.GetElementById(referenceId);
        return true;
    }

    private static bool TryResolveSameDocumentFragmentReference(SvgElement owner, string? hrefText, out SvgElement? referencedElement)
    {
        referencedElement = null;
        if (!TryGetSameDocumentFragmentReferenceId(hrefText, out var referenceId))
        {
            return false;
        }

        referencedElement = owner.OwnerDocument?.IdManager.GetElementById(referenceId);
        return true;
    }

    private static bool TryGetSameDocumentFragmentReferenceId(Uri uri, out string referenceId)
    {
        referenceId = string.Empty;
        if (uri.IsAbsoluteUri || string.IsNullOrEmpty(uri.OriginalString))
        {
            return false;
        }

        return TryGetSameDocumentFragmentReferenceId(uri.OriginalString, out referenceId);
    }

    private static bool TryGetSameDocumentFragmentReferenceId(string? hrefText, out string referenceId)
    {
        referenceId = string.Empty;
        if (hrefText is null || hrefText.Length == 0)
        {
            return false;
        }

        var start = 0;
        var end = hrefText.Length - 1;
        while (start <= end && char.IsWhiteSpace(hrefText[start]))
        {
            start++;
        }

        while (end >= start && char.IsWhiteSpace(hrefText[end]))
        {
            end--;
        }

        if (start > end ||
            hrefText[start] != '#' ||
            start == end)
        {
            return false;
        }

        for (var i = start + 1; i <= end; i++)
        {
            if (hrefText[i] == '%' || char.IsWhiteSpace(hrefText[i]))
            {
                return false;
            }
        }

        referenceId = hrefText.Substring(start + 1, end - start);
        return true;
    }

    private static bool TryGetCachedTextPathGeometry(
        TextPathGeometryCacheKey cacheKey,
        out SvgPath? svgPath,
        out SKPath skPath,
        out SKRect geometryBounds,
        out List<PathSample> pathSamples,
        out float pathLength,
        out bool isClosedLoop)
    {
        lock (s_textPathGeometryCacheLock)
        {
            if (s_textPathGeometryCache.TryGetValue(cacheKey, out var entry))
            {
                svgPath = entry.SvgPath;
                skPath = entry.SkPath;
                geometryBounds = entry.GeometryBounds;
                pathSamples = entry.PathSamples;
                pathLength = entry.PathLength;
                isClosedLoop = entry.IsClosedLoop;
                return true;
            }
        }

        svgPath = null;
        skPath = new SKPath();
        geometryBounds = SKRect.Empty;
        pathSamples = new List<PathSample>();
        pathLength = 0f;
        isClosedLoop = false;
        return false;
    }
}

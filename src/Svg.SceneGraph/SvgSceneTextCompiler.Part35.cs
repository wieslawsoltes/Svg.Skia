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

    private static List<PathSample> ScalePathSampleDistances(IReadOnlyList<PathSample> pathSamples, float pathLength)
    {
        var scaled = new List<PathSample>(pathSamples.Count);
        if (pathSamples.Count == 0)
        {
            return scaled;
        }

        var measuredLength = pathSamples[pathSamples.Count - 1].Distance;
        if (measuredLength <= 0f || pathLength <= 0f)
        {
            scaled.AddRange(pathSamples);
            return scaled;
        }

        var scale = pathLength / measuredLength;
        for (var i = 0; i < pathSamples.Count; i++)
        {
            scaled.Add(pathSamples[i] with
            {
                Distance = pathSamples[i].Distance * scale
            });
        }

        return scaled;
    }

    private static bool IsSingleClosedSubpath(IReadOnlyList<PathSample> pathSamples)
    {
        if (pathSamples.Count < 2 || !pathSamples[pathSamples.Count - 1].ClosesSubpath)
        {
            return false;
        }

        for (var i = 1; i < pathSamples.Count; i++)
        {
            if (pathSamples[i].StartsSubpath)
            {
                return false;
            }
        }

        return Distance(pathSamples[0].Point, pathSamples[pathSamples.Count - 1].Point) <= 0.001f;
    }

    private static bool TryGetAuthorPathLength(SvgElement? element, out float pathLength)
    {
        pathLength = element switch
        {
            SvgPath { PathLength: > 0f } path => path.PathLength,
            SvgCircle { PathLength: > 0f } circle => circle.PathLength,
            SvgEllipse { PathLength: > 0f } ellipse => ellipse.PathLength,
            SvgLine { PathLength: > 0f } line => line.PathLength,
            SvgPolyline { PathLength: > 0f } polyline => polyline.PathLength,
            SvgPolygon { PathLength: > 0f } polygon => polygon.PathLength,
            SvgRectangle { PathLength: > 0f } rectangle => rectangle.PathLength,
            _ => 0f
        };

        return pathLength > 0f;
    }

    private static SKPoint GetPathStartTangent(IReadOnlyList<PathSample> pathSamples)
    {
        for (var i = 1; i < pathSamples.Count; i++)
        {
            if (!TryGetPathSegmentTangent(pathSamples, i, out var tangent))
            {
                continue;
            }

            return tangent;
        }

        return new SKPoint(1f, 0f);
    }

    private static SKPoint GetPathEndTangent(IReadOnlyList<PathSample> pathSamples)
    {
        for (var i = pathSamples.Count - 1; i >= 1; i--)
        {
            if (!TryGetPathSegmentTangent(pathSamples, i, out var tangent))
            {
                continue;
            }

            return tangent;
        }

        return new SKPoint(1f, 0f);
    }

    private static SKPoint ResolvePathSegmentTangent(IReadOnlyList<PathSample> pathSamples, int segmentIndex)
    {
        if (TryGetPathSegmentTangent(pathSamples, segmentIndex, out var tangent))
        {
            return tangent;
        }

        for (var i = segmentIndex + 1; i < pathSamples.Count; i++)
        {
            if (TryGetPathSegmentTangent(pathSamples, i, out tangent))
            {
                return tangent;
            }
        }

        for (var i = segmentIndex - 1; i >= 1; i--)
        {
            if (TryGetPathSegmentTangent(pathSamples, i, out tangent))
            {
                return tangent;
            }
        }

        return new SKPoint(1f, 0f);
    }

    private static bool TryGetPathSegmentTangent(IReadOnlyList<PathSample> pathSamples, int segmentIndex, out SKPoint tangent)
    {
        tangent = new SKPoint(1f, 0f);
        if (segmentIndex <= 0 ||
            segmentIndex >= pathSamples.Count ||
            pathSamples[segmentIndex].StartsSubpath)
        {
            return false;
        }

        return TryNormalize(
            new SKPoint(
                pathSamples[segmentIndex].Point.X - pathSamples[segmentIndex - 1].Point.X,
                pathSamples[segmentIndex].Point.Y - pathSamples[segmentIndex - 1].Point.Y),
            out tangent);
    }

    private static SKRect GetPathSampleBounds(IReadOnlyList<PathSample> pathSamples)
    {
        if (pathSamples.Count == 0)
        {
            return SKRect.Empty;
        }

        var left = pathSamples[0].Point.X;
        var top = pathSamples[0].Point.Y;
        var right = left;
        var bottom = top;
        for (var i = 1; i < pathSamples.Count; i++)
        {
            var point = pathSamples[i].Point;
            left = Math.Min(left, point.X);
            top = Math.Min(top, point.Y);
            right = Math.Max(right, point.X);
            bottom = Math.Max(bottom, point.Y);
        }

        return new SKRect(left, top, right, bottom);
    }

    private static bool IsPercentageStartOffset(SvgTextPath svgTextPath, SvgUnit startOffset)
    {
        if (startOffset.Type == SvgUnitType.Percentage)
        {
            return true;
        }

        return svgTextPath.TryGetAttribute("startOffset", out var rawStartOffset) &&
               rawStartOffset.TrimEnd().EndsWith("%", StringComparison.Ordinal);
    }

    private static float EstimatePathLength(SKPath path)
    {
        if (path.Commands is null || path.Commands.Count == 0)
        {
            return 0f;
        }

        var total = 0f;
        var current = default(SKPoint);
        var figureStart = default(SKPoint);
        var hasCurrent = false;

        for (var i = 0; i < path.Commands.Count; i++)
        {
            switch (path.Commands[i])
            {
                case MoveToPathCommand moveTo:
                    current = new SKPoint(moveTo.X, moveTo.Y);
                    figureStart = current;
                    hasCurrent = true;
                    break;

                case LineToPathCommand lineTo when hasCurrent:
                    {
                        var next = new SKPoint(lineTo.X, lineTo.Y);
                        total += Distance(current, next);
                        current = next;
                    }
                    break;

                case QuadToPathCommand quadTo when hasCurrent:
                    {
                        var c1 = new SKPoint(quadTo.X0, quadTo.Y0);
                        var end = new SKPoint(quadTo.X1, quadTo.Y1);
                        total += ApproximateQuadraticLength(current, c1, end);
                        current = end;
                    }
                    break;

                case CubicToPathCommand cubicTo when hasCurrent:
                    {
                        var c1 = new SKPoint(cubicTo.X0, cubicTo.Y0);
                        var c2 = new SKPoint(cubicTo.X1, cubicTo.Y1);
                        var end = new SKPoint(cubicTo.X2, cubicTo.Y2);
                        total += ApproximateCubicLength(current, c1, c2, end);
                        current = end;
                    }
                    break;

                case ArcToPathCommand arcTo when hasCurrent:
                    {
                        total += ApproximateArcLength(current, arcTo);
                        current = new SKPoint(arcTo.X, arcTo.Y);
                    }
                    break;

                case ClosePathCommand _ when hasCurrent:
                    total += Distance(current, figureStart);
                    current = figureStart;
                    break;
            }
        }

        return total;
    }

    private static float ApproximateQuadraticLength(SKPoint start, SKPoint control, SKPoint end)
    {
        const int steps = 24;
        var length = 0f;
        var previous = start;

        for (var i = 1; i <= steps; i++)
        {
            var t = i / (float)steps;
            var point = EvaluateQuadratic(start, control, end, t);
            length += Distance(previous, point);
            previous = point;
        }

        return length;
    }

    private static float ApproximateCubicLength(SKPoint start, SKPoint control1, SKPoint control2, SKPoint end)
    {
        const int steps = 32;
        var length = 0f;
        var previous = start;

        for (var i = 1; i <= steps; i++)
        {
            var t = i / (float)steps;
            var point = EvaluateCubic(start, control1, control2, end, t);
            length += Distance(previous, point);
            previous = point;
        }

        return length;
    }

    private static float ApproximateArcLength(SKPoint start, ArcToPathCommand arcTo)
    {
        var end = new SKPoint(arcTo.X, arcTo.Y);
        if (!TryGetArcParameters(start, end, arcTo.Rx, arcTo.Ry, arcTo.XAxisRotate, arcTo.LargeArc, arcTo.Sweep, out var parameters))
        {
            return Distance(start, end);
        }

        var length = 0f;
        var previous = start;
        AppendArcSamples(parameters, point =>
        {
            if (NearlyEquals(previous, point))
            {
                return;
            }

            length += Distance(previous, point);
            previous = point;
        });
        return length;
    }

    private static bool TryAppendArcSamples(SKPoint start, ArcToPathCommand arcTo, float samplingScale, Action<SKPoint> appendSample)
    {
        var end = new SKPoint(arcTo.X, arcTo.Y);
        if (!TryGetArcParameters(start, end, arcTo.Rx, arcTo.Ry, arcTo.XAxisRotate, arcTo.LargeArc, arcTo.Sweep, out var parameters))
        {
            return false;
        }

        AppendArcSamples(parameters, appendSample, samplingScale);
        return true;
    }

    private static void AppendArcSamples(ArcParameters parameters, Action<SKPoint> appendSample, float samplingScale = 1f)
    {
        var steps = ResolveArcSampleSteps(parameters, samplingScale);
        for (var i = 1; i <= steps; i++)
        {
            var theta = parameters.StartAngle + (parameters.DeltaAngle * i / steps);
            var cosTheta = (float)Math.Cos(theta);
            var sinTheta = (float)Math.Sin(theta);
            appendSample(new SKPoint(
                (parameters.CosPhi * parameters.Rx * cosTheta) - (parameters.SinPhi * parameters.Ry * sinTheta) + parameters.Center.X,
                (parameters.SinPhi * parameters.Rx * cosTheta) + (parameters.CosPhi * parameters.Ry * sinTheta) + parameters.Center.Y));
        }
    }

    private static int ResolveArcSampleSteps(ArcParameters parameters, float samplingScale)
    {
        var approxLength = Math.Abs(parameters.DeltaAngle) * Math.Max(parameters.Rx, parameters.Ry);
        var normalizedScale = NormalizeTextPathSamplingScale(samplingScale);
        return ClampSteps((int)Math.Ceiling(approxLength * normalizedScale / 4f), 6, ResolveTextPathSamplingMaxSteps(normalizedScale, MaxEllipseSteps));
    }

    private static bool TryGetArcParameters(
        SKPoint start,
        SKPoint end,
        float rx,
        float ry,
        float angle,
        SKPathArcSize largeArc,
        SKPathDirection sweep,
        out ArcParameters parameters)
    {
        parameters = default;

        rx = Math.Abs(rx);
        ry = Math.Abs(ry);
        if (rx <= float.Epsilon || ry <= float.Epsilon || NearlyEquals(start, end))
        {
            return false;
        }

        var phi = angle * (float)Math.PI / 180f;
        var cosPhi = (float)Math.Cos(phi);
        var sinPhi = (float)Math.Sin(phi);

        var dx2 = (start.X - end.X) / 2f;
        var dy2 = (start.Y - end.Y) / 2f;
        var x1p = (cosPhi * dx2) + (sinPhi * dy2);
        var y1p = (-sinPhi * dx2) + (cosPhi * dy2);

        var rxsq = rx * rx;
        var rysq = ry * ry;
        var x1psq = x1p * x1p;
        var y1psq = y1p * y1p;

        var lambda = (x1psq / rxsq) + (y1psq / rysq);
        if (lambda > 1f)
        {
            var factor = (float)Math.Sqrt(lambda);
            rx *= factor;
            ry *= factor;
            rxsq = rx * rx;
            rysq = ry * ry;
        }

        var denominator = (rxsq * y1psq) + (rysq * x1psq);
        if (denominator <= float.Epsilon)
        {
            return false;
        }

        var sign = (largeArc == SKPathArcSize.Large) == (sweep == SKPathDirection.Clockwise) ? -1f : 1f;
        var sq = ((rxsq * rysq) - (rxsq * y1psq) - (rysq * x1psq)) / denominator;
        sq = Math.Max(sq, 0f);
        var coef = sign * (float)Math.Sqrt(sq);
        var cxp = coef * (rx * y1p / ry);
        var cyp = coef * (-ry * x1p / rx);

        var center = new SKPoint(
            (cosPhi * cxp) - (sinPhi * cyp) + ((start.X + end.X) / 2f),
            (sinPhi * cxp) + (cosPhi * cyp) + ((start.Y + end.Y) / 2f));

        var startAngle = (float)Math.Atan2((y1p - cyp) / ry, (x1p - cxp) / rx);
        var endAngle = (float)Math.Atan2((-y1p - cyp) / ry, (-x1p - cxp) / rx);
        var deltaAngle = endAngle - startAngle;
        if (sweep != SKPathDirection.Clockwise && deltaAngle > 0f)
        {
            deltaAngle -= FullCircleRadians;
        }
        else if (sweep == SKPathDirection.Clockwise && deltaAngle < 0f)
        {
            deltaAngle += FullCircleRadians;
        }

        parameters = new ArcParameters(center, rx, ry, startAngle, deltaAngle, cosPhi, sinPhi);
        return true;
    }

    private static SKPoint EvaluateQuadratic(SKPoint start, SKPoint control, SKPoint end, float t)
    {
        var oneMinusT = 1f - t;
        return new SKPoint(
            (oneMinusT * oneMinusT * start.X) + (2f * oneMinusT * t * control.X) + (t * t * end.X),
            (oneMinusT * oneMinusT * start.Y) + (2f * oneMinusT * t * control.Y) + (t * t * end.Y));
    }

    private static SKPoint EvaluateCubic(SKPoint start, SKPoint control1, SKPoint control2, SKPoint end, float t)
    {
        var oneMinusT = 1f - t;
        var oneMinusTSquared = oneMinusT * oneMinusT;
        var tSquared = t * t;
        return new SKPoint(
            (oneMinusTSquared * oneMinusT * start.X) +
            (3f * oneMinusTSquared * t * control1.X) +
            (3f * oneMinusT * tSquared * control2.X) +
            (tSquared * t * end.X),
            (oneMinusTSquared * oneMinusT * start.Y) +
            (3f * oneMinusTSquared * t * control1.Y) +
            (3f * oneMinusT * tSquared * control2.Y) +
            (tSquared * t * end.Y));
    }

    private static float Distance(SKPoint left, SKPoint right)
    {
        var dx = right.X - left.X;
        var dy = right.Y - left.Y;
        return (float)Math.Sqrt((dx * dx) + (dy * dy));
    }

    private static int ClampSteps(int value, int min, int max)
    {
        if (value < min)
        {
            return min;
        }

        if (value > max)
        {
            return max;
        }

        return value;
    }

    private static float NormalizeTextPathSamplingScale(float samplingScale)
    {
        if (float.IsNaN(samplingScale) || float.IsInfinity(samplingScale) || samplingScale <= 1f)
        {
            return 1f;
        }

        return Math.Min(samplingScale, MaxTextPathSamplingScale);
    }

    private static int ResolveTextPathCurveSteps(float approximateLength, float samplingScale, int minSteps)
    {
        var normalizedScale = NormalizeTextPathSamplingScale(samplingScale);
        var maxSteps = ResolveTextPathSamplingMaxSteps(normalizedScale, MaxDefaultTextPathCurveSteps);
        var scaledLength = approximateLength * TextPathCurveSamplesPerUnit * normalizedScale;
        if (float.IsNaN(scaledLength) || float.IsInfinity(scaledLength) || scaledLength > maxSteps)
        {
            return maxSteps;
        }

        return ClampSteps((int)Math.Ceiling(scaledLength), minSteps, maxSteps);
    }

    private static int ResolveTextPathSamplingMaxSteps(float normalizedSamplingScale, int defaultMaxSteps)
    {
        return normalizedSamplingScale <= 1f ? defaultMaxSteps : MaxTextPathCurveSteps;
    }

    private static int ResolveTextPathFixedSteps(int baseSteps, float samplingScale, int minSteps, int maxSteps)
    {
        var scaledSteps = baseSteps * NormalizeTextPathSamplingScale(samplingScale);
        if (float.IsNaN(scaledSteps) || float.IsInfinity(scaledSteps) || scaledSteps > maxSteps)
        {
            return maxSteps;
        }

        return ClampSteps((int)Math.Ceiling(scaledSteps), minSteps, maxSteps);
    }

    private static float ClampFloat(float value, float min, float max)
    {
        if (value < min)
        {
            return min;
        }

        if (value > max)
        {
            return max;
        }

        return value;
    }

    private static bool NearlyEquals(SKPoint left, SKPoint right)
    {
        return Math.Abs(left.X - right.X) <= 0.001f &&
               Math.Abs(left.Y - right.Y) <= 0.001f;
    }

    private static SKPoint Normalize(SKPoint value)
    {
        return TryNormalize(value, out var normalized)
            ? normalized
            : new SKPoint(1f, 0f);
    }

    private static bool TryNormalize(SKPoint value, out SKPoint normalized)
    {
        var length = (float)Math.Sqrt((value.X * value.X) + (value.Y * value.Y));
        if (length <= TextPathTangentEpsilon)
        {
            normalized = new SKPoint(1f, 0f);
            return false;
        }

        normalized = new SKPoint(value.X / length, value.Y / length);
        return true;
    }

    private static bool HasExplicitTextPositioning(SvgTextBase svgTextBase)
    {
        return (svgTextBase.X?.Count ?? 0) > 0 ||
               (svgTextBase.Y?.Count ?? 0) > 0 ||
               (svgTextBase.Dx?.Count ?? 0) > 0 ||
               (svgTextBase.Dy?.Count ?? 0) > 0 ||
               HasRotateValues(svgTextBase) ||
               HasNonBaselineShift(svgTextBase);
    }

    private static bool StartsPositionedTextChunk(SvgTextBase svgTextBase)
    {
        return (svgTextBase.X?.Count ?? 0) > 0 ||
               (svgTextBase.Y?.Count ?? 0) > 0 ||
               (svgTextBase.Dx?.Count ?? 0) > 0 ||
               (svgTextBase.Dy?.Count ?? 0) > 0 ||
               HasNonBaselineShift(svgTextBase);
    }

    private static bool CanUseFlattenedTextLengthLayout(SvgTextBase svgTextBase)
    {
        return HasOwnTextLengthAdjustment(svgTextBase) &&
               !IsVerticalWritingMode(svgTextBase) &&
               !HasRotateValues(svgTextBase) &&
               !HasNonBaselineShift(svgTextBase) &&
               !PreservesInlineLineBreaksInTextSubtree(svgTextBase) &&
               (HasPositionedDescendantTextChunk(svgTextBase) ||
                HasDescendantWithOwnTextLength(svgTextBase) ||
                (HasExplicitInlineSizeLayout(svgTextBase) && !HasActiveShapeTextLayout(svgTextBase))) &&
               !ContainsUnsupportedFlattenedTextLengthContent(svgTextBase);
    }

    /// <summary>
    /// SVG 1.1 10.9.1 (text.TSpanElement#3): when a descendant has its own textLength, the
    /// ancestor's textLength applies to the whole subtree with that descendant's advance fixed,
    /// which needs the flattened layout (the per-run layout would stretch each run on its own).
    /// </summary>
    private static bool HasDescendantWithOwnTextLength(SvgTextBase svgTextBase)
    {
        foreach (var child in svgTextBase.Children)
        {
            if (child is SvgTextBase textChild &&
                child is not SvgTextPath &&
                (HasOwnTextLengthAdjustment(textChild) || HasDescendantWithOwnTextLength(textChild)))
            {
                return true;
            }
        }

        return false;
    }
}

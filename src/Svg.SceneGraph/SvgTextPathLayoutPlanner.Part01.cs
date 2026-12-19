using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using ShimSkiaSharp;

namespace Svg.Skia;

internal static partial class SvgTextPathLayoutPlanner
{

    internal static bool TryGetCurrentPosition(
        IReadOnlyList<PathSample> pathSamples,
        float distance,
        float vOffset,
        bool isClosedLoop,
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

        var pathLength = ResolvePathLength(pathSamples, 0f);
        var sampleDistance = isClosedLoop
            ? NormalizeClosedPathDistance(distance, pathLength)
            : distance;
        if (!TryGetPointAndTangent(pathSamples, sampleDistance, out var rawPoint, out tangent))
        {
            return false;
        }

        if (!isClosedLoop)
        {
            if (distance < 0f)
            {
                rawPoint = new SKPoint(
                    rawPoint.X + (tangent.X * distance),
                    rawPoint.Y + (tangent.Y * distance));
            }
            else if (distance > pathLength)
            {
                var overshoot = distance - pathLength;
                rawPoint = new SKPoint(
                    rawPoint.X + (tangent.X * overshoot),
                    rawPoint.Y + (tangent.Y * overshoot));
            }
        }

        var normal = Normalize(new SKPoint(-tangent.Y, tangent.X));
        point = new SKPoint(
            rawPoint.X + (normal.X * vOffset),
            rawPoint.Y + (normal.Y * vOffset));
        return true;
    }

    internal static bool TryProjectPointOntoPath(
        IReadOnlyList<PathSample> pathSamples,
        SKPoint targetPoint,
        out float distance,
        out float vOffset)
    {
        distance = 0f;
        vOffset = 0f;
        if (pathSamples.Count < 2)
        {
            return false;
        }

        var bestDistanceSquared = float.PositiveInfinity;
        var found = false;
        for (var i = 1; i < pathSamples.Count; i++)
        {
            var left = pathSamples[i - 1];
            var right = pathSamples[i];
            if (right.StartsSubpath)
            {
                continue;
            }

            var segment = new SKPoint(
                right.Point.X - left.Point.X,
                right.Point.Y - left.Point.Y);
            var segmentLengthSquared = (segment.X * segment.X) + (segment.Y * segment.Y);
            if (segmentLengthSquared <= TangentEpsilon * TangentEpsilon)
            {
                continue;
            }

            var pointVector = new SKPoint(
                targetPoint.X - left.Point.X,
                targetPoint.Y - left.Point.Y);
            var t = ClampFloat(
                ((pointVector.X * segment.X) + (pointVector.Y * segment.Y)) / segmentLengthSquared,
                0f,
                1f);
            var closestPoint = new SKPoint(
                left.Point.X + (segment.X * t),
                left.Point.Y + (segment.Y * t));
            var delta = new SKPoint(
                targetPoint.X - closestPoint.X,
                targetPoint.Y - closestPoint.Y);
            var candidateDistanceSquared = (delta.X * delta.X) + (delta.Y * delta.Y);
            if (candidateDistanceSquared >= bestDistanceSquared)
            {
                continue;
            }

            var tangentCandidate = Normalize(segment);
            var normal = new SKPoint(-tangentCandidate.Y, tangentCandidate.X);
            var sampleAdvance = right.Distance - left.Distance;
            bestDistanceSquared = candidateDistanceSquared;
            distance = left.Distance + (sampleAdvance * t);
            vOffset = (delta.X * normal.X) + (delta.Y * normal.Y);
            found = true;
        }

        return found;
    }

    internal static bool TryApplyUserSpaceOffset(
        IReadOnlyList<PathSample> pathSamples,
        float currentOffset,
        float currentVOffset,
        float dx,
        float dy,
        bool isClosedLoop,
        out float nextOffset,
        out float nextVOffset)
    {
        nextOffset = currentOffset;
        nextVOffset = currentVOffset;
        if (Math.Abs(dx) <= 0.001f && Math.Abs(dy) <= 0.001f)
        {
            return true;
        }

        if (!TryGetCurrentPosition(pathSamples, currentOffset, currentVOffset, isClosedLoop, out var currentPoint, out _) ||
            !TryProjectPointOntoPath(pathSamples, new SKPoint(currentPoint.X + dx, currentPoint.Y + dy), out nextOffset, out nextVOffset))
        {
            nextOffset = currentOffset + dx;
            nextVOffset = currentVOffset + dy;
        }

        return true;
    }

    internal static bool TryGetPointAndTangent(
        IReadOnlyList<PathSample> pathSamples,
        float distance,
        out SKPoint point,
        out SKPoint tangent)
    {
        var preferredSegmentIndex = 1;
        return TryGetPointAndTangent(pathSamples, distance, ref preferredSegmentIndex, out point, out tangent);
    }

    internal static bool TryGetPointAndTangent(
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
            tangent = ResolveSegmentTangent(pathSamples, preferredSegmentIndex);
            return true;
        }

        var t = (distance - previous.Distance) / segmentLength;
        var deltaX = current.Point.X - previous.Point.X;
        var deltaY = current.Point.Y - previous.Point.Y;
        point = new SKPoint(
            previous.Point.X + (deltaX * t),
            previous.Point.Y + (deltaY * t));
        tangent = ResolveSegmentTangent(pathSamples, preferredSegmentIndex);
        return true;
    }

    private static bool TryAppendStretchedEllipse(
        SKRect rect,
        IReadOnlyList<PathSample> pathSamples,
        MappingOptions options,
        SKPath stretchedPath)
    {
        if (!IsRenderableRect(rect))
        {
            return false;
        }

        const int segmentCount = 16;
        var centerX = (rect.Left + rect.Right) * 0.5f;
        var centerY = (rect.Top + rect.Bottom) * 0.5f;
        var radiusX = rect.Width * 0.5f;
        var radiusY = rect.Height * 0.5f;
        for (var i = 0; i <= segmentCount; i++)
        {
            var angle = (Math.PI * 2d * i) / segmentCount;
            var textPoint = new SKPoint(
                centerX + (radiusX * (float)Math.Cos(angle)),
                centerY + (radiusY * (float)Math.Sin(angle)));
            if (!TryMapTextPoint(textPoint, pathSamples, options, out var mappedPoint))
            {
                return false;
            }

            if (i == 0)
            {
                stretchedPath.MoveTo(mappedPoint.X, mappedPoint.Y);
            }
            else
            {
                stretchedPath.LineTo(mappedPoint.X, mappedPoint.Y);
            }
        }

        stretchedPath.Close();
        return true;
    }

    private static bool TryAppendStretchedPoly(
        IList<SKPoint>? points,
        bool close,
        IReadOnlyList<PathSample> pathSamples,
        MappingOptions options,
        SKPath stretchedPath)
    {
        if (points is null || points.Count == 0)
        {
            return false;
        }

        for (var i = 0; i < points.Count; i++)
        {
            if (!TryMapTextPoint(points[i], pathSamples, options, out var mappedPoint))
            {
                return false;
            }

            if (i == 0)
            {
                stretchedPath.MoveTo(mappedPoint.X, mappedPoint.Y);
            }
            else
            {
                stretchedPath.LineTo(mappedPoint.X, mappedPoint.Y);
            }
        }

        if (close)
        {
            stretchedPath.Close();
        }

        return true;
    }

    private static bool TryAppendStretchedRect(
        SKRect rect,
        IReadOnlyList<PathSample> pathSamples,
        MappingOptions options,
        SKPath stretchedPath)
    {
        if (!TryMapTextPoint(rect.TopLeft, pathSamples, options, out var topLeft) ||
            !TryMapTextPoint(rect.TopRight, pathSamples, options, out var topRight) ||
            !TryMapTextPoint(rect.BottomRight, pathSamples, options, out var bottomRight) ||
            !TryMapTextPoint(rect.BottomLeft, pathSamples, options, out var bottomLeft))
        {
            return false;
        }

        stretchedPath.MoveTo(topLeft.X, topLeft.Y);
        stretchedPath.LineTo(topRight.X, topRight.Y);
        stretchedPath.LineTo(bottomRight.X, bottomRight.Y);
        stretchedPath.LineTo(bottomLeft.X, bottomLeft.Y);
        stretchedPath.Close();
        return true;
    }

    private static bool IsRenderableRect(SKRect rect)
    {
        return !float.IsNaN(rect.Left) &&
               !float.IsNaN(rect.Top) &&
               !float.IsNaN(rect.Right) &&
               !float.IsNaN(rect.Bottom) &&
               !float.IsInfinity(rect.Left) &&
               !float.IsInfinity(rect.Top) &&
               !float.IsInfinity(rect.Right) &&
               !float.IsInfinity(rect.Bottom) &&
               Math.Abs(rect.Width) > TangentEpsilon &&
               Math.Abs(rect.Height) > TangentEpsilon;
    }

    private static List<StretchTextClusterRange> CreateTextElementRanges(string text)
    {
        var ranges = new List<StretchTextClusterRange>();
        var enumerator = StringInfo.GetTextElementEnumerator(text);
        while (enumerator.MoveNext())
        {
            var start = enumerator.ElementIndex;
            if (enumerator.GetTextElement() is not { Length: > 0 } textElement)
            {
                continue;
            }

            ranges.Add(new StretchTextClusterRange(start, start + textElement.Length));
        }

        return ranges;
    }

    private static bool TryFindTextElementRange(
        IReadOnlyList<StretchTextClusterRange> ranges,
        int charIndex,
        out StretchTextClusterRange range)
    {
        for (var i = 0; i < ranges.Count; i++)
        {
            var candidate = ranges[i];
            if (charIndex >= candidate.Start && charIndex < candidate.End)
            {
                range = candidate;
                return true;
            }

            if (charIndex < candidate.Start)
            {
                break;
            }
        }

        range = default;
        return false;
    }

    private static SKPoint RotateTangent(SKPoint tangent, float rotationDegrees)
    {
        if (Math.Abs(rotationDegrees) <= 0.001f)
        {
            return tangent;
        }

        var rotationRadians = rotationDegrees * ((float)Math.PI / 180f);
        var cos = (float)Math.Cos(rotationRadians);
        var sin = (float)Math.Sin(rotationRadians);
        return new SKPoint(
            (tangent.X * cos) - (tangent.Y * sin),
            (tangent.X * sin) + (tangent.Y * cos));
    }

    private static float ResolvePathLength(IReadOnlyList<PathSample> pathSamples, float pathLength)
    {
        if (pathLength > 0f)
        {
            return pathLength;
        }

        return pathSamples.Count > 0 ? pathSamples[pathSamples.Count - 1].Distance : 0f;
    }

    private static float NormalizeClosedPathDistance(float distance, float pathLength)
    {
        if (pathLength <= 0f)
        {
            return distance;
        }

        var normalized = distance % pathLength;
        return normalized < 0f
            ? normalized + pathLength
            : normalized;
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

    private static SKPoint GetPathStartTangent(IReadOnlyList<PathSample> pathSamples)
    {
        for (var i = 1; i < pathSamples.Count; i++)
        {
            if (!TryGetSegmentTangent(pathSamples, i, out var tangent))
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
            if (!TryGetSegmentTangent(pathSamples, i, out var tangent))
            {
                continue;
            }

            return tangent;
        }

        return new SKPoint(1f, 0f);
    }

    private static SKPoint ResolveSegmentTangent(IReadOnlyList<PathSample> pathSamples, int segmentIndex)
    {
        if (TryGetSegmentTangent(pathSamples, segmentIndex, out var tangent))
        {
            return tangent;
        }

        for (var i = segmentIndex + 1; i < pathSamples.Count; i++)
        {
            if (TryGetSegmentTangent(pathSamples, i, out tangent))
            {
                return tangent;
            }
        }

        for (var i = segmentIndex - 1; i >= 1; i--)
        {
            if (TryGetSegmentTangent(pathSamples, i, out tangent))
            {
                return tangent;
            }
        }

        return new SKPoint(1f, 0f);
    }

    private static bool TryGetSegmentTangent(IReadOnlyList<PathSample> pathSamples, int segmentIndex, out SKPoint tangent)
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

    private static SKPoint Normalize(SKPoint point)
    {
        return TryNormalize(point, out var normalized)
            ? normalized
            : new SKPoint(1f, 0f);
    }

    private static bool TryNormalize(SKPoint point, out SKPoint normalized)
    {
        var length = (float)Math.Sqrt((point.X * point.X) + (point.Y * point.Y));
        if (length <= TangentEpsilon)
        {
            normalized = new SKPoint(1f, 0f);
            return false;
        }

        normalized = new SKPoint(point.X / length, point.Y / length);
        return true;
    }

    private static float ClampFloat(float value, float min, float max)
    {
        if (value < min)
        {
            return min;
        }

        return value > max ? max : value;
    }

    private static bool IsValidPositiveAdvance(float value)
    {
        return !float.IsNaN(value) && !float.IsInfinity(value) && value > 0f;
    }
}

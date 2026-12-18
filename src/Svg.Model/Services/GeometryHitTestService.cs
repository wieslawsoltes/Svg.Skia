// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
using System;
using System.Collections.Generic;
using ShimSkiaSharp;

namespace Svg.Model.Services;

internal static partial class GeometryHitTestService
{
    private const float MinStrokeTolerance = 0.5f;
    private const int MinCurveSteps = 8;
    private const int MaxCurveSteps = 96;
    private const int MinEllipseSteps = 24;
    private const int MaxEllipseSteps = 128;
    private const float FullCircleRadians = 2f * (float)Math.PI;

    private sealed class FlattenedContour
    {
        public FlattenedContour(List<SKPoint> points, bool closed)
        {
            Points = points;
            Closed = closed;
        }

        public List<SKPoint> Points { get; }

        public bool Closed { get; }
    }

    public static bool ContainsFill(SKPath path, SKPoint point, SKMatrix transform)
    {
        if (!TryMapToLocal(point, transform, out var localPoint))
        {
            return false;
        }

        return ContainsFillLocal(path, localPoint);
    }

    public static bool ContainsStroke(SKPath path, SKPoint point, SKMatrix transform, float strokeWidth)
    {
        if (strokeWidth <= 0f || !TryMapToLocal(point, transform, out var localPoint))
        {
            return false;
        }

        return ContainsStrokeLocal(path, localPoint, Math.Max(strokeWidth / 2f, MinStrokeTolerance));
    }

    public static bool ContainsStroke(SKPath path, SKPoint point, SKMatrix transform, float strokeWidth, bool isStrokeNonScaling)
    {
        if (!isStrokeNonScaling)
        {
            return ContainsStroke(path, point, transform, strokeWidth);
        }

        if (strokeWidth <= 0f)
        {
            return false;
        }

        var tolerance = Math.Max(strokeWidth / 2f, MinStrokeTolerance);
        return transform.IsIdentity
            ? ContainsStrokeLocal(path, point, tolerance)
            : ContainsTransformedStroke(path, point, transform, tolerance);
    }

    public static bool IntersectsFill(SKPath path, SKRect rect, SKMatrix transform)
    {
        if (rect.IsEmpty)
        {
            return false;
        }

        if (ContainsFill(path, rect.TopLeft, transform) ||
            ContainsFill(path, rect.TopRight, transform) ||
            ContainsFill(path, rect.BottomLeft, transform) ||
            ContainsFill(path, rect.BottomRight, transform))
        {
            return true;
        }

        return IntersectsPath(path, rect, transform);
    }

    public static bool IntersectsStroke(SKPath path, SKRect rect, SKMatrix transform, float strokeWidth)
    {
        if (strokeWidth <= 0f || rect.IsEmpty)
        {
            return false;
        }

        return IntersectsPath(path, Inflate(rect, Math.Max(strokeWidth / 2f, MinStrokeTolerance)), transform);
    }

    public static bool Contains(ClipPath clipPath, SKPoint point)
    {
        return ContainsClipPath(clipPath, point);
    }

    private static bool TryMapToLocal(SKPoint point, SKMatrix transform, out SKPoint localPoint)
    {
        if (transform.IsIdentity)
        {
            localPoint = point;
            return true;
        }

        if (!transform.TryInvert(out var inverse))
        {
            localPoint = default;
            return false;
        }

        localPoint = inverse.MapPoint(point);
        return true;
    }

    private static bool ContainsClipPath(ClipPath? clipPath, SKPoint point)
    {
        using var processingScope = SvgProcessingLimits.Enter("clip path hit testing");
        if (clipPath is null)
        {
            return true;
        }

        var localPoint = point;
        if (clipPath.Transform is { } transform)
        {
            if (!TryMapToLocal(point, transform, out localPoint))
            {
                return false;
            }
        }

        var hasReferencedGeometry = HasClipGeometry(clipPath.Clip);
        if (hasReferencedGeometry && !ContainsClipPath(clipPath.Clip, localPoint))
        {
            return false;
        }

        var hasLocalGeometry = HasLocalClipGeometry(clipPath);
        if (!hasLocalGeometry)
        {
            return hasReferencedGeometry;
        }

        var localClips = clipPath.Clips;
        if (localClips is null)
        {
            return false;
        }

        foreach (var clip in localClips)
        {
            if (ContainsPathClip(clip, localPoint))
            {
                return true;
            }
        }

        return false;
    }

    private static bool ContainsPathClip(PathClip? clip, SKPoint point)
    {
        if (clip is null)
        {
            return false;
        }

        var localPoint = point;
        if (clip.Transform is { } transform)
        {
            if (!TryMapToLocal(point, transform, out localPoint))
            {
                return false;
            }
        }

        var hasNestedGeometry = HasClipGeometry(clip.Clip);
        if (hasNestedGeometry && !ContainsClipPath(clip.Clip, localPoint))
        {
            return false;
        }

        if (clip.Path?.Commands is not { Count: > 0 })
        {
            return hasNestedGeometry;
        }

        return ContainsFillLocal(clip.Path, localPoint);
    }

    private static bool IntersectsPath(SKPath path, SKRect rect, SKMatrix transform)
    {
        var contours = FlattenPath(path);
        if (contours.Count == 0)
        {
            return false;
        }

        foreach (var contour in contours)
        {
            var points = contour.Points;
            if (points.Count == 0)
            {
                continue;
            }

            if (points.Count == 1)
            {
                if (rect.Contains(transform.MapPoint(points[0])))
                {
                    return true;
                }

                continue;
            }

            var previous = transform.MapPoint(points[0]);
            if (rect.Contains(previous))
            {
                return true;
            }

            for (var i = 1; i < points.Count; i++)
            {
                var current = transform.MapPoint(points[i]);
                if (rect.Contains(current) || SegmentIntersectsRect(previous, current, rect))
                {
                    return true;
                }

                previous = current;
            }

            if (contour.Closed)
            {
                var start = transform.MapPoint(points[0]);
                if (SegmentIntersectsRect(previous, start, rect))
                {
                    return true;
                }
            }
        }

        return false;
    }

    private static bool ContainsFillLocal(SKPath path, SKPoint point)
    {
        var contours = FlattenPath(path);
        if (contours.Count == 0)
        {
            return false;
        }

        return path.FillType switch
        {
            SKPathFillType.EvenOdd => ContainsEvenOdd(contours, point),
            _ => ContainsWinding(contours, point)
        };
    }

    private static bool ContainsStrokeLocal(SKPath path, SKPoint point, float tolerance)
    {
        var contours = FlattenPath(path);
        return ContainsStroke(contours, point, tolerance);
    }

    private static bool ContainsTransformedStroke(SKPath path, SKPoint point, SKMatrix transform, float tolerance)
    {
        var contours = FlattenPath(path);
        for (var i = 0; i < contours.Count; i++)
        {
            var points = contours[i].Points;
            for (var j = 0; j < points.Count; j++)
            {
                points[j] = transform.MapPoint(points[j]);
            }
        }

        return ContainsStroke(contours, point, tolerance);
    }

    private static bool ContainsStroke(List<FlattenedContour> contours, SKPoint point, float tolerance)
    {
        if (contours.Count == 0)
        {
            return false;
        }

        foreach (var contour in contours)
        {
            var points = contour.Points;
            if (points.Count == 0)
            {
                continue;
            }

            if (points.Count == 1)
            {
                if (Distance(points[0], point) <= tolerance)
                {
                    return true;
                }

                continue;
            }

            for (var i = 1; i < points.Count; i++)
            {
                if (DistanceToSegment(point, points[i - 1], points[i]) <= tolerance)
                {
                    return true;
                }
            }

            if (contour.Closed && DistanceToSegment(point, points[points.Count - 1], points[0]) <= tolerance)
            {
                return true;
            }
        }

        return false;
    }

    private static bool ContainsEvenOdd(List<FlattenedContour> contours, SKPoint point)
    {
        var inside = false;
        foreach (var contour in contours)
        {
            if (contour.Points.Count < 3)
            {
                continue;
            }

            if (CrossingCount(contour.Points, point) % 2 != 0)
            {
                inside = !inside;
            }
        }

        return inside;
    }

    private static bool ContainsWinding(List<FlattenedContour> contours, SKPoint point)
    {
        var winding = 0;
        foreach (var contour in contours)
        {
            if (contour.Points.Count < 3)
            {
                continue;
            }

            winding += WindingNumber(contour.Points, point);
        }

        return winding != 0;
    }

    private static int CrossingCount(List<SKPoint> points, SKPoint point)
    {
        var crossings = 0;
        for (var i = 0; i < points.Count; i++)
        {
            var a = points[i];
            var b = points[(i + 1) % points.Count];
            if (((a.Y > point.Y) != (b.Y > point.Y)) &&
                point.X < (b.X - a.X) * (point.Y - a.Y) / (b.Y - a.Y) + a.X)
            {
                crossings++;
            }
        }

        return crossings;
    }

    private static int WindingNumber(List<SKPoint> points, SKPoint point)
    {
        var winding = 0;
        for (var i = 0; i < points.Count; i++)
        {
            var a = points[i];
            var b = points[(i + 1) % points.Count];

            if (a.Y <= point.Y)
            {
                if (b.Y > point.Y && IsLeft(a, b, point) > 0f)
                {
                    winding++;
                }
            }
            else if (b.Y <= point.Y && IsLeft(a, b, point) < 0f)
            {
                winding--;
            }
        }

        return winding;
    }

    private static float IsLeft(SKPoint a, SKPoint b, SKPoint point)
    {
        return ((b.X - a.X) * (point.Y - a.Y)) - ((point.X - a.X) * (b.Y - a.Y));
    }

    private static bool HasClipGeometry(ClipPath? clipPath)
    {
        using var processingScope = SvgProcessingLimits.Enter("clip path hit testing");
        if (clipPath is null)
        {
            return false;
        }

        if (HasLocalClipGeometry(clipPath))
        {
            return true;
        }

        return HasClipGeometry(clipPath.Clip);
    }

    private static bool HasLocalClipGeometry(ClipPath clipPath)
    {
        if (clipPath.Clips is not { Count: > 0 })
        {
            return false;
        }

        foreach (var clip in clipPath.Clips)
        {
            if (HasPathClipGeometry(clip))
            {
                return true;
            }
        }

        return false;
    }

    private static bool HasPathClipGeometry(PathClip? clip)
    {
        if (clip is null)
        {
            return false;
        }

        if (clip.Path?.Commands is { Count: > 0 })
        {
            return true;
        }

        return HasClipGeometry(clip.Clip);
    }
}

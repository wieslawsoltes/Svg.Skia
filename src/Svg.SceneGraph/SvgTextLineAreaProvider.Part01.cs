using System;
using System.Collections.Generic;
using ShimSkiaSharp;

namespace Svg.Skia;

internal sealed partial class SvgTextLineAreaProvider
{

    private void GetVerticalLineExtents(float baselineX, float lineAdvance, out float lineLeft, out float lineRight)
    {
        GetVerticalLineExtents(
            baselineX,
            lineAdvance,
            _flow == SvgTextLineAreaFlow.VerticalRightToLeftColumns ? -1 : 1,
            out lineLeft,
            out lineRight);
    }

    private static void GetVerticalLineExtents(float baselineX, float lineAdvance, int blockProgression, out float lineLeft, out float lineRight)
    {
        if (blockProgression < 0)
        {
            lineLeft = baselineX - (lineAdvance * 0.25f);
            lineRight = baselineX + (lineAdvance * 0.85f);
            return;
        }

        lineLeft = baselineX - (lineAdvance * 0.85f);
        lineRight = baselineX + (lineAdvance * 0.25f);
    }

    private static bool HasFiniteHorizontalBounds(SKRect bounds)
    {
        return !float.IsNegativeInfinity(bounds.Left) && !float.IsPositiveInfinity(bounds.Right);
    }

    private static bool HasFiniteVerticalBounds(SKRect bounds)
    {
        return !float.IsNegativeInfinity(bounds.Top) && !float.IsPositiveInfinity(bounds.Bottom);
    }

    private static bool RangesOverlap(float firstStart, float firstEnd, float secondStart, float secondEnd)
    {
        return firstEnd > secondStart && firstStart < secondEnd;
    }

    private static SvgTextLineShape[] CopyShapes(IReadOnlyList<SvgTextLineShape> shapes)
    {
        if (shapes.Count == 0)
        {
            return Array.Empty<SvgTextLineShape>();
        }

        var copy = new SvgTextLineShape[shapes.Count];
        for (var i = 0; i < shapes.Count; i++)
        {
            copy[i] = shapes[i];
        }

        return copy;
    }

    private static SvgTextLineAreaFragment[] CopyIntervals(IReadOnlyList<SvgTextLineAreaFragment> intervals)
    {
        if (intervals.Count == 0)
        {
            return Array.Empty<SvgTextLineAreaFragment>();
        }

        var copy = new SvgTextLineAreaFragment[intervals.Count];
        for (var i = 0; i < intervals.Count; i++)
        {
            copy[i] = intervals[i];
        }

        return copy;
    }

    private static SvgTextLineAreaFragment[] CopyIntervalsForFlow(
        IReadOnlyList<SvgTextLineAreaFragment> intervals,
        bool reverseInlineOrder)
    {
        if (intervals.Count == 0)
        {
            return Array.Empty<SvgTextLineAreaFragment>();
        }

        var copy = CopyIntervals(intervals);
        if (!reverseInlineOrder || copy.Length <= 1)
        {
            return copy;
        }

        Array.Reverse(copy);
        return copy;
    }
}

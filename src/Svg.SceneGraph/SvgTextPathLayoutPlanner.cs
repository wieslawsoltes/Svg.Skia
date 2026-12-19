using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using ShimSkiaSharp;

namespace Svg.Skia;

internal static partial class SvgTextPathLayoutPlanner
{
    private const float TangentEpsilon = 1e-12f;

    internal readonly record struct PathSample(SKPoint Point, float Distance, bool StartsSubpath, bool ClosesSubpath);

    internal readonly record struct MappingOptions(float PathLength, bool IsClosedLoop, float StartOffset, float BaseVOffset);

    internal readonly record struct LinePlacementInput(float InlineOffset, float BaseVOffset, float Advance);

    internal readonly record struct LinePlacement(
        float InlineOffset,
        float BaseVOffset,
        float Advance,
        SKPoint Point,
        SKPoint Tangent,
        float RotationDegrees);

    internal readonly record struct ClusterPlacementInput(
        string Text,
        float Advance,
        float SpacingAfter,
        float RotationDegrees,
        float ScaleX);

    internal readonly record struct ClusterPlacement(
        string Text,
        SKPoint Point,
        float RotationDegrees,
        float ScaleX,
        float ScaleOriginX,
        float InlineOffset,
        float SampleOffset,
        float Advance);

    internal sealed class TextPathPlacementPlan
    {
        public TextPathPlacementPlan(string text, ClusterPlacement[] placements)
        {
            Text = text;
            Placements = placements;
        }

        public string Text { get; }

        public IReadOnlyList<ClusterPlacement> Placements { get; }
    }

    internal sealed class TextPathLinePlacementPlan
    {
        public TextPathLinePlacementPlan(LinePlacement[] placements)
        {
            Placements = placements;
        }

        public IReadOnlyList<LinePlacement> Placements { get; }
    }

    internal readonly record struct StretchClusterInput(float NaturalOffset, float NaturalAdvance, float SpacingAfter);

    internal readonly record struct StretchClusterPlacement(int ClusterIndex, float AdjustedOffset, float SpacingOffset, float ExtraGapOffset, float ScaleX);

    internal readonly record struct StretchTextClusterRange(int Start, int End);

    internal sealed class StretchClusterPlan
    {
        public StretchClusterPlan(float adjustedAdvance, StretchClusterPlacement[] placements)
        {
            AdjustedAdvance = adjustedAdvance;
            Placements = placements;
        }

        public float AdjustedAdvance { get; }

        public IReadOnlyList<StretchClusterPlacement> Placements { get; }
    }

    internal static bool TryCreatePlacementPlan(
        IReadOnlyList<ClusterPlacementInput> clusters,
        IReadOnlyList<PathSample> pathSamples,
        MappingOptions options,
        out TextPathPlacementPlan plan)
    {
        plan = new TextPathPlacementPlan(string.Empty, Array.Empty<ClusterPlacement>());
        if (clusters.Count == 0 || pathSamples.Count < 2)
        {
            return false;
        }

        var pathLength = ResolvePathLength(pathSamples, options.PathLength);
        if (pathLength <= 0f && !options.IsClosedLoop)
        {
            return false;
        }

        var currentOffset = options.StartOffset;
        var closedLoopEndOffset = options.IsClosedLoop && pathLength > 0f
            ? options.StartOffset + pathLength
            : float.PositiveInfinity;
        var pathSegmentIndex = 1;
        var previousSampleOffset = float.NegativeInfinity;
        var visibleText = new StringBuilder();
        var placements = new List<ClusterPlacement>(clusters.Count);

        for (var i = 0; i < clusters.Count; i++)
        {
            var cluster = clusters[i];
            var advance = IsValidPositiveAdvance(cluster.Advance) ? cluster.Advance : 0f;
            var clusterAdvance = advance + cluster.SpacingAfter;
            var glyphMidOffset = currentOffset + (advance * 0.5f);
            if (glyphMidOffset >= closedLoopEndOffset)
            {
                break;
            }

            var sampleOffset = glyphMidOffset;
            if (options.IsClosedLoop && pathLength > 0f)
            {
                sampleOffset = NormalizeClosedPathDistance(glyphMidOffset, pathLength);
            }
            else if (glyphMidOffset <= 0f)
            {
                currentOffset += clusterAdvance;
                continue;
            }

            if (!options.IsClosedLoop && glyphMidOffset >= pathLength)
            {
                break;
            }

            if (sampleOffset < previousSampleOffset)
            {
                pathSegmentIndex = 1;
            }

            previousSampleOffset = sampleOffset;

            if (!TryGetPointAndTangent(pathSamples, sampleOffset, ref pathSegmentIndex, out var rawPoint, out var tangent))
            {
                return false;
            }

            var angleDegrees = (float)(Math.Atan2(tangent.Y, tangent.X) * 180d / Math.PI);
            var finalAngleDegrees = angleDegrees + cluster.RotationDegrees;
            var baselineDirection = RotateTangent(tangent, cluster.RotationDegrees);
            var baselineNormal = new SKPoint(-baselineDirection.Y, baselineDirection.X);
            var point = new SKPoint(
                rawPoint.X + (baselineNormal.X * options.BaseVOffset) - (baselineDirection.X * advance * 0.5f),
                rawPoint.Y + (baselineNormal.Y * options.BaseVOffset) - (baselineDirection.Y * advance * 0.5f));

            placements.Add(new ClusterPlacement(
                cluster.Text,
                point,
                finalAngleDegrees,
                cluster.ScaleX,
                point.X,
                currentOffset,
                sampleOffset,
                advance));
            visibleText.Append(cluster.Text);

            if (i < clusters.Count - 1)
            {
                currentOffset += clusterAdvance;
            }
        }

        if (placements.Count == 0)
        {
            return false;
        }

        plan = new TextPathPlacementPlan(visibleText.ToString(), placements.ToArray());
        return true;
    }

    internal static bool TryCreateLinePlacementPlan(
        IReadOnlyList<LinePlacementInput> lines,
        IReadOnlyList<PathSample> pathSamples,
        MappingOptions options,
        bool isVertical,
        float lineAdvance,
        out TextPathLinePlacementPlan plan)
    {
        plan = new TextPathLinePlacementPlan(Array.Empty<LinePlacement>());
        if (lines.Count == 0 || pathSamples.Count < 2)
        {
            return false;
        }

        var pathLength = ResolvePathLength(pathSamples, options.PathLength);
        if (pathLength <= 0f && !options.IsClosedLoop)
        {
            return false;
        }

        var placements = new List<LinePlacement>(lines.Count);
        for (var i = 0; i < lines.Count; i++)
        {
            var line = lines[i];
            var inlineOffset = options.StartOffset + line.InlineOffset;
            var baseVOffset = options.BaseVOffset + line.BaseVOffset;
            if (isVertical && lineAdvance != 0f)
            {
                baseVOffset += lineAdvance * i;
            }

            if (!TryGetCurrentPosition(pathSamples, inlineOffset, baseVOffset, options.IsClosedLoop, out var point, out var tangent))
            {
                return false;
            }

            placements.Add(new LinePlacement(
                inlineOffset,
                baseVOffset,
                line.Advance,
                point,
                tangent,
                (float)(Math.Atan2(tangent.Y, tangent.X) * 180d / Math.PI)));
        }

        if (placements.Count == 0)
        {
            return false;
        }

        plan = new TextPathLinePlacementPlan(placements.ToArray());
        return true;
    }

    internal static bool TryCreateStretchClusterPlan(
        IReadOnlyList<StretchClusterInput> clusters,
        float naturalAdvance,
        float targetAdvance,
        bool distributeTextLengthGap,
        bool scaleGlyphsAndSpacing,
        out StretchClusterPlan plan)
    {
        plan = new StretchClusterPlan(0f, Array.Empty<StretchClusterPlacement>());
        if (clusters.Count == 0 || naturalAdvance <= 0f)
        {
            return false;
        }

        var totalSpacingAdvance = 0f;
        for (var i = 0; i < clusters.Count - 1; i++)
        {
            totalSpacingAdvance += clusters[i].SpacingAfter;
        }

        var naturalClusterAdvance = naturalAdvance + totalSpacingAdvance;
        if (naturalClusterAdvance <= 0f)
        {
            return false;
        }

        var adjustedAdvance = targetAdvance > 0f ? targetAdvance : naturalClusterAdvance;
        var scaleX = scaleGlyphsAndSpacing && adjustedAdvance > 0f
            ? adjustedAdvance / naturalClusterAdvance
            : 1f;
        var extraGapAdvance = 0f;
        if (distributeTextLengthGap)
        {
            if (clusters.Count <= 1 || targetAdvance <= 0f)
            {
                return false;
            }

            extraGapAdvance = (targetAdvance - naturalClusterAdvance) / (clusters.Count - 1);
        }

        var spacingOffset = 0f;
        var placements = new StretchClusterPlacement[clusters.Count];
        for (var i = 0; i < clusters.Count; i++)
        {
            placements[i] = new StretchClusterPlacement(
                i,
                (clusters[i].NaturalOffset + spacingOffset + (extraGapAdvance * i)) * scaleX,
                spacingOffset,
                extraGapAdvance * i,
                scaleX);

            if (i < clusters.Count - 1)
            {
                spacingOffset += clusters[i].SpacingAfter;
            }
        }

        plan = new StretchClusterPlan(adjustedAdvance, placements);
        return true;
    }

    internal static bool TryCreateStretchTextClusterRanges(
        string text,
        IReadOnlyList<int> shapedClusters,
        out StretchTextClusterRange[] ranges)
    {
        ranges = Array.Empty<StretchTextClusterRange>();
        if (string.IsNullOrEmpty(text) || shapedClusters.Count == 0)
        {
            return false;
        }

        var textElementRanges = CreateTextElementRanges(text);
        if (textElementRanges.Count == 0)
        {
            return false;
        }

        var starts = new SortedSet<int>();
        for (var i = 0; i < shapedClusters.Count; i++)
        {
            var clusterStart = shapedClusters[i];
            if (clusterStart < 0 || clusterStart >= text.Length)
            {
                return false;
            }

            if (!TryFindTextElementRange(textElementRanges, clusterStart, out var textElementRange))
            {
                return false;
            }

            starts.Add(textElementRange.Start);
        }

        if (starts.Count == 0)
        {
            return false;
        }

        var orderedStarts = new int[starts.Count];
        starts.CopyTo(orderedStarts);

        ranges = new StretchTextClusterRange[orderedStarts.Length];
        for (var i = 0; i < orderedStarts.Length; i++)
        {
            var start = orderedStarts[i];
            var end = i + 1 < orderedStarts.Length ? orderedStarts[i + 1] : text.Length;
            if (end <= start)
            {
                ranges = Array.Empty<StretchTextClusterRange>();
                return false;
            }

            ranges[i] = new StretchTextClusterRange(start, end);
        }

        return true;
    }

    internal static bool TryCreateFallbackStretchTextClusterRanges(
        string text,
        out StretchTextClusterRange[] ranges)
    {
        ranges = Array.Empty<StretchTextClusterRange>();
        if (string.IsNullOrEmpty(text))
        {
            return false;
        }

        var textElementRanges = CreateTextElementRanges(text);
        if (textElementRanges.Count == 0)
        {
            return false;
        }

        ranges = textElementRanges.ToArray();
        return true;
    }

    internal static bool TryWarpTextOutlinePath(
        SKPath glyphPath,
        IReadOnlyList<PathSample> pathSamples,
        MappingOptions options,
        out SKPath stretchedPath)
    {
        stretchedPath = new SKPath { FillType = glyphPath.FillType };
        if (glyphPath.Commands is null || glyphPath.Commands.Count == 0 || pathSamples.Count < 2)
        {
            return false;
        }

        var appendedCommand = false;
        for (var i = 0; i < glyphPath.Commands.Count; i++)
        {
            switch (glyphPath.Commands[i])
            {
                case MoveToPathCommand moveTo:
                    if (!TryMapTextPoint(new SKPoint(moveTo.X, moveTo.Y), pathSamples, options, out var movePoint))
                    {
                        return false;
                    }

                    stretchedPath.MoveTo(movePoint.X, movePoint.Y);
                    appendedCommand = true;
                    break;

                case LineToPathCommand lineTo:
                    if (!TryMapTextPoint(new SKPoint(lineTo.X, lineTo.Y), pathSamples, options, out var linePoint))
                    {
                        return false;
                    }

                    stretchedPath.LineTo(linePoint.X, linePoint.Y);
                    appendedCommand = true;
                    break;

                case QuadToPathCommand quadTo:
                    if (!TryMapTextPoint(new SKPoint(quadTo.X0, quadTo.Y0), pathSamples, options, out var quadControl) ||
                        !TryMapTextPoint(new SKPoint(quadTo.X1, quadTo.Y1), pathSamples, options, out var quadEnd))
                    {
                        return false;
                    }

                    stretchedPath.QuadTo(quadControl.X, quadControl.Y, quadEnd.X, quadEnd.Y);
                    appendedCommand = true;
                    break;

                case CubicToPathCommand cubicTo:
                    if (!TryMapTextPoint(new SKPoint(cubicTo.X0, cubicTo.Y0), pathSamples, options, out var cubicControl1) ||
                        !TryMapTextPoint(new SKPoint(cubicTo.X1, cubicTo.Y1), pathSamples, options, out var cubicControl2) ||
                        !TryMapTextPoint(new SKPoint(cubicTo.X2, cubicTo.Y2), pathSamples, options, out var cubicEnd))
                    {
                        return false;
                    }

                    stretchedPath.CubicTo(cubicControl1.X, cubicControl1.Y, cubicControl2.X, cubicControl2.Y, cubicEnd.X, cubicEnd.Y);
                    appendedCommand = true;
                    break;

                case AddRectPathCommand addRect:
                    if (!TryAppendStretchedRect(addRect.Rect, pathSamples, options, stretchedPath))
                    {
                        return false;
                    }

                    appendedCommand = true;
                    break;

                case AddRoundRectPathCommand addRoundRect:
                    if (!TryAppendStretchedRect(addRoundRect.Rect, pathSamples, options, stretchedPath))
                    {
                        return false;
                    }

                    appendedCommand = true;
                    break;

                case AddOvalPathCommand addOval:
                    if (!TryAppendStretchedEllipse(addOval.Rect, pathSamples, options, stretchedPath))
                    {
                        return false;
                    }

                    appendedCommand = true;
                    break;

                case AddCirclePathCommand addCircle:
                    if (!TryAppendStretchedEllipse(
                            SKRect.Create(
                                addCircle.X - addCircle.Radius,
                                addCircle.Y - addCircle.Radius,
                                addCircle.Radius * 2f,
                                addCircle.Radius * 2f),
                            pathSamples,
                            options,
                            stretchedPath))
                    {
                        return false;
                    }

                    appendedCommand = true;
                    break;

                case AddPolyPathCommand addPoly:
                    if (!TryAppendStretchedPoly(addPoly.Points, addPoly.Close, pathSamples, options, stretchedPath))
                    {
                        return false;
                    }

                    appendedCommand = true;
                    break;

                case ClosePathCommand:
                    stretchedPath.Close();
                    break;

                default:
                    return false;
            }
        }

        return appendedCommand && !stretchedPath.IsEmpty;
    }

    internal static bool TryWarpTextOutlinePathOrFallback(
        SKPath glyphPath,
        SKRect fallbackBounds,
        IReadOnlyList<PathSample> pathSamples,
        MappingOptions options,
        out SKPath stretchedPath)
    {
        if (TryWarpTextOutlinePath(glyphPath, pathSamples, options, out stretchedPath))
        {
            return true;
        }

        stretchedPath = new SKPath { FillType = glyphPath.FillType };
        if (!IsRenderableRect(fallbackBounds) ||
            !TryAppendStretchedRect(fallbackBounds, pathSamples, options, stretchedPath))
        {
            stretchedPath = new SKPath();
            return false;
        }

        return !stretchedPath.IsEmpty;
    }

    internal static bool TryMapTextPoint(
        SKPoint textPoint,
        IReadOnlyList<PathSample> pathSamples,
        MappingOptions options,
        out SKPoint mappedPoint)
    {
        mappedPoint = default;
        var pathLength = ResolvePathLength(pathSamples, options.PathLength);
        var distance = options.StartOffset + textPoint.X;
        if (options.IsClosedLoop)
        {
            distance = NormalizeClosedPathDistance(distance, pathLength);
        }
        else if (distance < 0f)
        {
            distance = 0f;
        }
        else if (distance > pathLength)
        {
            distance = pathLength;
        }

        if (!TryGetPointAndTangent(pathSamples, distance, out var rawPoint, out var tangent))
        {
            return false;
        }

        var normal = Normalize(new SKPoint(-tangent.Y, tangent.X));
        var vOffset = options.BaseVOffset + textPoint.Y;
        mappedPoint = new SKPoint(
            rawPoint.X + (normal.X * vOffset),
            rawPoint.Y + (normal.Y * vOffset));
        return true;
    }
}

#nullable enable

using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using ShimSkiaSharp;
using Svg;

namespace Svg.Skia;

internal readonly record struct SvgTextLayoutStyle(
    SvgTextDirection Direction,
    SvgUnicodeBidiMode UnicodeBidi,
    SvgWhiteSpace WhiteSpace,
    SvgTextWhiteSpaceModel WhiteSpaceModel,
    SvgTextLineBreakOptions LineBreakOptions)
{
    public SvgTextLayoutStyle(
        SvgTextDirection direction,
        SvgUnicodeBidiMode unicodeBidi,
        SvgWhiteSpace whiteSpace,
        SvgTextLineBreakOptions lineBreakOptions)
        : this(
            direction,
            unicodeBidi,
            whiteSpace,
            SvgTextWhiteSpaceModel.FromLegacy(whiteSpace),
            lineBreakOptions)
    {
    }

    public static SvgTextLayoutStyle Default { get; } = new(
        SvgTextDirection.LeftToRight,
        SvgUnicodeBidiMode.Normal,
        SvgWhiteSpace.Normal,
        SvgTextWhiteSpaceModel.Normal,
        new SvgTextLineBreakOptions(
            OverflowWrapAnywhere: false,
            WordBreakBreakAll: false,
            WordBreakKeepAll: false,
            LineBreakAnywhere: false,
            LineBreakLoose: false,
            StrictLineBreak: false));

    public bool AllowsSoftWrapping => WhiteSpaceModel.AllowsSoftWrapping;

    public bool PreservesLineEdgeWhitespace => WhiteSpaceModel.PreservesLineEdgeWhitespace;
}

internal readonly record struct SvgTextLayoutInputRun(
    int SourceRunIndex,
    string Text,
    SvgTextLayoutStyle Style);

internal readonly record struct SvgTextLayoutCodepoint(
    int CodepointIndex,
    string Text,
    int Scalar,
    int StartCharIndex,
    int CharLength,
    int SourceRunIndex,
    int ClusterIndex,
    SvgTextLayoutStyle Style);

internal readonly record struct SvgTextCluster(
    int ClusterIndex,
    int StartCodepointIndex,
    int CodepointCount,
    int StartCharIndex,
    int Length,
    int SourceRunIndex,
    string Text);

internal readonly record struct SvgTextLayoutResolvedRun(
    int RunIndex,
    int StartClusterIndex,
    int ClusterCount,
    int StartCharIndex,
    int Length,
    SvgTextDirection Direction,
    int BidiLevel,
    int[] SourceRunIndexes,
    string Text);

internal sealed class SvgTextLayoutPlan
{
    public SvgTextLayoutPlan(
        string text,
        SvgTextLayoutStyle paragraphStyle,
        SvgTextLayoutCodepoint[] codepoints,
        SvgTextCluster[] clusters,
        SvgTextLayoutResolvedRun[] logicalRuns,
        SvgTextLayoutResolvedRun[] visualRuns,
        SvgTextBreakOpportunity[] breakOpportunities,
        bool hasVisualReordering)
    {
        Text = text;
        ParagraphStyle = paragraphStyle;
        Codepoints = codepoints;
        Clusters = clusters;
        LogicalRuns = logicalRuns;
        VisualRuns = visualRuns;
        BreakOpportunities = breakOpportunities;
        HasVisualReordering = hasVisualReordering;
    }

    public string Text { get; }

    public SvgTextLayoutStyle ParagraphStyle { get; }

    public IReadOnlyList<SvgTextLayoutCodepoint> Codepoints { get; }

    public IReadOnlyList<SvgTextCluster> Clusters { get; }

    public IReadOnlyList<SvgTextLayoutResolvedRun> LogicalRuns { get; }

    public IReadOnlyList<SvgTextLayoutResolvedRun> VisualRuns { get; }

    public IReadOnlyList<SvgTextBreakOpportunity> BreakOpportunities { get; }

    public bool HasVisualReordering { get; }

    public IReadOnlyList<SvgTextLayoutResolvedRun> CreateVisualRunsForLine(int startCharIndex, int length)
    {
        return SvgTextLayoutPlanner.CreateVisualRunsForLine(this, startCharIndex, length);
    }
}

internal static partial class SvgTextLayoutPlanner
{
    private readonly record struct WrappedClusterSegment(
        int StartClusterIndex,
        int ClusterCount,
        float Advance,
        bool ForcesLineBreak);

    private readonly record struct WrappedClusterLine(
        int LineIndex,
        int StartClusterIndex,
        int ClusterCount,
        float NaturalAdvance,
        bool Overflows);

    public static SvgTextLayoutPlan Create(
        string text,
        SvgTextDirection direction,
        SvgUnicodeBidiMode unicodeBidi,
        SvgWhiteSpace whiteSpace,
        SvgTextLineBreakOptions lineBreakOptions)
    {
        var style = new SvgTextLayoutStyle(
            direction,
            unicodeBidi,
            whiteSpace,
            SvgTextWhiteSpaceModel.FromLegacy(whiteSpace),
            lineBreakOptions);
        return Create([new SvgTextLayoutInputRun(0, text, style)], style);
    }

    public static SvgTextLayoutPlan Create(
        IReadOnlyList<SvgTextLayoutInputRun> runs,
        SvgTextLayoutStyle paragraphStyle)
    {
        if (runs.Count == 0)
        {
            return new SvgTextLayoutPlan(
                string.Empty,
                paragraphStyle,
                Array.Empty<SvgTextLayoutCodepoint>(),
                Array.Empty<SvgTextCluster>(),
                Array.Empty<SvgTextLayoutResolvedRun>(),
                Array.Empty<SvgTextLayoutResolvedRun>(),
                Array.Empty<SvgTextBreakOpportunity>(),
                hasVisualReordering: false);
        }

        var codepoints = CreateCodepoints(runs, out var text);
        var clusters = CreateClusters(codepoints, text);
        ApplyClusterIndexes(codepoints, clusters);

        var logicalRuns = CreateResolvedRuns(text, codepoints, clusters, paragraphStyle, visualOrder: false);
        var visualRuns = CreateResolvedRuns(text, codepoints, clusters, paragraphStyle, visualOrder: true);
        var breakOpportunities = CreateBreakOpportunities(codepoints);
        var hasVisualReordering = HasVisualReordering(logicalRuns, visualRuns);
        var immutableCodepoints = new SvgTextLayoutCodepoint[codepoints.Count];
        for (var i = 0; i < codepoints.Count; i++)
        {
            immutableCodepoints[i] = codepoints[i].ToImmutable();
        }

        return new SvgTextLayoutPlan(
            text,
            paragraphStyle,
            immutableCodepoints,
            clusters,
            logicalRuns,
            visualRuns,
            breakOpportunities,
            hasVisualReordering);
    }

    public static IReadOnlyList<SvgTextLayoutResolvedRun> CreateVisualRunsForLine(
        SvgTextLayoutPlan plan,
        int startCharIndex,
        int length)
    {
        if (length <= 0 || plan.LogicalRuns.Count == 0)
        {
            return Array.Empty<SvgTextLayoutResolvedRun>();
        }

        var paragraphRuns = plan.LogicalRuns
            .Select(static run => new SvgTextBidiRun(run.StartCharIndex, run.Length, run.Direction, run.BidiLevel))
            .ToArray();
        var lineBidiRuns = SvgTextBidiResolver.CreateLineVisualRuns(
            paragraphRuns,
            startCharIndex,
            length,
            plan.ParagraphStyle.Direction);
        if (lineBidiRuns.Count == 0)
        {
            return Array.Empty<SvgTextLayoutResolvedRun>();
        }

        var result = new List<SvgTextLayoutResolvedRun>(lineBidiRuns.Count);
        for (var i = 0; i < lineBidiRuns.Count; i++)
        {
            var lineRun = lineBidiRuns[i];
            var runClusters = GetRunClusters(lineRun, plan.Clusters, assignedVisualClusters: null);
            if (runClusters.Count == 0)
            {
                continue;
            }

            result.Add(CreateResolvedRun(
                result.Count,
                plan.Text,
                plan.Codepoints,
                runClusters,
                lineRun.Direction,
                lineRun.Level));
        }

        return MergeAdjacentCompatibleRuns(result);
    }

    public static SvgTextLayoutResolvedRun[] CreateLineScopedVisualRuns(
        SvgTextLayoutPlan plan,
        int startCharIndex,
        int length)
    {
        if (plan.Codepoints.Count == 0 || length <= 0)
        {
            return Array.Empty<SvgTextLayoutResolvedRun>();
        }

        var endCharIndex = startCharIndex + length;
        var inputRuns = new List<SvgTextLayoutInputRun>();
        var firstClusterIndex = -1;
        for (var i = 0; i < plan.Codepoints.Count; i++)
        {
            var codepoint = plan.Codepoints[i];
            var codepointEnd = codepoint.StartCharIndex + codepoint.CharLength;
            if (codepoint.StartCharIndex < startCharIndex || codepointEnd > endCharIndex)
            {
                continue;
            }

            if (firstClusterIndex < 0)
            {
                firstClusterIndex = codepoint.ClusterIndex;
            }

            inputRuns.Add(new SvgTextLayoutInputRun(codepoint.SourceRunIndex, codepoint.Text, codepoint.Style));
        }

        if (inputRuns.Count == 0)
        {
            return Array.Empty<SvgTextLayoutResolvedRun>();
        }

        var linePlan = Create(inputRuns, plan.ParagraphStyle);
        var visualRuns = new SvgTextLayoutResolvedRun[linePlan.VisualRuns.Count];
        for (var i = 0; i < linePlan.VisualRuns.Count; i++)
        {
            var visualRun = linePlan.VisualRuns[i];
            visualRuns[i] = visualRun with
            {
                RunIndex = i,
                StartClusterIndex = firstClusterIndex + visualRun.StartClusterIndex,
                StartCharIndex = startCharIndex + visualRun.StartCharIndex
            };
        }

        return visualRuns;
    }

    public static SvgTextWrappedLayoutResult CreateWrappedLayout(
        SvgTextLayoutPlan plan,
        IReadOnlyList<float> clusterAdvances,
        SvgTextWrappedLayoutOptions options)
    {
        if (plan is null)
        {
            throw new ArgumentNullException(nameof(plan));
        }

        if (plan.Clusters.Count == 0 ||
            options.EffectiveInlineSize <= 0f)
        {
            return new SvgTextWrappedLayoutResult(
                Array.Empty<SvgTextWrappedLayoutLine>(),
                SvgTextDomMetrics.Empty,
                SKRect.Empty,
                0f);
        }

        var advances = CreateClusterAdvances(plan.Clusters.Count, clusterAdvances);
        var segments = CreateWrappedClusterSegments(plan, advances);
        var lines = CreateWrappedClusterLines(plan, segments, options);
        if (lines.Count == 0)
        {
            return new SvgTextWrappedLayoutResult(
                Array.Empty<SvgTextWrappedLayoutLine>(),
                SvgTextDomMetrics.Empty,
                SKRect.Empty,
                0f);
        }

        var targetAdvances = CreateWrappedTextLengthTargets(lines, options);
        var inlineProgression = GetWrappedInlineProgression(plan, options.Flow);
        var blockProgression = GetWrappedBlockProgression(options.Flow);
        var layoutLines = new List<SvgTextWrappedLayoutLine>(lines.Count);
        var domClusters = new List<SvgTextDomClusterMetric>(plan.Clusters.Count);
        var bounds = SKRect.Empty;
        var computedTextLength = 0f;
        var domCharCount = 0;

        for (var lineIndex = 0; lineIndex < lines.Count; lineIndex++)
        {
            var line = lines[lineIndex];
            var lineTargetAdvance = lineIndex < targetAdvances.Length
                ? targetAdvances[lineIndex]
                : line.NaturalAdvance;
            var visualRuns = CreateLineScopedVisualRuns(
                plan,
                plan.Clusters[line.StartClusterIndex].StartCharIndex,
                GetWrappedLineCharLength(plan, line));
            var visualClusterIndexes = CreateWrappedVisualClusterOrder(plan, line, visualRuns);
            var baselineOrigin = GetWrappedLineOrigin(options, line.LineIndex, blockProgression, inlineProgression);
            var placements = CreateWrappedClusterPlacements(
                plan,
                visualClusterIndexes,
                advances,
                options,
                baselineOrigin,
                inlineProgression,
                line.NaturalAdvance,
                lineTargetAdvance,
                line.Overflows,
                out var overflowMarker,
                out var renderedAdvance,
                out var lineBounds);

            layoutLines.Add(new SvgTextWrappedLayoutLine(
                line.LineIndex,
                options.Flow,
                baselineOrigin,
                options.EffectiveInlineSize,
                line.NaturalAdvance,
                renderedAdvance,
                inlineProgression,
                placements,
                visualRuns,
                overflowMarker,
                lineBounds));
            UnionWrappedBounds(ref bounds, lineBounds);
            AppendWrappedDomClusters(placements, options.Flow, inlineProgression, lineStartOffset: computedTextLength, domClusters, ref domCharCount);
            computedTextLength += options.HasTextLength ? lineTargetAdvance : line.NaturalAdvance;
        }

        domClusters.Sort(static (left, right) => left.StartCharIndex != right.StartCharIndex
            ? left.StartCharIndex.CompareTo(right.StartCharIndex)
            : left.CharLength.CompareTo(right.CharLength));

        return new SvgTextWrappedLayoutResult(
            layoutLines,
            new SvgTextDomMetrics(domClusters, domCharCount, computedTextLength),
            bounds,
            computedTextLength);
    }

    private static float[] CreateClusterAdvances(int clusterCount, IReadOnlyList<float> clusterAdvances)
    {
        var advances = new float[clusterCount];
        for (var i = 0; i < advances.Length; i++)
        {
            advances[i] = i < clusterAdvances.Count
                ? Math.Max(0f, clusterAdvances[i])
                : 0f;
        }

        return advances;
    }

    private static List<WrappedClusterSegment> CreateWrappedClusterSegments(
        SvgTextLayoutPlan plan,
        IReadOnlyList<float> advances)
    {
        var segments = new List<WrappedClusterSegment>();
        var segmentStart = 0;
        var segmentAdvance = 0f;

        void FlushSegment(int endClusterIndex, bool forcesLineBreak)
        {
            if (endClusterIndex >= segmentStart)
            {
                segments.Add(new WrappedClusterSegment(
                    segmentStart,
                    endClusterIndex - segmentStart + 1,
                    segmentAdvance,
                    forcesLineBreak));
            }
            else if (forcesLineBreak)
            {
                segments.Add(new WrappedClusterSegment(segmentStart, 0, 0f, true));
            }

            segmentStart = endClusterIndex + 1;
            segmentAdvance = 0f;
        }

        for (var clusterIndex = 0; clusterIndex < plan.Clusters.Count; clusterIndex++)
        {
            segmentAdvance += advances[clusterIndex];
            if (ForcesWrappedBreakAfterCluster(plan, clusterIndex))
            {
                FlushSegment(clusterIndex, forcesLineBreak: true);
                continue;
            }

            if (AllowsWrappedBreakAfterCluster(plan, clusterIndex))
            {
                FlushSegment(clusterIndex, forcesLineBreak: false);
            }
        }

        if (segmentStart < plan.Clusters.Count)
        {
            FlushSegment(plan.Clusters.Count - 1, forcesLineBreak: false);
        }

        return segments;
    }

    private static List<WrappedClusterLine> CreateWrappedClusterLines(
        SvgTextLayoutPlan plan,
        IReadOnlyList<WrappedClusterSegment> segments,
        SvgTextWrappedLayoutOptions options)
    {
        var lines = new List<WrappedClusterLine>();
        var maxLineCount = Math.Min(
            Math.Max(1, options.Wrapping.EffectiveMaxLineSearchCount),
            Math.Max(1, plan.Clusters.Count + 1));
        var lineStart = -1;
        var lineClusterCount = 0;
        var lineAdvance = 0f;

        void FlushLine(bool overflows)
        {
            if (lineStart < 0 || lineClusterCount <= 0)
            {
                lineStart = -1;
                lineClusterCount = 0;
                lineAdvance = 0f;
                return;
            }

            lines.Add(new WrappedClusterLine(lines.Count, lineStart, lineClusterCount, lineAdvance, overflows));
            lineStart = -1;
            lineClusterCount = 0;
            lineAdvance = 0f;
        }

        for (var segmentIndex = 0; segmentIndex < segments.Count && lines.Count < maxLineCount; segmentIndex++)
        {
            var segment = segments[segmentIndex];
            if (segment.ClusterCount == 0)
            {
                FlushLine(overflows: false);
                continue;
            }

            if (lineStart < 0)
            {
                lineStart = segment.StartClusterIndex;
            }

            var candidateAdvance = lineAdvance + segment.Advance;
            if (lineClusterCount > 0 &&
                candidateAdvance > options.EffectiveInlineSize + options.Wrapping.EffectiveTextLengthTolerance)
            {
                FlushLine(overflows: false);
                if (lines.Count >= maxLineCount)
                {
                    break;
                }

                lineStart = segment.StartClusterIndex;
                candidateAdvance = segment.Advance;
            }

            lineClusterCount += segment.ClusterCount;
            lineAdvance = candidateAdvance;

            if (segment.ForcesLineBreak)
            {
                // A forced break ends the line, but an over-long line still overflows (text-overflow marker).
                FlushLine(lineAdvance > options.EffectiveInlineSize + options.Wrapping.EffectiveTextLengthTolerance);
                continue;
            }

            if (lineClusterCount == segment.ClusterCount &&
                segment.Advance > options.EffectiveInlineSize + options.Wrapping.EffectiveTextLengthTolerance)
            {
                FlushLine(overflows: true);
            }
        }

        if (lines.Count < maxLineCount)
        {
            FlushLine(lineAdvance > options.EffectiveInlineSize + options.Wrapping.EffectiveTextLengthTolerance);
        }

        return lines;
    }

    private static float[] CreateWrappedTextLengthTargets(
        IReadOnlyList<WrappedClusterLine> lines,
        SvgTextWrappedLayoutOptions options)
    {
        var targets = new float[lines.Count];
        if (!options.HasTextLength || lines.Count == 0)
        {
            for (var i = 0; i < targets.Length; i++)
            {
                targets[i] = lines[i].NaturalAdvance;
            }

            return targets;
        }

        var totalNaturalAdvance = 0f;
        for (var i = 0; i < lines.Count; i++)
        {
            totalNaturalAdvance += Math.Max(0f, lines[i].NaturalAdvance);
        }

        if (totalNaturalAdvance <= options.Wrapping.EffectiveTextLengthTolerance)
        {
            var equalTarget = options.TextLength / lines.Count;
            for (var i = 0; i < targets.Length; i++)
            {
                targets[i] = equalTarget;
            }

            return targets;
        }

        var assigned = 0f;
        var lastNonEmptyLine = -1;
        for (var i = 0; i < lines.Count; i++)
        {
            if (lines[i].NaturalAdvance <= 0f)
            {
                targets[i] = 0f;
                continue;
            }

            lastNonEmptyLine = i;
            targets[i] = options.TextLength * lines[i].NaturalAdvance / totalNaturalAdvance;
            assigned += targets[i];
        }

        if (lastNonEmptyLine >= 0)
        {
            targets[lastNonEmptyLine] += options.TextLength - assigned;
        }

        return targets;
    }

    private static SvgTextWrappedClusterPlacement[] CreateWrappedClusterPlacements(
        SvgTextLayoutPlan plan,
        IReadOnlyList<int> visualClusterIndexes,
        IReadOnlyList<float> advances,
        SvgTextWrappedLayoutOptions options,
        SKPoint baselineOrigin,
        int inlineProgression,
        float naturalAdvance,
        float targetAdvance,
        bool overflows,
        out SvgTextOverflowMarkerPlacement? overflowMarker,
        out float renderedAdvance,
        out SKRect bounds)
    {
        overflowMarker = null;
        bounds = SKRect.Empty;
        var placements = new List<SvgTextWrappedClusterPlacement>(visualClusterIndexes.Count);
        var visibleClusterCount = visualClusterIndexes.Count;
        var markerAdvance = options.HasOverflowMarker && overflows
            ? Math.Max(0f, options.OverflowMarkerAdvance)
            : 0f;
        var availableAdvance = markerAdvance > 0f
            ? Math.Max(0f, options.EffectiveInlineSize - markerAdvance)
            : float.PositiveInfinity;
        if (!float.IsPositiveInfinity(availableAdvance))
        {
            visibleClusterCount = 0;
            var used = 0f;
            for (var i = 0; i < visualClusterIndexes.Count; i++)
            {
                var clusterAdvance = advances[visualClusterIndexes[i]];
                if (used + clusterAdvance > availableAdvance + options.Wrapping.EffectiveTextLengthTolerance)
                {
                    break;
                }

                used += clusterAdvance;
                visibleClusterCount++;
            }
        }

        var applyTextLength = options.HasTextLength &&
                              naturalAdvance > options.Wrapping.EffectiveTextLengthTolerance &&
                              Math.Abs(targetAdvance - naturalAdvance) > options.Wrapping.EffectiveTextLengthTolerance &&
                              visibleClusterCount > 0;
        var scale = applyTextLength && options.LengthAdjust == SvgTextLengthAdjust.SpacingAndGlyphs
            ? targetAdvance / naturalAdvance
            : 1f;
        var extraGap = applyTextLength &&
                       options.LengthAdjust == SvgTextLengthAdjust.Spacing &&
                       visibleClusterCount > 1
            ? (targetAdvance - naturalAdvance) / (visibleClusterCount - 1)
            : 0f;
        var inlineOffset = 0f;

        for (var i = 0; i < visibleClusterCount; i++)
        {
            var clusterIndex = visualClusterIndexes[i];
            var cluster = plan.Clusters[clusterIndex];
            var point = GetWrappedInlinePoint(options.Flow, baselineOrigin, inlineProgression, inlineOffset);
            var advance = Math.Max(0f, advances[clusterIndex] * scale);
            var placement = new SvgTextWrappedClusterPlacement(
                clusterIndex,
                new SvgTextIndexRange(cluster.StartCharIndex, cluster.Length),
                cluster.Text,
                ResolveClusterDirection(plan, clusterIndex),
                point,
                inlineOffset,
                advance,
                scale);
            placements.Add(placement);
            UnionWrappedBounds(ref bounds, CreateWrappedInlineBounds(options.Flow, point, advance, inlineProgression));
            inlineOffset += advance;
            if (i + 1 < visibleClusterCount)
            {
                inlineOffset = Math.Max(0f, inlineOffset + extraGap);
            }
        }

        if (markerAdvance > 0f && options.OverflowMarker is not null)
        {
            var markerPoint = GetWrappedInlinePoint(options.Flow, baselineOrigin, inlineProgression, inlineOffset);
            overflowMarker = new SvgTextOverflowMarkerPlacement(
                options.OverflowMarker,
                markerPoint,
                inlineOffset,
                markerAdvance);
            UnionWrappedBounds(ref bounds, CreateWrappedInlineBounds(options.Flow, markerPoint, markerAdvance, inlineProgression));
            inlineOffset += markerAdvance;
        }

        renderedAdvance = options.HasTextLength && markerAdvance <= 0f
            ? Math.Max(0f, targetAdvance)
            : Math.Max(0f, inlineOffset);
        return placements.ToArray();
    }

}

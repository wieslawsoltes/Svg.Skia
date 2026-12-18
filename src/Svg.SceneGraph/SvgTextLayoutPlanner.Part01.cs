using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using ShimSkiaSharp;
using Svg;

namespace Svg.Skia;

internal static partial class SvgTextLayoutPlanner
{

    private static int[] CreateWrappedVisualClusterOrder(
        SvgTextLayoutPlan plan,
        WrappedClusterLine line,
        IReadOnlyList<SvgTextLayoutResolvedRun> visualRuns)
    {
        var lineStart = line.StartClusterIndex;
        var lineEnd = line.StartClusterIndex + line.ClusterCount;
        var result = new List<int>(line.ClusterCount);
        var assigned = new HashSet<int>();

        for (var runIndex = 0; runIndex < visualRuns.Count; runIndex++)
        {
            var run = visualRuns[runIndex];
            var runClusters = new List<int>();
            for (var clusterIndex = lineStart; clusterIndex < lineEnd; clusterIndex++)
            {
                var cluster = plan.Clusters[clusterIndex];
                if (!RangeIntersects(
                        cluster.StartCharIndex,
                        cluster.StartCharIndex + cluster.Length,
                        run.StartCharIndex,
                        run.StartCharIndex + run.Length))
                {
                    continue;
                }

                runClusters.Add(clusterIndex);
            }

            if (run.Direction == SvgTextDirection.RightToLeft)
            {
                runClusters.Reverse();
            }

            for (var i = 0; i < runClusters.Count; i++)
            {
                if (assigned.Add(runClusters[i]))
                {
                    result.Add(runClusters[i]);
                }
            }
        }

        for (var clusterIndex = lineStart; clusterIndex < lineEnd; clusterIndex++)
        {
            if (assigned.Add(clusterIndex))
            {
                result.Add(clusterIndex);
            }
        }

        return result.ToArray();
    }

    private static void AppendWrappedDomClusters(
        IReadOnlyList<SvgTextWrappedClusterPlacement> placements,
        SvgTextLayoutFlow flow,
        int inlineProgression,
        float lineStartOffset,
        List<SvgTextDomClusterMetric> domClusters,
        ref int domCharCount)
    {
        for (var i = 0; i < placements.Count; i++)
        {
            var placement = placements[i];
            var endPoint = GetWrappedInlinePoint(flow, placement.Point, inlineProgression, placement.Advance);

            domClusters.Add(new SvgTextDomClusterMetric(
                placement.Utf16Range.Start,
                placement.Utf16Range.Length,
                lineStartOffset + placement.InlineOffset,
                lineStartOffset + placement.InlineOffset + placement.Advance,
                placement.Point,
                endPoint,
                CreateWrappedInlineBounds(flow, placement.Point, placement.Advance, inlineProgression),
                0f));
            domCharCount = Math.Max(domCharCount, placement.Utf16Range.End);
        }
    }

    private static bool AllowsWrappedBreakAfterCluster(SvgTextLayoutPlan plan, int clusterIndex)
    {
        return HasWrappedBreakAfterCluster(plan, clusterIndex, includeForced: false);
    }

    private static bool ForcesWrappedBreakAfterCluster(SvgTextLayoutPlan plan, int clusterIndex)
    {
        return plan.Clusters[clusterIndex].Text.IndexOf('\n') >= 0 ||
               HasWrappedBreakAfterCluster(plan, clusterIndex, includeForced: true, forcedOnly: true);
    }

    private static bool HasWrappedBreakAfterCluster(
        SvgTextLayoutPlan plan,
        int clusterIndex,
        bool includeForced,
        bool forcedOnly = false)
    {
        var cluster = plan.Clusters[clusterIndex];
        var clusterLastCodepointIndex = cluster.StartCodepointIndex + cluster.CodepointCount - 1;
        for (var i = 0; i < plan.BreakOpportunities.Count; i++)
        {
            var opportunity = plan.BreakOpportunities[i];
            if (!includeForced && opportunity.Kind == SvgTextBreakOpportunityKind.ForcedLine)
            {
                continue;
            }

            if (forcedOnly && opportunity.Kind != SvgTextBreakOpportunityKind.ForcedLine)
            {
                continue;
            }

            if (opportunity.BeforeCodepointIndex <= clusterLastCodepointIndex &&
                opportunity.AfterCodepointIndex > clusterLastCodepointIndex)
            {
                return true;
            }
        }

        return false;
    }

    private static int GetWrappedLineCharLength(SvgTextLayoutPlan plan, WrappedClusterLine line)
    {
        var first = plan.Clusters[line.StartClusterIndex];
        var last = plan.Clusters[line.StartClusterIndex + line.ClusterCount - 1];
        return last.StartCharIndex + last.Length - first.StartCharIndex;
    }

    private static SvgTextDirection ResolveClusterDirection(SvgTextLayoutPlan plan, int clusterIndex)
    {
        var cluster = plan.Clusters[clusterIndex];
        for (var i = 0; i < plan.LogicalRuns.Count; i++)
        {
            var run = plan.LogicalRuns[i];
            if (RangeIntersects(
                    cluster.StartCharIndex,
                    cluster.StartCharIndex + cluster.Length,
                    run.StartCharIndex,
                    run.StartCharIndex + run.Length))
            {
                return run.Direction;
            }
        }

        return plan.ParagraphStyle.Direction;
    }

    private static int GetWrappedInlineProgression(SvgTextLayoutPlan plan, SvgTextLayoutFlow flow)
    {
        return flow switch
        {
            SvgTextLayoutFlow.HorizontalRightToLeft => -1,
            SvgTextLayoutFlow.VerticalLeftToRightColumns or SvgTextLayoutFlow.VerticalRightToLeftColumns =>
                plan.ParagraphStyle.Direction == SvgTextDirection.RightToLeft ? -1 : 1,
            _ => 1
        };
    }

    private static int GetWrappedBlockProgression(SvgTextLayoutFlow flow)
    {
        return flow == SvgTextLayoutFlow.VerticalRightToLeftColumns ? -1 : 1;
    }

    private static SKPoint GetWrappedLineOrigin(
        SvgTextWrappedLayoutOptions options,
        int lineIndex,
        int blockProgression,
        int inlineProgression)
    {
        if (options.Flow is SvgTextLayoutFlow.VerticalLeftToRightColumns or SvgTextLayoutFlow.VerticalRightToLeftColumns)
        {
            var x = options.Origin.X + (lineIndex * options.EffectiveLineAdvance * blockProgression);
            var y = inlineProgression < 0
                ? options.Origin.Y + options.EffectiveInlineSize
                : options.Origin.Y;
            return new SKPoint(x, y);
        }

        var originX = inlineProgression < 0
            ? options.Origin.X + options.EffectiveInlineSize
            : options.Origin.X;
        var originY = options.Origin.Y + (lineIndex * options.EffectiveLineAdvance);
        return new SKPoint(originX, originY);
    }

    private static SKPoint GetWrappedInlinePoint(
        SvgTextLayoutFlow flow,
        SKPoint origin,
        int inlineProgression,
        float inlineOffset)
    {
        return flow is SvgTextLayoutFlow.VerticalLeftToRightColumns or SvgTextLayoutFlow.VerticalRightToLeftColumns
            ? new SKPoint(origin.X, origin.Y + (inlineOffset * inlineProgression))
            : new SKPoint(origin.X + (inlineOffset * inlineProgression), origin.Y);
    }

    private static SKRect CreateWrappedInlineBounds(
        SvgTextLayoutFlow flow,
        SKPoint point,
        float advance,
        int inlineProgression)
    {
        if (flow is SvgTextLayoutFlow.VerticalLeftToRightColumns or SvgTextLayoutFlow.VerticalRightToLeftColumns)
        {
            var endY = point.Y + (advance * inlineProgression);
            return new SKRect(
                point.X - 0.5f,
                Math.Min(point.Y, endY),
                point.X + 0.5f,
                Math.Max(point.Y, endY));
        }

        var endX = point.X + (advance * inlineProgression);
        return new SKRect(
            Math.Min(point.X, endX),
            point.Y - 0.5f,
            Math.Max(point.X, endX),
            point.Y + 0.5f);
    }

    private static void UnionWrappedBounds(ref SKRect bounds, SKRect next)
    {
        if (next.IsEmpty)
        {
            return;
        }

        if (bounds.IsEmpty)
        {
            bounds = next;
            return;
        }

        bounds = new SKRect(
            Math.Min(bounds.Left, next.Left),
            Math.Min(bounds.Top, next.Top),
            Math.Max(bounds.Right, next.Right),
            Math.Max(bounds.Bottom, next.Bottom));
    }

    private static bool RangeIntersects(int firstStart, int firstEnd, int secondStart, int secondEnd)
    {
        return firstStart < secondEnd && secondStart < firstEnd;
    }

    private sealed class MutableCodepoint
    {
        public MutableCodepoint(
            int codepointIndex,
            string text,
            int scalar,
            int startCharIndex,
            int charLength,
            int sourceRunIndex,
            SvgTextLayoutStyle style)
        {
            CodepointIndex = codepointIndex;
            Text = text;
            Scalar = scalar;
            StartCharIndex = startCharIndex;
            CharLength = charLength;
            SourceRunIndex = sourceRunIndex;
            Style = style;
        }

        public int CodepointIndex { get; }

        public string Text { get; }

        public int Scalar { get; }

        public int StartCharIndex { get; }

        public int CharLength { get; }

        public int SourceRunIndex { get; }

        public int ClusterIndex { get; set; } = -1;

        public SvgTextLayoutStyle Style { get; }

        public SvgTextLayoutCodepoint ToImmutable() => new(
            CodepointIndex,
            Text,
            Scalar,
            StartCharIndex,
            CharLength,
            SourceRunIndex,
            ClusterIndex,
            Style);
    }

    private static List<MutableCodepoint> CreateCodepoints(IReadOnlyList<SvgTextLayoutInputRun> runs, out string text)
    {
        var codepoints = new List<MutableCodepoint>();
        var builder = new StringBuilder();
        for (var runIndex = 0; runIndex < runs.Count; runIndex++)
        {
            var run = runs[runIndex];
            var runText = run.Text ?? string.Empty;
            var charIndex = 0;
            while (charIndex < runText.Length)
            {
                var localCharIndex = charIndex;
                var scalar = char.ConvertToUtf32(runText, charIndex);
                charIndex += scalar > 0xFFFF ? 2 : 1;

                var codepointText = char.ConvertFromUtf32(scalar);
                codepoints.Add(new MutableCodepoint(
                    codepoints.Count,
                    codepointText,
                    scalar,
                    builder.Length + localCharIndex,
                    codepointText.Length,
                    run.SourceRunIndex,
                    run.Style));
            }

            builder.Append(runText);
        }

        text = builder.ToString();
        return codepoints;
    }

    private static SvgTextCluster[] CreateClusters(IReadOnlyList<MutableCodepoint> codepoints, string text)
    {
        if (codepoints.Count == 0)
        {
            return Array.Empty<SvgTextCluster>();
        }

        var resolver = SvgDefaultTextBoundaryResolver.Instance;
        var clusterStartCharIndexes = new HashSet<int>(resolver.GetGraphemeClusterStartCharIndexes(text));
        var codepointTexts = codepoints.Select(static codepoint => codepoint.Text).ToArray();
        var clusters = new List<SvgTextCluster>();
        var clusterStart = 0;

        for (var i = 1; i < codepoints.Count; i++)
        {
            var startsNewCluster = clusterStartCharIndexes.Contains(codepoints[i].StartCharIndex) &&
                                   resolver.IsGraphemeClusterBoundary(codepointTexts, i - 1, i);
            if (startsNewCluster)
            {
                clusters.Add(CreateCluster(clusters.Count, clusterStart, i - 1, codepoints, text));
                clusterStart = i;
            }
        }

        clusters.Add(CreateCluster(clusters.Count, clusterStart, codepoints.Count - 1, codepoints, text));
        return clusters.ToArray();
    }

    private static SvgTextCluster CreateCluster(
        int clusterIndex,
        int startCodepointIndex,
        int endCodepointIndex,
        IReadOnlyList<MutableCodepoint> codepoints,
        string text)
    {
        var first = codepoints[startCodepointIndex];
        var last = codepoints[endCodepointIndex];
        var startCharIndex = first.StartCharIndex;
        var endCharIndex = last.StartCharIndex + last.CharLength;
        var sourceRunIndex = first.SourceRunIndex;
        for (var i = startCodepointIndex + 1; i <= endCodepointIndex; i++)
        {
            if (codepoints[i].SourceRunIndex != sourceRunIndex)
            {
                sourceRunIndex = -1;
                break;
            }
        }

        return new SvgTextCluster(
            clusterIndex,
            startCodepointIndex,
            endCodepointIndex - startCodepointIndex + 1,
            startCharIndex,
            endCharIndex - startCharIndex,
            sourceRunIndex,
            text.Substring(startCharIndex, endCharIndex - startCharIndex));
    }

    private static SvgTextLayoutResolvedRun CreateResolvedRun(
        int runIndex,
        string text,
        IReadOnlyList<SvgTextLayoutCodepoint> codepoints,
        IReadOnlyList<SvgTextCluster> clusters,
        SvgTextDirection direction,
        int bidiLevel)
    {
        var startClusterIndex = clusters.Min(static cluster => cluster.ClusterIndex);
        var endClusterIndex = clusters.Max(static cluster => cluster.ClusterIndex);
        var startCharIndex = clusters.Min(static cluster => cluster.StartCharIndex);
        var endCharIndex = clusters.Max(static cluster => cluster.StartCharIndex + cluster.Length);
        var sourceRunIndexes = clusters
            .SelectMany(cluster => Enumerable.Range(cluster.StartCodepointIndex, cluster.CodepointCount))
            .Select(index => codepoints[index].SourceRunIndex)
            .Distinct()
            .OrderBy(static index => index)
            .ToArray();

        return new SvgTextLayoutResolvedRun(
            runIndex,
            startClusterIndex,
            endClusterIndex - startClusterIndex + 1,
            startCharIndex,
            endCharIndex - startCharIndex,
            direction,
            bidiLevel,
            sourceRunIndexes,
            text.Substring(startCharIndex, endCharIndex - startCharIndex));
    }

    private static void ApplyClusterIndexes(
        IReadOnlyList<MutableCodepoint> codepoints,
        IReadOnlyList<SvgTextCluster> clusters)
    {
        for (var clusterIndex = 0; clusterIndex < clusters.Count; clusterIndex++)
        {
            var cluster = clusters[clusterIndex];
            for (var i = 0; i < cluster.CodepointCount; i++)
            {
                codepoints[cluster.StartCodepointIndex + i].ClusterIndex = clusterIndex;
            }
        }
    }

    private static SvgTextLayoutResolvedRun[] CreateResolvedRuns(
        string text,
        IReadOnlyList<MutableCodepoint> codepoints,
        IReadOnlyList<SvgTextCluster> clusters,
        SvgTextLayoutStyle paragraphStyle,
        bool visualOrder)
    {
        if (clusters.Count == 0)
        {
            return Array.Empty<SvgTextLayoutResolvedRun>();
        }

        var bidiSpans = CreateBidiSpans(codepoints, paragraphStyle);
        var bidiRuns = bidiSpans.Length == 0
            ? SvgTextBidiResolver.CreateVisualRuns(text, paragraphStyle.Direction, paragraphStyle.UnicodeBidi)
            : SvgTextBidiResolver.CreateVisualRuns(text, paragraphStyle.Direction, paragraphStyle.UnicodeBidi, bidiSpans);
        var orderedBidiRuns = visualOrder
            ? bidiRuns
            : bidiRuns.OrderBy(static run => run.StartCharIndex).ToList();
        var resolvedRuns = new List<SvgTextLayoutResolvedRun>(orderedBidiRuns.Count);
        var assignedVisualClusters = visualOrder ? new HashSet<int>() : null;

        for (var i = 0; i < orderedBidiRuns.Count; i++)
        {
            var bidiRun = orderedBidiRuns[i];
            var runClusters = GetRunClusters(bidiRun, clusters, assignedVisualClusters);
            if (runClusters.Count == 0)
            {
                continue;
            }

            resolvedRuns.Add(CreateResolvedRun(
                resolvedRuns.Count,
                text,
                codepoints,
                runClusters,
                bidiRun.Direction,
                bidiRun.Level));
        }

        return MergeAdjacentCompatibleRuns(resolvedRuns);
    }

    private static SvgTextBidiSpan[] CreateBidiSpans(
        IReadOnlyList<MutableCodepoint> codepoints,
        SvgTextLayoutStyle paragraphStyle)
    {
        if (codepoints.Count == 0)
        {
            return Array.Empty<SvgTextBidiSpan>();
        }

        var spans = new List<SvgTextBidiSpan>();
        var startCodepointIndex = 0;
        for (var i = 1; i <= codepoints.Count; i++)
        {
            if (i < codepoints.Count && codepoints[i].Style.Equals(codepoints[startCodepointIndex].Style))
            {
                continue;
            }

            var style = codepoints[startCodepointIndex].Style;
            if (style.UnicodeBidi != SvgUnicodeBidiMode.Normal &&
                (style.UnicodeBidi != paragraphStyle.UnicodeBidi || style.Direction != paragraphStyle.Direction))
            {
                var first = codepoints[startCodepointIndex];
                var last = codepoints[i - 1];
                spans.Add(new SvgTextBidiSpan(
                    first.StartCharIndex,
                    last.StartCharIndex + last.CharLength - first.StartCharIndex,
                    style.Direction,
                    style.UnicodeBidi));
            }

            startCodepointIndex = i;
        }

        return spans.ToArray();
    }

    private static List<SvgTextCluster> GetRunClusters(
        SvgTextBidiRun bidiRun,
        IReadOnlyList<SvgTextCluster> clusters,
        HashSet<int>? assignedVisualClusters)
    {
        var runClusters = new List<SvgTextCluster>();
        var runEnd = bidiRun.StartCharIndex + bidiRun.Length;
        for (var clusterIndex = 0; clusterIndex < clusters.Count; clusterIndex++)
        {
            var cluster = clusters[clusterIndex];
            var clusterEnd = cluster.StartCharIndex + cluster.Length;
            if (cluster.StartCharIndex >= runEnd || clusterEnd <= bidiRun.StartCharIndex)
            {
                continue;
            }

            if (assignedVisualClusters is not null && !assignedVisualClusters.Add(cluster.ClusterIndex))
            {
                continue;
            }

            runClusters.Add(cluster);
        }

        return runClusters;
    }

    private static SvgTextLayoutResolvedRun CreateResolvedRun(
        int runIndex,
        string text,
        IReadOnlyList<MutableCodepoint> codepoints,
        IReadOnlyList<SvgTextCluster> clusters,
        SvgTextDirection direction,
        int bidiLevel)
    {
        var startClusterIndex = clusters.Min(static cluster => cluster.ClusterIndex);
        var endClusterIndex = clusters.Max(static cluster => cluster.ClusterIndex);
        var startCharIndex = clusters.Min(static cluster => cluster.StartCharIndex);
        var endCharIndex = clusters.Max(static cluster => cluster.StartCharIndex + cluster.Length);
        var sourceRunIndexes = clusters
            .SelectMany(cluster => Enumerable.Range(cluster.StartCodepointIndex, cluster.CodepointCount))
            .Select(index => codepoints[index].SourceRunIndex)
            .Distinct()
            .OrderBy(static index => index)
            .ToArray();

        return new SvgTextLayoutResolvedRun(
            runIndex,
            startClusterIndex,
            endClusterIndex - startClusterIndex + 1,
            startCharIndex,
            endCharIndex - startCharIndex,
            direction,
            bidiLevel,
            sourceRunIndexes,
            text.Substring(startCharIndex, endCharIndex - startCharIndex));
    }
}

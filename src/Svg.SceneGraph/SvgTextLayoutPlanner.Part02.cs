using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using ShimSkiaSharp;
using Svg;

namespace Svg.Skia;

internal static partial class SvgTextLayoutPlanner
{

    private static SvgTextLayoutResolvedRun[] MergeAdjacentCompatibleRuns(IReadOnlyList<SvgTextLayoutResolvedRun> runs)
    {
        if (runs.Count <= 1)
        {
            return runs.ToArray();
        }

        var merged = new List<SvgTextLayoutResolvedRun>(runs.Count);
        for (var i = 0; i < runs.Count; i++)
        {
            var current = runs[i];
            if (merged.Count == 0)
            {
                merged.Add(current);
                continue;
            }

            var previous = merged[merged.Count - 1];
            if (previous.Direction == current.Direction &&
                previous.BidiLevel == current.BidiLevel &&
                previous.StartCharIndex + previous.Length == current.StartCharIndex)
            {
                var startCharIndex = previous.StartCharIndex;
                var length = current.StartCharIndex + current.Length - startCharIndex;
                merged[merged.Count - 1] = new SvgTextLayoutResolvedRun(
                    previous.RunIndex,
                    previous.StartClusterIndex,
                    current.StartClusterIndex + current.ClusterCount - previous.StartClusterIndex,
                    startCharIndex,
                    length,
                    previous.Direction,
                    previous.BidiLevel,
                    previous.SourceRunIndexes.Concat(current.SourceRunIndexes).Distinct().OrderBy(static index => index).ToArray(),
                    previous.Text + current.Text);
                continue;
            }

            merged.Add(current with { RunIndex = merged.Count });
        }

        for (var i = 0; i < merged.Count; i++)
        {
            if (merged[i].RunIndex != i)
            {
                merged[i] = merged[i] with { RunIndex = i };
            }
        }

        return merged.ToArray();
    }

    private static SvgTextBreakOpportunity[] CreateBreakOpportunities(IReadOnlyList<MutableCodepoint> codepoints)
    {
        var opportunities = new List<SvgTextBreakOpportunity>();
        var codepointTexts = codepoints.Select(static codepoint => codepoint.Text).ToArray();
        var bidiFormattingDepth = 0;
        string? previousCodepoint = null;

        for (var i = 0; i < codepoints.Count; i++)
        {
            var codepoint = codepoints[i];
            var nextCodepoint = i + 1 < codepoints.Count ? codepoints[i + 1].Text : null;
            var allowsSoftWrapping = codepoint.Style.AllowsSoftWrapping;
            var isClusterBoundaryAfter = i + 1 >= codepoints.Count ||
                                         codepoint.ClusterIndex != codepoints[i + 1].ClusterIndex;
            var opportunity = SvgTextLineBreakPlanner.GetBreakOpportunity(
                codepointTexts,
                i,
                codepoint.Style.LineBreakOptions,
                bidiFormattingDepth > 0,
                previousCodepoint,
                nextCodepoint,
                isClusterBoundaryAfter);

            if (opportunity.HasValue &&
                (opportunity.Value.Kind == SvgTextBreakOpportunityKind.ForcedLine || allowsSoftWrapping))
            {
                opportunities.Add(opportunity.Value);
            }

            bidiFormattingDepth = SvgTextLineBreakPlanner.UpdateBidiFormattingDepth(bidiFormattingDepth, codepoint.Text);
            previousCodepoint = codepoint.Text == "\n" ? null : codepoint.Text;
        }

        return opportunities.ToArray();
    }

    private static bool HasVisualReordering(
        IReadOnlyList<SvgTextLayoutResolvedRun> logicalRuns,
        IReadOnlyList<SvgTextLayoutResolvedRun> visualRuns)
    {
        if (logicalRuns.Count != visualRuns.Count)
        {
            return true;
        }

        for (var i = 0; i < logicalRuns.Count; i++)
        {
            if (logicalRuns[i].StartCharIndex != visualRuns[i].StartCharIndex ||
                logicalRuns[i].Length != visualRuns[i].Length)
            {
                return true;
            }
        }

        return false;
    }
}

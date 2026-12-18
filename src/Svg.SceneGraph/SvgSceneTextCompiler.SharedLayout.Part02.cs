using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal static partial class SvgSceneTextCompiler
{

    private static bool TryCreateSharedVisualLineOrder(
        SvgTextBase svgTextBase,
        IReadOnlyList<InlineSizeTextRun> logicalRuns,
        IReadOnlyList<int> logicalSourceIndexes,
        IReadOnlyList<float> logicalStepAdvances,
        IReadOnlyList<float> logicalGlyphScales,
        IReadOnlyList<bool> logicalScaleRunFromStart,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters,
        SKRect geometryBounds,
        out int[] visualSourceIndexes,
        out float[] visualStepAdvances,
        out float[] visualGlyphScales,
        out bool[] visualScaleRunFromStart)
    {
        visualSourceIndexes = Array.Empty<int>();
        visualStepAdvances = Array.Empty<float>();
        visualGlyphScales = Array.Empty<float>();
        visualScaleRunFromStart = Array.Empty<bool>();

        if (logicalRuns.Count <= 1 || logicalSourceIndexes.Count != logicalRuns.Count)
        {
            return false;
        }

        var sharedRuns = new SvgSharedTextLayoutRun[logicalRuns.Count];
        for (var i = 0; i < logicalRuns.Count; i++)
        {
            sharedRuns[i] = new SvgSharedTextLayoutRun(
                logicalRuns[i].StyleSource,
                logicalRuns[i].Text,
                logicalRuns[i].Advance,
                logicalRuns[i].SourceCodepointIndex);
        }

        var visualRuns = SvgSharedTextLayoutEngine.CreateLineScopedVisualRuns(svgTextBase, sharedRuns);
        if (visualRuns.Length != logicalRuns.Count)
        {
            return false;
        }

        visualSourceIndexes = GetSharedLineSourceIndexes(Array.ConvertAll(
            visualRuns,
            static run => new InlineSizeTextRun(run.StyleSource, run.Text, run.Advance, run.SourceCodepointIndex)));
        if (visualSourceIndexes.Length != logicalSourceIndexes.Count ||
            HasSameSourceOrder(logicalSourceIndexes, visualSourceIndexes))
        {
            return false;
        }

        var logicalPositionBySourceIndex = new Dictionary<int, int>(logicalSourceIndexes.Count);
        for (var i = 0; i < logicalSourceIndexes.Count; i++)
        {
            if (logicalPositionBySourceIndex.ContainsKey(logicalSourceIndexes[i]))
            {
                return false;
            }

            logicalPositionBySourceIndex.Add(logicalSourceIndexes[i], i);
        }

        visualStepAdvances = new float[visualSourceIndexes.Length];
        visualGlyphScales = new float[visualSourceIndexes.Length];
        visualScaleRunFromStart = new bool[visualSourceIndexes.Length];
        for (var i = 0; i < visualSourceIndexes.Length; i++)
        {
            var sourceIndex = visualSourceIndexes[i];
            if (!logicalPositionBySourceIndex.TryGetValue(sourceIndex, out var logicalPosition))
            {
                return false;
            }

            var glyphScale = logicalGlyphScales[logicalPosition];
            var unitAdvance = GetSharedSourceNaturalAdvance(sourceIndex, naturalAdvances, shapedClusters);
            var adjustedAdvance = unitAdvance * glyphScale;
            var logicalStepAdvance = logicalStepAdvances[logicalPosition];
            var extraSpacing = logicalStepAdvance > 0f
                ? Math.Max(0f, logicalStepAdvance - unitAdvance)
                : GetInterCodepointSpacingAdvance(codepoints[sourceIndex], unitAdvance, geometryBounds);
            visualStepAdvances[i] = Math.Max(0f, adjustedAdvance + extraSpacing);
            visualGlyphScales[i] = glyphScale;
            visualScaleRunFromStart[i] = logicalScaleRunFromStart[logicalPosition];
        }

        return true;
    }

    private static bool HasSameSourceOrder(IReadOnlyList<int> left, IReadOnlyList<int> right)
    {
        if (left.Count != right.Count)
        {
            return false;
        }

        for (var i = 0; i < left.Count; i++)
        {
            if (left[i] != right[i])
            {
                return false;
            }
        }

        return true;
    }

    private static float[] CreateSharedStepAdvances(
        IReadOnlyList<int> sourceIndexes,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters,
        SKRect geometryBounds)
    {
        var stepAdvances = new float[sourceIndexes.Count];
        for (var i = 0; i + 1 < sourceIndexes.Count; i++)
        {
            var sourceIndex = sourceIndexes[i];
            if (TryGetSharedShapedCluster(shapedClusters, sourceIndex, out var cluster) &&
                sourceIndexes[i + 1] < cluster.EndSourceIndex)
            {
                stepAdvances[i] = 0f;
                continue;
            }

            var sourceAdvance = TryGetSharedShapedCluster(shapedClusters, sourceIndex, out cluster)
                ? cluster.Advance
                : GetSharedSourceNaturalAdvance(sourceIndex, naturalAdvances, shapedClusters);
            stepAdvances[i] = sourceAdvance +
                              GetInterCodepointSpacingAdvance(codepoints[sourceIndex], sourceAdvance, geometryBounds);
        }

        return stepAdvances;
    }

    private static void ApplySharedDescendantTextLengthAdjustments(
        IReadOnlyList<int> sourceIndexes,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters,
        SKRect geometryBounds,
        SKRect viewport,
        float[] stepAdvances,
        float[] glyphScales,
        bool[] scaleRunFromStart)
    {
        var start = 0;
        while (start < sourceIndexes.Count)
        {
            var styleSource = codepoints[sourceIndexes[start]].StyleSource;
            var end = start + 1;
            while (end < sourceIndexes.Count && ReferenceEquals(codepoints[sourceIndexes[end]].StyleSource, styleSource))
            {
                end++;
            }

            if (HasOwnTextLengthAdjustment(styleSource) &&
                TryGetOwnTextLength(styleSource, viewport, IsVerticalWritingMode(styleSource), out var textLength) &&
                textLength > 0f)
            {
                ApplySharedTextLengthAdjustment(
                    styleSource,
                    textLength,
                    sourceIndexes,
                    start,
                    end - start,
                    codepoints,
                    naturalAdvances,
                    shapedClusters,
                    geometryBounds,
                    stepAdvances,
                    glyphScales,
                    scaleRunFromStart);
            }

            start = end;
        }
    }

    private static void ApplySharedTextLengthAdjustment(
        SvgTextBase lengthSource,
        float targetAdvance,
        IReadOnlyList<int> sourceIndexes,
        int start,
        int count,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters,
        SKRect geometryBounds,
        float[] stepAdvances,
        float[] glyphScales,
        bool[] scaleRunFromStart)
    {
        if (count <= 0 || targetAdvance <= 0f)
        {
            return;
        }

        var naturalAdvance = GetSharedSourceRangeNaturalAdvance(sourceIndexes, start, count, codepoints, naturalAdvances, shapedClusters, geometryBounds);
        if (naturalAdvance <= 0f || Math.Abs(naturalAdvance - targetAdvance) <= TextLengthTolerance)
        {
            return;
        }

        if (GetOwnLengthAdjust(lengthSource) == SvgTextLengthAdjust.Spacing)
        {
            var gapStepIndexes = GetSharedTextLengthGapStepIndexes(sourceIndexes, start, count, shapedClusters);
            if (gapStepIndexes.Count == 0)
            {
                return;
            }

            var extraGap = (targetAdvance - naturalAdvance) / gapStepIndexes.Count;
            for (var i = 0; i < gapStepIndexes.Count; i++)
            {
                var stepIndex = gapStepIndexes[i];
                stepAdvances[stepIndex] = Math.Max(0f, stepAdvances[stepIndex] + extraGap);
            }

            return;
        }

        var glyphScale = targetAdvance / naturalAdvance;
        if (glyphScale <= 0f)
        {
            return;
        }

        for (var i = start; i < start + count; i++)
        {
            glyphScales[i] = glyphScale;
            scaleRunFromStart[i] = true;
            if (i < start + count - 1)
            {
                stepAdvances[i] = Math.Max(0f, stepAdvances[i] * glyphScale);
            }
        }
    }

    private static float GetSharedSourceRangeNaturalAdvance(
        IReadOnlyList<int> sourceIndexes,
        int start,
        int count,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters,
        SKRect geometryBounds)
    {
        var advance = 0f;
        var end = Math.Min(sourceIndexes.Count, start + count);
        for (var i = start; i < end; i++)
        {
            var sourceIndex = sourceIndexes[i];
            advance += GetSharedSourceNaturalAdvance(sourceIndex, naturalAdvances, shapedClusters);
            if (i < end - 1 && ShouldAddSharedInterUnitSpacing(sourceIndex, sourceIndexes[i + 1], shapedClusters))
            {
                advance += GetInterCodepointSpacingAdvance(
                    codepoints[sourceIndex],
                    GetSharedSourceNaturalAdvance(sourceIndex, naturalAdvances, shapedClusters),
                    geometryBounds);
            }
        }

        return advance;
    }

    private static float GetSharedAdjustedLineAdvance(
        IReadOnlyList<int> sourceIndexes,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters,
        IReadOnlyList<float> stepAdvances,
        IReadOnlyList<float> glyphScales)
    {
        var advance = 0f;
        for (var i = 0; i < sourceIndexes.Count; i++)
        {
            var sourceIndex = sourceIndexes[i];
            if (TryGetSharedShapedCluster(shapedClusters, sourceIndex, out var cluster) &&
                cluster.StartSourceIndex != sourceIndex)
            {
                if (i < sourceIndexes.Count - 1 && sourceIndexes[i + 1] >= cluster.EndSourceIndex)
                {
                    advance += Math.Max(0f, stepAdvances[i] - cluster.Advance);
                }

                continue;
            }

            var unitAdvance = GetSharedSourceNaturalAdvance(sourceIndex, naturalAdvances, shapedClusters);
            advance += unitAdvance * glyphScales[i];
            if (i < sourceIndexes.Count - 1 && ShouldAddSharedInterUnitSpacing(sourceIndex, sourceIndexes[i + 1], shapedClusters))
            {
                advance += Math.Max(0f, stepAdvances[i] - unitAdvance);
            }
        }

        return advance;
    }

    private static float GetSharedSourceNaturalAdvance(
        int sourceIndex,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters)
    {
        if (TryGetSharedShapedCluster(shapedClusters, sourceIndex, out var cluster))
        {
            return cluster.StartSourceIndex == sourceIndex ? cluster.Advance : 0f;
        }

        return sourceIndex >= 0 && sourceIndex < naturalAdvances.Count ? naturalAdvances[sourceIndex] : 0f;
    }

    private static bool ShouldAddSharedInterUnitSpacing(
        int sourceIndex,
        int nextSourceIndex,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters)
    {
        if (!TryGetSharedShapedCluster(shapedClusters, sourceIndex, out var cluster))
        {
            return true;
        }

        return nextSourceIndex >= cluster.EndSourceIndex;
    }

    private static List<int> GetSharedTextLengthGapStepIndexes(
        IReadOnlyList<int> sourceIndexes,
        int start,
        int count,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters)
    {
        var gapIndexes = new List<int>();
        var end = start + count;
        for (var i = start; i < end - 1; i++)
        {
            if (ShouldAddSharedInterUnitSpacing(sourceIndexes[i], sourceIndexes[i + 1], shapedClusters))
            {
                gapIndexes.Add(i);
            }
        }

        return gapIndexes;
    }

    private static SharedInlineSizeRunPlacement[] CreateSharedLinePlacements(
        IReadOnlyList<int> sourceIndexes,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<float> stepAdvances,
        IReadOnlyList<float> glyphScales,
        IReadOnlyList<bool> scaleRunFromStart,
        float drawX,
        float drawY)
    {
        var placements = new SharedInlineSizeRunPlacement[sourceIndexes.Count];
        var currentX = drawX;
        var currentY = drawY;
        var inlineOffset = 0f;
        var scaleOriginX = drawX;

        for (var i = 0; i < sourceIndexes.Count; i++)
        {
            var sourceIndex = sourceIndexes[i];
            var codepoint = codepoints[sourceIndex];
            if (codepoint.X.HasValue)
            {
                currentX = codepoint.X.Value;
                scaleOriginX = currentX;
                inlineOffset = 0f;
            }

            if (codepoint.Y.HasValue)
            {
                currentY = codepoint.Y.Value;
                inlineOffset = 0f;
            }

            currentX += codepoint.Dx;
            currentY += codepoint.Dy;

            var glyphScale = glyphScales[i];
            var appliedAdvance = naturalAdvances[sourceIndex] * glyphScale;
            var compilerPlacement = new PositionedCodepointPlacement(
                new SKPoint(currentX, currentY),
                0f,
                glyphScale,
                scaleRunFromStart[i] ? scaleOriginX : currentX,
                inlineOffset);
            var layoutPlacement = new SvgTextCodepointPlacement(
                compilerPlacement.Point,
                compilerPlacement.RotationDegrees,
                compilerPlacement.ScaleX,
                compilerPlacement.ScaleOriginX,
                compilerPlacement.InlineOffset,
                appliedAdvance,
                sourceIndex,
                codepoint.X.HasValue || codepoint.Y.HasValue || codepoint.Dx != 0f || codepoint.Dy != 0f
                    ? SvgTextPlacementKind.Positioned
                    : SvgTextPlacementKind.Wrapped);

            placements[i] = new SharedInlineSizeRunPlacement(
                sourceIndex,
                compilerPlacement,
                layoutPlacement,
                naturalAdvances[sourceIndex],
                appliedAdvance);

            if (i < sourceIndexes.Count - 1)
            {
                var stepAdvance = stepAdvances[i];
                ApplyInlineAdvance(codepoint.StyleSource, ref currentX, ref currentY, stepAdvance);
                inlineOffset += stepAdvance;
            }
        }

        return placements;
    }

    private static List<SvgTextPositionedSpan> CreateSharedPositionedSpans(
        IReadOnlyList<SharedInlineSizeRunPlacement> placements,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<int> charStarts,
        SKRect geometryBounds,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        SKPoint baselineOrigin)
    {
        var spans = new List<SvgTextPositionedSpan>();
        var start = 0;
        while (TryGetNextSharedRenderedPlacementGroup(placements, codepoints, ref start, out var groupStart, out var groupEnd, out var styleSource))
        {
            var text = CreateSharedPlacementText(placements, codepoints, groupStart, groupEnd);
            var compilerPlacements = CreateSharedCompilerPlacements(placements, groupStart, groupEnd);
            var layoutPlacements = CreateSharedLayoutPlacements(placements, groupStart, groupEnd);
            var bounds = MeasureCodepointPlacementBounds(styleSource, text, compilerPlacements, viewport, assetLoader, out var advance);
            var firstSourceIndex = placements[groupStart].SourceCodepointIndex;
            var lastSourceIndex = placements[groupEnd - 1].SourceCodepointIndex;
            var utf16Start = charStarts[firstSourceIndex];
            var utf16End = charStarts[lastSourceIndex] + codepoints[lastSourceIndex].Codepoint.Length;
            var naturalAdvance = SumSharedNaturalAdvances(placements, naturalAdvances, groupStart, groupEnd);

            var textLengthSource = HasOwnTextLengthAdjustment(styleSource) ? styleSource : null;
            var appliedTextLength = textLengthSource is not null &&
                                    TryGetOwnTextLength(styleSource, viewport, IsVerticalWritingMode(styleSource), out var ownTextLength)
                ? ownTextLength
                : 0f;
            spans.Add(new SvgTextPositionedSpan(
                CreateSharedResolvedStyle(styleSource, geometryBounds, assetLoader),
                text,
                new SvgTextSourceRange(
                    styleSource,
                    new SvgTextIndexRange(utf16Start, utf16End - utf16Start),
                    new SvgTextIndexRange(firstSourceIndex, lastSourceIndex - firstSourceIndex + 1)),
                layoutPlacements,
                advance,
                bounds,
                textLengthSource,
                naturalAdvance,
                appliedTextLength,
                baselineOrigin));
        }

        return spans;
    }

    private static PositionedCodepointRun[] CreateSharedCompilerRuns(
        IReadOnlyList<SharedInlineSizeRunPlacement> placements,
        IReadOnlyList<FlattenedTextCodepoint> codepoints)
    {
        var groupCount = CountSharedRenderedPlacementGroups(placements, codepoints);
        if (groupCount == 0)
        {
            return Array.Empty<PositionedCodepointRun>();
        }

        var runs = new PositionedCodepointRun[groupCount];
        var runIndex = 0;
        var start = 0;
        while (TryGetNextSharedRenderedPlacementGroup(placements, codepoints, ref start, out var groupStart, out var groupEnd, out var styleSource))
        {
            var text = CreateSharedPlacementText(placements, codepoints, groupStart, groupEnd);
            var compilerPlacements = CreateSharedCompilerPlacements(placements, groupStart, groupEnd);
            runs[runIndex] = new PositionedCodepointRun(styleSource, text, compilerPlacements);
            runIndex++;
        }

        return runs;
    }

    private static int CountSharedRenderedPlacementGroups(
        IReadOnlyList<SharedInlineSizeRunPlacement> placements,
        IReadOnlyList<FlattenedTextCodepoint> codepoints)
    {
        var groupCount = 0;
        var start = 0;
        while (TryGetNextSharedRenderedPlacementGroup(placements, codepoints, ref start, out _, out _, out _))
        {
            groupCount++;
        }

        return groupCount;
    }

    private static bool TryGetNextSharedRenderedPlacementGroup(
        IReadOnlyList<SharedInlineSizeRunPlacement> placements,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        ref int start,
        out int groupStart,
        out int groupEnd,
        out SvgTextBase styleSource)
    {
        while (start < placements.Count &&
               !IsSharedRenderedCodepoint(codepoints[placements[start].SourceCodepointIndex]))
        {
            start++;
        }

        if (start >= placements.Count)
        {
            groupStart = 0;
            groupEnd = 0;
            styleSource = null!;
            return false;
        }

        groupStart = start;
        var previousSourceIndex = placements[start].SourceCodepointIndex;
        styleSource = codepoints[previousSourceIndex].StyleSource;
        start++;

        while (start < placements.Count)
        {
            var sourceIndex = placements[start].SourceCodepointIndex;
            if (!IsSharedRenderedCodepoint(codepoints[sourceIndex]) ||
                !ReferenceEquals(codepoints[sourceIndex].StyleSource, styleSource) ||
                sourceIndex != previousSourceIndex + 1)
            {
                break;
            }

            previousSourceIndex = sourceIndex;
            start++;
        }

        groupEnd = start;
        return groupEnd > groupStart;
    }

    private static string CreateSharedPlacementText(
        IReadOnlyList<SharedInlineSizeRunPlacement> placements,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        int start,
        int end)
    {
        var builder = new StringBuilder(end - start);
        for (var i = start; i < end; i++)
        {
            builder.Append(codepoints[placements[i].SourceCodepointIndex].Codepoint);
        }

        return builder.ToString();
    }

    private static PositionedCodepointPlacement[] CreateSharedCompilerPlacements(
        IReadOnlyList<SharedInlineSizeRunPlacement> placements,
        int start,
        int end)
    {
        var result = new PositionedCodepointPlacement[end - start];
        for (var i = start; i < end; i++)
        {
            result[i - start] = placements[i].CompilerPlacement;
        }

        return result;
    }
}

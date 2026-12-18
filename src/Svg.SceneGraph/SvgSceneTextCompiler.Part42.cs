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

    private static bool TryCreateFlattenedTextLengthRuns(
        SvgTextBase svgTextBase,
        float currentX,
        float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool trimLeadingWhitespaceAtStart,
        out PositionedCodepointRun[] runs,
        out float totalAdvance,
        out float finalY)
    {
        runs = Array.Empty<PositionedCodepointRun>();
        totalAdvance = 0f;
        finalY = currentY;

        if (!CanUseFlattenedTextLengthLayout(svgTextBase) ||
            !TryGetOwnTextLength(svgTextBase, viewport, isVertical: false, out var specifiedLength) ||
            specifiedLength <= 0f ||
            !TryCollectFlattenedTextCodepoints(svgTextBase, trimLeadingWhitespaceAtStart, viewport, assetLoader, out var flattenedCodepoints) ||
            flattenedCodepoints.Count == 0)
        {
            return false;
        }

        var naturalAdvances = MeasureFlattenedNaturalAdvances(flattenedCodepoints, geometryBounds, assetLoader);
        var stepAdvances = CreateFlattenedBaseStepAdvances(flattenedCodepoints, naturalAdvances, geometryBounds);
        var glyphScales = CreateUnitGlyphScales(flattenedCodepoints.Count);
        ApplyDescendantFlattenedTextLengthAdjustments(
            flattenedCodepoints,
            naturalAdvances,
            stepAdvances,
            glyphScales,
            svgTextBase,
            viewport,
            geometryBounds);
        var adjustedRootLength = false;
        if (!HasFlattenedTextLengthChunkBreaks(flattenedCodepoints))
        {
            adjustedRootLength = ApplyFlattenedTextLengthAdjustment(
                svgTextBase,
                specifiedLength,
                flattenedCodepoints,
                naturalAdvances,
                stepAdvances,
                glyphScales,
                0,
                flattenedCodepoints.Count);
        }
        else
        {
            var chunks = GetFlattenedTextLengthChunkRanges(flattenedCodepoints).ToArray();
            adjustedRootLength = TryApplyAncestorTextLengthToNestedChunks(
                svgTextBase,
                specifiedLength,
                flattenedCodepoints,
                naturalAdvances,
                stepAdvances,
                glyphScales,
                chunks);
            if (!adjustedRootLength)
            {
                foreach (var chunk in chunks)
                {
                    adjustedRootLength |= ApplyFlattenedTextLengthAdjustment(
                        svgTextBase,
                        specifiedLength,
                        flattenedCodepoints,
                        naturalAdvances,
                        stepAdvances,
                        glyphScales,
                        chunk.Start,
                        chunk.Count);
                }
            }
        }

        if (!adjustedRootLength)
        {
            return false;
        }

        totalAdvance = specifiedLength;

        var defaultX = ApplyTextAnchor(svgTextBase, currentX, geometryBounds, totalAdvance);
        var activeY = currentY;
        var placements = new PositionedCodepointPlacement[flattenedCodepoints.Count];
        for (var i = 0; i < flattenedCodepoints.Count; i++)
        {
            var explicitX = flattenedCodepoints[i].X;
            var explicitY = flattenedCodepoints[i].Y;
            if (explicitY.HasValue)
            {
                activeY = explicitY.Value;
            }

            if (explicitX.HasValue)
            {
                defaultX = explicitX.Value;
            }

            defaultX += flattenedCodepoints[i].Dx;
            activeY += flattenedCodepoints[i].Dy;

            var placementX = defaultX;
            var placementY = activeY;
            placements[i] = new PositionedCodepointPlacement(
                new SKPoint(placementX, placementY),
                0f,
                glyphScales[i],
                glyphScales[i] != 1f ? currentX : placementX);

            if (i >= flattenedCodepoints.Count - 1)
            {
                continue;
            }

            defaultX += stepAdvances[i];
        }

        finalY = activeY;
        if (TryCreateSingleStyleFlattenedTextLengthRun(flattenedCodepoints, placements, out var singleRun))
        {
            runs = [singleRun];
            return true;
        }

        var groupCount = CountFlattenedStyleGroups(flattenedCodepoints);
        if (groupCount <= 0)
        {
            return false;
        }

        runs = new PositionedCodepointRun[groupCount];
        var runIndex = 0;
        var groupStart = 0;
        while (groupStart < flattenedCodepoints.Count)
        {
            var groupStyle = flattenedCodepoints[groupStart].StyleSource;
            var groupIndex = groupStart;
            while (groupIndex < flattenedCodepoints.Count && ReferenceEquals(flattenedCodepoints[groupIndex].StyleSource, groupStyle))
            {
                groupIndex++;
            }

            runs[runIndex] = CreateFlattenedPositionedRun(groupStyle, flattenedCodepoints, placements, groupStart, groupIndex - groupStart);
            runIndex++;
            groupStart = groupIndex;
        }

        return runIndex > 0;
    }

    private static float[] CreateUnitGlyphScales(int count)
    {
        var glyphScales = new float[count];
        for (var i = 0; i < glyphScales.Length; i++)
        {
            glyphScales[i] = 1f;
        }

        return glyphScales;
    }

    private static bool TryCreateSingleStyleFlattenedTextLengthRun(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        PositionedCodepointPlacement[] placements,
        out PositionedCodepointRun run)
    {
        run = default;
        if (codepoints.Count == 0 || placements.Length != codepoints.Count)
        {
            return false;
        }

        var styleSource = codepoints[0].StyleSource;
        for (var i = 1; i < codepoints.Count; i++)
        {
            if (!ReferenceEquals(codepoints[i].StyleSource, styleSource))
            {
                return false;
            }
        }

        run = new PositionedCodepointRun(styleSource, CreateFlattenedText(codepoints, 0, codepoints.Count), placements);
        return true;
    }

    private static int CountFlattenedStyleGroups(IReadOnlyList<FlattenedTextCodepoint> codepoints)
    {
        var groupCount = 0;
        var groupStart = 0;
        while (groupStart < codepoints.Count)
        {
            var groupStyle = codepoints[groupStart].StyleSource;
            var groupIndex = groupStart + 1;
            while (groupIndex < codepoints.Count && ReferenceEquals(codepoints[groupIndex].StyleSource, groupStyle))
            {
                groupIndex++;
            }

            groupCount++;
            groupStart = groupIndex;
        }

        return groupCount;
    }

    private static PositionedCodepointRun CreateFlattenedPositionedRun(
        SvgTextBase styleSource,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        PositionedCodepointPlacement[] placements,
        int start,
        int count)
    {
        var runPlacements = new PositionedCodepointPlacement[count];
        Array.Copy(placements, start, runPlacements, 0, count);
        return new PositionedCodepointRun(styleSource, CreateFlattenedText(codepoints, start, count), runPlacements);
    }

    private static string CreateFlattenedText(IReadOnlyList<FlattenedTextCodepoint> codepoints, int start, int count)
    {
        var end = Math.Min(codepoints.Count, start + count);
        if (start >= end)
        {
            return string.Empty;
        }

        var charCount = 0;
        for (var i = start; i < end; i++)
        {
            charCount += codepoints[i].Codepoint.Length;
        }

        if (charCount == 0)
        {
            return string.Empty;
        }

#if NET6_0_OR_GREATER
        return string.Create(
            charCount,
            (Codepoints: codepoints, Start: start, End: end),
            static (destination, state) =>
            {
                var offset = 0;
                for (var i = state.Start; i < state.End; i++)
                {
                    var codepoint = state.Codepoints[i].Codepoint.AsSpan();
                    codepoint.CopyTo(destination.Slice(offset));
                    offset += codepoint.Length;
                }
            });
#else
        var chars = new char[charCount];
        var offset = 0;
        for (var i = start; i < end; i++)
        {
            var codepoint = codepoints[i].Codepoint;
            codepoint.CopyTo(0, chars, offset, codepoint.Length);
            offset += codepoint.Length;
        }

        return new string(chars);
#endif
    }

    private static float[] MeasureFlattenedNaturalAdvances(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var advances = new float[codepoints.Count];
        var start = 0;
        while (start < codepoints.Count)
        {
            var styleSource = codepoints[start].StyleSource;
            var end = start + 1;
            while (end < codepoints.Count && ReferenceEquals(codepoints[end].StyleSource, styleSource))
            {
                end++;
            }

            MeasureFlattenedNaturalAdvancesRange(
                codepoints,
                start,
                end - start,
                styleSource,
                geometryBounds,
                assetLoader,
                advances);
            start = end;
        }

        return advances;
    }

    private static void MeasureFlattenedNaturalAdvancesRange(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        int start,
        int count,
        SvgTextBase styleSource,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        float[] advances)
    {
        if (count <= 0)
        {
            return;
        }

        if (count == 1)
        {
            advances[start] = MeasureNaturalTextAdvance(styleSource, codepoints[start].Codepoint, geometryBounds, assetLoader);
            return;
        }

        var runCodepoints = new FlattenedCodepointTextList(codepoints, start, count);
        var runText = CreateFlattenedText(codepoints, start, count);
        var runAdvances = MeasureNaturalCodepointAdvances(styleSource, runText, runCodepoints, geometryBounds, assetLoader);
        if (runAdvances.Length == count)
        {
            Array.Copy(runAdvances, 0, advances, start, count);
            return;
        }

        for (var i = 0; i < count; i++)
        {
            advances[start + i] = MeasureNaturalTextAdvance(styleSource, codepoints[start + i].Codepoint, geometryBounds, assetLoader);
        }
    }

    private static float[] CreateFlattenedBaseStepAdvances(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        SKRect geometryBounds)
    {
        var stepAdvances = new float[Math.Max(0, codepoints.Count - 1)];
        for (var i = 0; i < stepAdvances.Length; i++)
        {
            if (!IsEffectiveFlattenedTextLengthGap(codepoints, i))
            {
                stepAdvances[i] = 0f;
                continue;
            }

            var styleSource = codepoints[i].StyleSource;
            var stepAdvance = naturalAdvances[i];
            var letterSpacing = ResolveSpacingValue(styleSource, styleSource.LetterSpacing, geometryBounds, naturalAdvances[i]);
            if (SupportsLetterSpacing(codepoints[i].Codepoint))
            {
                stepAdvance += letterSpacing;
            }

            var wordSpacing = ResolveSpacingValue(styleSource, styleSource.WordSpacing, geometryBounds, naturalAdvances[i]);
            if (IsWhitespaceCodepoint(codepoints[i].Codepoint))
            {
                stepAdvance += wordSpacing;
            }

            stepAdvances[i] = Math.Max(0f, stepAdvance);
        }

        return stepAdvances;
    }

    private static void ApplyDescendantFlattenedTextLengthAdjustments(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        float[] stepAdvances,
        float[] glyphScales,
        SvgTextBase rootText,
        SKRect viewport,
        SKRect geometryBounds)
    {
        var start = 0;
        while (start < codepoints.Count)
        {
            var styleSource = codepoints[start].StyleSource;
            var end = start + 1;
            while (end < codepoints.Count && ReferenceEquals(codepoints[end].StyleSource, styleSource))
            {
                end++;
            }

            if (!ReferenceEquals(styleSource, rootText) &&
                HasOwnTextLengthAdjustment(styleSource) &&
                TryGetOwnTextLength(styleSource, viewport, IsVerticalWritingMode(styleSource), out var specifiedLength) &&
                specifiedLength > 0f)
            {
                _ = ApplyFlattenedTextLengthAdjustment(
                    styleSource,
                    specifiedLength,
                    codepoints,
                    naturalAdvances,
                    stepAdvances,
                    glyphScales,
                    start,
                    end - start);
            }

            start = end;
        }
    }

    private static bool ApplyFlattenedTextLengthAdjustment(
        SvgTextBase lengthSource,
        float specifiedLength,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        float[] stepAdvances,
        float[] glyphScales,
        int start,
        int count)
    {
        if (count <= 0 || specifiedLength <= 0f)
        {
            return false;
        }

        var naturalLength = GetFlattenedTextLengthRangeAdvance(codepoints, naturalAdvances, stepAdvances, glyphScales, start, count);
        if (naturalLength <= TextLengthTolerance || Math.Abs(naturalLength - specifiedLength) <= TextLengthTolerance)
        {
            return false;
        }

        if (GetOwnLengthAdjust(lengthSource) == SvgTextLengthAdjust.Spacing)
        {
            var gapCount = CountFlattenedTextLengthGaps(codepoints, start, count);
            if (gapCount == 0)
            {
                return false;
            }

            AddFlattenedTextLengthGapAdvance(codepoints, stepAdvances, start, count, (specifiedLength - naturalLength) / gapCount);
            return true;
        }

        var glyphScale = specifiedLength / naturalLength;
        if (glyphScale <= 0f)
        {
            return false;
        }

        for (var i = start; i < start + count; i++)
        {
            glyphScales[i] *= glyphScale;
            if (i < start + count - 1 && i < stepAdvances.Length)
            {
                stepAdvances[i] = Math.Max(0f, stepAdvances[i] * glyphScale);
            }
        }
        return true;
    }

    private static bool TryApplyAncestorTextLengthToNestedChunks(
        SvgTextBase rootText,
        float specifiedLength,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        float[] stepAdvances,
        IReadOnlyList<float> glyphScales,
        IReadOnlyList<(int Start, int Count)> chunks)
    {
        var firstEligibleChunkStart = -1;
        List<int>? extraEligibleChunkStarts = null;
        for (var i = 0; i < chunks.Count; i++)
        {
            var chunk = chunks[i];
            if (chunk.Count <= 1 ||
                chunk.Start < 0 ||
                chunk.Start >= codepoints.Count ||
                ReferenceEquals(codepoints[chunk.Start].StyleSource, rootText) ||
                !HasOwnTextLengthAdjustment(codepoints[chunk.Start].StyleSource))
            {
                continue;
            }

            if (firstEligibleChunkStart < 0)
            {
                firstEligibleChunkStart = chunk.Start;
            }
            else
            {
                extraEligibleChunkStarts ??= new List<int>();
                extraEligibleChunkStarts.Add(chunk.Start);
            }
        }

        if (firstEligibleChunkStart < 0)
        {
            return false;
        }

        var naturalLength = GetFlattenedTextLengthRangeAdvance(
            codepoints,
            naturalAdvances,
            stepAdvances,
            glyphScales,
            0,
            codepoints.Count);
        naturalLength += naturalAdvances[firstEligibleChunkStart] * glyphScales[firstEligibleChunkStart];
        if (extraEligibleChunkStarts is { })
        {
            for (var i = 0; i < extraEligibleChunkStarts.Count; i++)
            {
                var chunkStart = extraEligibleChunkStarts[i];
                naturalLength += naturalAdvances[chunkStart] * glyphScales[chunkStart];
            }
        }

        if (naturalLength <= TextLengthTolerance || Math.Abs(naturalLength - specifiedLength) <= TextLengthTolerance)
        {
            return false;
        }

        var eligibleChunkCount = 1 + (extraEligibleChunkStarts?.Count ?? 0);
        var extraChunkAdvance = (specifiedLength - naturalLength) / eligibleChunkCount;
        if (firstEligibleChunkStart >= 0 && firstEligibleChunkStart < stepAdvances.Length)
        {
            stepAdvances[firstEligibleChunkStart] += extraChunkAdvance;
        }

        if (extraEligibleChunkStarts is { })
        {
            for (var i = 0; i < extraEligibleChunkStarts.Count; i++)
            {
                var stepIndex = extraEligibleChunkStarts[i];
                if (stepIndex >= 0 && stepIndex < stepAdvances.Length)
                {
                    stepAdvances[stepIndex] += extraChunkAdvance;
                }
            }
        }

        return true;
    }

    private static bool HasFlattenedTextLengthChunkBreaks(IReadOnlyList<FlattenedTextCodepoint> codepoints)
    {
        for (var i = 1; i < codepoints.Count; i++)
        {
            if (codepoints[i].X.HasValue || codepoints[i].Y.HasValue)
            {
                return true;
            }
        }

        return false;
    }

    private static IEnumerable<(int Start, int Count)> GetFlattenedTextLengthChunkRanges(
        IReadOnlyList<FlattenedTextCodepoint> codepoints)
    {
        var start = 0;
        for (var i = 1; i < codepoints.Count; i++)
        {
            if (!codepoints[i].X.HasValue && !codepoints[i].Y.HasValue)
            {
                continue;
            }

            yield return (start, i - start);
            start = i;
        }

        if (start < codepoints.Count)
        {
            yield return (start, codepoints.Count - start);
        }
    }
}

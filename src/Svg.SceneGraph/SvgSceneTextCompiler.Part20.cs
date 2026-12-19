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

    private static bool TryCreateWrappedInlineSizeTextLayout(
        SvgTextBase svgTextBase,
        IReadOnlyList<PreparedSequentialRun> preparedRuns,
        InlineSizeTextArea textArea,
        float firstLineBlockCoordinate,
        SKTextAlign textAlign,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out InlineSizeTextOverflowLayout? layout)
    {
        layout = null;
        var segments = CreateInlineSizeWrapSegments(preparedRuns, geometryBounds, assetLoader);
        if (segments.Count == 0)
        {
            return false;
        }

        var flow = GetInlineSizeFlow(svgTextBase);
        var isVertical = IsVerticalInlineSizeFlow(flow);
        var blockProgression = GetInlineSizeBlockProgression(flow);
        var lineAdvance = GetInlineSizeLineAdvance(preparedRuns, geometryBounds, assetLoader);
        var maxLineSearchCount = textArea.GetMaxWrappedLineSearchCount(firstLineBlockCoordinate, lineAdvance, segments.Count, blockProgression);
        if (maxLineSearchCount <= 0)
        {
            return false;
        }

        var logicalLines = CreateWrappedInlineSizeLogicalLines(
            segments,
            lineIndex => textArea.ResolveWrappedLineArea(lineIndex, firstLineBlockCoordinate, lineAdvance, blockProgression),
            maxLineSearchCount,
            PreservesLineEdgeWhitespace(preparedRuns));
        if (logicalLines.Count == 0)
        {
            return false;
        }

        var lines = new List<InlineSizeTextLine>(logicalLines.Count);
        var marker = ResolveTextOverflowMarker(svgTextBase);
        var finalX = textArea.Bounds.Left;
        var finalY = firstLineBlockCoordinate;
        var hasClippedLine = false;
        for (var i = 0; i < logicalLines.Count; i++)
        {
            var logicalLine = logicalLines[i];
            var contentStart = logicalLine.Area.Start;
            var inlineSize = logicalLine.Area.InlineSize;
            var inlineDirection = isVertical ? logicalLine.Area.InlineProgression : 1;
            if (inlineSize <= 0f)
            {
                continue;
            }

            var currentBlockCoordinate = logicalLine.Area.BlockCoordinate;
            var lineOverflows = logicalLine.Advance > inlineSize + TextLengthTolerance;
            var lineRuns = lineOverflows && marker is not null
                ? CreateEllipsizedInlineSizeTextRuns(logicalLine.Runs, inlineSize, marker, geometryBounds, assetLoader)
                : logicalLine.Runs;
            if (lineRuns.Length == 0)
            {
                continue;
            }

            var renderedAdvance = SumInlineSizeTextRunAdvances(lineRuns);
            var drawX = isVertical
                ? currentBlockCoordinate
                : IsHorizontalRightToLeftInlineSizeFlow(flow)
                    ? contentStart + inlineSize - renderedAdvance
                    : contentStart;
            var drawY = isVertical
                ? inlineDirection < 0 ? contentStart + inlineSize : contentStart
                : currentBlockCoordinate;
            var clipRect = lineOverflows
                ? CreateInlineSizeClipRect(svgTextBase, lineRuns, drawX, drawY, contentStart, inlineSize, geometryBounds, assetLoader)
                : SKRect.Empty;
            if (lineOverflows && clipRect.IsEmpty)
            {
                return false;
            }

            var visualLineRuns = CreateVisualInlineSizeTextRuns(svgTextBase, lineRuns, geometryBounds, assetLoader);
            var placeVisualRunsRightToLeft = ShouldPlacePlainTextInlineSizeLineRightToLeft(svgTextBase, isVertical, lineRuns);
            lines.Add(new InlineSizeTextLine(lineRuns, visualLineRuns, clipRect, drawX, drawY, logicalLine.Advance, placeVisualRunsRightToLeft, lineOverflows));
            hasClippedLine |= lineOverflows;
            finalX = isVertical ? drawX : drawX + logicalLine.Advance;
            finalY = isVertical ? drawY + (logicalLine.Advance * inlineDirection) : drawY;
        }

        if (lines.Count == 0 ||
            (lines.Count == 1 && !hasClippedLine && textAlign == SKTextAlign.Left && !textArea.IsShapeInside && !textArea.HasShapeSubtract))
        {
            return false;
        }

        layout = new InlineSizeTextOverflowLayout(lines.ToArray(), finalX, finalY);
        return true;
    }

    private static bool TryCreateWrappedInlineSizeTextLengthLayout(
        SvgTextBase svgTextBase,
        float currentX,
        float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool trimLeadingWhitespaceAtStart,
        out WrappedInlineSizeTextLengthLayout? layout)
    {
        layout = null;
        if (!CanUseWrappedInlineSizeTextLengthLayout(svgTextBase) ||
            !TryGetOwnTextLength(svgTextBase, viewport, isVertical: false, out var specifiedLength) ||
            specifiedLength <= 0f ||
            !TryCollectFlattenedTextCodepoints(
                svgTextBase,
                trimLeadingWhitespaceAtStart,
                viewport,
                assetLoader,
                applyRootPositions: false,
                preservePreLineBreaks: PreservesInlineLineBreaksInTextSubtree(svgTextBase),
                out var flattenedCodepoints) ||
            flattenedCodepoints.Count == 0 ||
            ContainsFlattenedAbsolutePositions(flattenedCodepoints) ||
            !AllowsInlineSizeWrapping(flattenedCodepoints))
        {
            return false;
        }

        var combinedText = CreateFlattenedText(flattenedCodepoints, 0, flattenedCodepoints.Count);
        if (ContainsMixedStrongDirections(combinedText))
        {
            return false;
        }

        var naturalAdvances = MeasureFlattenedNaturalAdvances(flattenedCodepoints, geometryBounds, assetLoader);
        var preparedRuns = new PreparedSequentialRun[flattenedCodepoints.Count];
        for (var i = 0; i < flattenedCodepoints.Count; i++)
        {
            preparedRuns[i] = new PreparedSequentialRun(flattenedCodepoints[i].StyleSource, flattenedCodepoints[i].Codepoint, naturalAdvances[i]);
        }

        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);

        var textAlign = GetTextAnchorAlign(svgTextBase, geometryBounds);
        if (!TryCreateInlineSizeTextArea(
                svgTextBase,
                preparedRuns,
                currentX,
                currentY,
                viewport,
                geometryBounds,
                assetLoader,
                textAlign,
                out var textArea,
                out var firstLineBlockCoordinate) ||
            textArea is null ||
            textArea.IsVertical ||
            GetInlineSizeTextAreaExtent(textArea) <= 0f)
        {
            return false;
        }

        var segments = CreateInlineSizeWrapSegments(flattenedCodepoints, naturalAdvances);
        if (segments.Count == 0)
        {
            return false;
        }

        var lineAdvance = GetInlineSizeLineAdvance(preparedRuns, geometryBounds, assetLoader);
        var maxLineSearchCount = textArea.GetMaxWrappedLineSearchCount(firstLineBlockCoordinate, lineAdvance, segments.Count, blockProgression: 1);
        if (maxLineSearchCount <= 0)
        {
            return false;
        }

        var logicalLines = CreateWrappedInlineSizeLogicalLines(
            segments,
            lineIndex => textArea.ResolveWrappedLineArea(lineIndex, firstLineBlockCoordinate, lineAdvance, blockProgression: 1),
            maxLineSearchCount,
            PreservesLineEdgeWhitespace(flattenedCodepoints));
        if (logicalLines.Count <= 1)
        {
            return false;
        }

        var targetLineLengths = CreateWrappedTextLengthLineTargets(
            logicalLines,
            flattenedCodepoints,
            naturalAdvances,
            geometryBounds,
            specifiedLength);
        var lines = new List<WrappedInlineSizeTextLengthLine>(logicalLines.Count);
        var finalX = currentX;
        var finalY = currentY;
        for (var i = 0; i < logicalLines.Count; i++)
        {
            var logicalLine = logicalLines[i];
            if (logicalLine.Area.InlineSize <= 0f)
            {
                continue;
            }

            var lineRuns = logicalLine.Runs;
            var sourceRunCount = CountSourceCodepointRuns(lineRuns);
            if (sourceRunCount == 0)
            {
                continue;
            }

            var lineNaturalAdvance = GetWrappedTextLengthLineNaturalAdvance(lineRuns, flattenedCodepoints, naturalAdvances, geometryBounds);
            var targetLineLength = i < targetLineLengths.Length ? targetLineLengths[i] : lineNaturalAdvance;
            var lengthAdjust = GetOwnLengthAdjust(svgTextBase);
            var scaleGlyphs = lengthAdjust == SvgTextLengthAdjust.SpacingAndGlyphs;
            var glyphScaleX = scaleGlyphs && lineNaturalAdvance > 0f
                ? targetLineLength / lineNaturalAdvance
                : 1f;
            var extraGapAdvance = !scaleGlyphs && sourceRunCount > 1
                ? (targetLineLength - lineNaturalAdvance) / (sourceRunCount - 1)
                : 0f;
            if (scaleGlyphs && (!IsValidPositiveAdvance(lineNaturalAdvance) || glyphScaleX <= 0f))
            {
                return false;
            }

            var drawX = logicalLine.Area.Start;
            var drawY = logicalLine.Area.BlockCoordinate;
            if (!TryCreateWrappedTextLengthLineRuns(
                    lineRuns,
                    flattenedCodepoints,
                    naturalAdvances,
                    drawX,
                    drawY,
                    geometryBounds,
                    extraGapAdvance,
                    glyphScaleX,
                    scaleGlyphs,
                    out var positionedRuns))
            {
                return false;
            }

            lines.Add(new WrappedInlineSizeTextLengthLine(positionedRuns, drawX, drawY, targetLineLength));
            finalX = drawX + targetLineLength;
            finalY = drawY;
        }

        if (lines.Count <= 1)
        {
            return false;
        }

        layout = new WrappedInlineSizeTextLengthLayout(lines.ToArray(), finalX, finalY);
        return true;
    }

    private static bool CanUseWrappedInlineSizeTextLengthLayout(SvgTextBase svgTextBase)
    {
        return HasOwnTextLengthAdjustment(svgTextBase) &&
               HasExplicitInlineSizeLayout(svgTextBase) &&
               GetOwnLengthAdjust(svgTextBase) is SvgTextLengthAdjust.Spacing or SvgTextLengthAdjust.SpacingAndGlyphs &&
               AllowsInlineSizeWrapping(svgTextBase) &&
               !IsVerticalWritingMode(svgTextBase) &&
               !IsRightToLeft(svgTextBase) &&
               !HasRotateValues(svgTextBase) &&
               !HasNonBaselineShift(svgTextBase) &&
               !HasUnsupportedRootWrappedTextLengthPositioning(svgTextBase) &&
               !HasActiveShapeTextLayout(svgTextBase) &&
               !HasAbsolutelyPositionedDescendantTextChunk(svgTextBase) &&
               !ContainsUnsupportedFlattenedTextLengthContent(svgTextBase) &&
               ResolveTextOverflowMarker(svgTextBase) is null;
    }

    private static float[] CreateWrappedTextLengthLineTargets(
        IReadOnlyList<InlineSizeLogicalLine> logicalLines,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        SKRect geometryBounds,
        float specifiedLength)
    {
        var targets = new float[logicalLines.Count];
        if (logicalLines.Count == 0 || specifiedLength <= 0f)
        {
            return targets;
        }

        var naturalLineAdvances = new float[logicalLines.Count];
        var totalNaturalAdvance = 0f;
        for (var i = 0; i < logicalLines.Count; i++)
        {
            var naturalAdvance = GetWrappedTextLengthLineNaturalAdvance(logicalLines[i].Runs, codepoints, naturalAdvances, geometryBounds);
            naturalLineAdvances[i] = Math.Max(0f, naturalAdvance);
            totalNaturalAdvance += naturalLineAdvances[i];
        }

        if (totalNaturalAdvance <= TextLengthTolerance)
        {
            var equalTarget = specifiedLength / logicalLines.Count;
            for (var i = 0; i < targets.Length; i++)
            {
                targets[i] = equalTarget;
            }

            return targets;
        }

        var assigned = 0f;
        var lastNonEmptyLine = -1;
        for (var i = 0; i < targets.Length; i++)
        {
            if (naturalLineAdvances[i] <= 0f)
            {
                targets[i] = 0f;
                continue;
            }

            lastNonEmptyLine = i;
            targets[i] = specifiedLength * naturalLineAdvances[i] / totalNaturalAdvance;
            assigned += targets[i];
        }

        if (lastNonEmptyLine >= 0)
        {
            targets[lastNonEmptyLine] += specifiedLength - assigned;
        }

        return targets;
    }

    private static bool HasUnsupportedRootWrappedTextLengthPositioning(SvgTextBase svgTextBase)
    {
        return svgTextBase.X.Count > 1 ||
               svgTextBase.Y.Count > 1 ||
               svgTextBase.Dx.Count > 1 ||
               svgTextBase.Dy.Count > 1;
    }

    private static bool ContainsFlattenedAbsolutePositions(IReadOnlyList<FlattenedTextCodepoint> codepoints)
    {
        for (var i = 0; i < codepoints.Count; i++)
        {
            if (codepoints[i].X.HasValue || codepoints[i].Y.HasValue)
            {
                return true;
            }
        }

        return false;
    }

    private static bool AllowsInlineSizeWrapping(IReadOnlyList<FlattenedTextCodepoint> codepoints)
    {
        for (var i = 0; i < codepoints.Count; i++)
        {
            if (!AllowsInlineSizeWrapping(codepoints[i].StyleSource))
            {
                return false;
            }
        }

        return true;
    }

    private static bool PreservesLineEdgeWhitespace(IReadOnlyList<FlattenedTextCodepoint> codepoints)
    {
        for (var i = 0; i < codepoints.Count; i++)
        {
            if (PreservesLineEdgeWhitespace(codepoints[i].StyleSource))
            {
                return true;
            }
        }

        return false;
    }

    private static int CountSourceCodepointRuns(IReadOnlyList<InlineSizeTextRun> runs)
    {
        var count = 0;
        for (var i = 0; i < runs.Count; i++)
        {
            if (runs[i].SourceCodepointIndex >= 0)
            {
                count++;
            }
        }

        return count;
    }

    private static float GetWrappedTextLengthLineNaturalAdvance(
        IReadOnlyList<InlineSizeTextRun> runs,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        SKRect geometryBounds)
    {
        var advance = 0f;
        var sourceRunCount = CountSourceCodepointRuns(runs);
        var sourceRunIndex = 0;
        for (var i = 0; i < runs.Count; i++)
        {
            var sourceIndex = runs[i].SourceCodepointIndex;
            if (sourceIndex < 0 || sourceIndex >= codepoints.Count)
            {
                continue;
            }

            advance += naturalAdvances[sourceIndex];
            if (sourceRunIndex < sourceRunCount - 1)
            {
                advance += GetInterCodepointSpacingAdvance(codepoints[sourceIndex], naturalAdvances[sourceIndex], geometryBounds);
            }

            sourceRunIndex++;
        }

        return advance;
    }

    private static float GetInterCodepointSpacingAdvance(
        FlattenedTextCodepoint codepoint,
        float naturalAdvance,
        SKRect geometryBounds)
    {
        var styleSource = codepoint.StyleSource;
        var spacing = 0f;
        if (SupportsLetterSpacing(codepoint.Codepoint))
        {
            spacing += ResolveSpacingValue(styleSource, styleSource.LetterSpacing, geometryBounds, naturalAdvance);
        }

        if (IsWhitespaceCodepoint(codepoint.Codepoint))
        {
            spacing += ResolveSpacingValue(styleSource, styleSource.WordSpacing, geometryBounds, naturalAdvance);
        }

        return spacing;
    }

    private static bool TryCreateWrappedTextLengthLineRuns(
        IReadOnlyList<InlineSizeTextRun> lineRuns,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        float drawX,
        float drawY,
        SKRect geometryBounds,
        float extraGapAdvance,
        float glyphScaleX,
        bool scaleGlyphs,
        out PositionedCodepointRun[] positionedRuns)
    {
        positionedRuns = Array.Empty<PositionedCodepointRun>();
        var sourceRunCount = CountSourceCodepointRuns(lineRuns);
        if (sourceRunCount == 0)
        {
            return false;
        }

        var groupCount = 0;
        var groupSearchStart = 0;
        while (TryGetNextWrappedTextLengthGroup(
                   lineRuns,
                   codepoints,
                   ref groupSearchStart,
                   out _,
                   out _,
                   out _,
                   out _))
        {
            groupCount++;
        }

        if (groupCount == 0)
        {
            return false;
        }

        var groups = new WrappedTextLengthRunGroup[groupCount];
        groupSearchStart = 0;
        var groupIndex = 0;
        while (TryGetNextWrappedTextLengthGroup(
                   lineRuns,
                   codepoints,
                   ref groupSearchStart,
                   out var groupStart,
                   out var groupEnd,
                   out var groupStyleSource,
                   out var renderedCount))
        {
            groups[groupIndex] = new WrappedTextLengthRunGroup(groupStyleSource, groupStart, groupEnd, renderedCount);
            groupIndex++;
        }

        var currentOffset = 0f;
        var currentYOffset = 0f;
        var sourceRunIndex = 0;
        groupIndex = 0;
        for (var i = 0; i < lineRuns.Count; i++)
        {
            var sourceIndex = lineRuns[i].SourceCodepointIndex;
            if (sourceIndex < 0 || sourceIndex >= codepoints.Count)
            {
                continue;
            }

            while (groupIndex < groups.Length && i >= groups[groupIndex].End)
            {
                groupIndex++;
            }

            if (groupIndex >= groups.Length)
            {
                return false;
            }

            var codepoint = codepoints[sourceIndex];
            currentOffset += codepoint.Dx;
            currentYOffset += codepoint.Dy;
            var placementX = drawX + currentOffset;
            var placementY = drawY + currentYOffset;
            var placement = new PositionedCodepointPlacement(
                new SKPoint(placementX, placementY),
                0f,
                glyphScaleX,
                scaleGlyphs ? drawX : placementX);

            ref var group = ref groups[groupIndex];
            group.AddPlacement(codepoint.Codepoint.Length, placement);

            if (sourceRunIndex < sourceRunCount - 1)
            {
                var clusterAdvance = scaleGlyphs
                    ? naturalAdvances[sourceIndex] * glyphScaleX
                    : naturalAdvances[sourceIndex] + GetInterCodepointSpacingAdvance(codepoint, naturalAdvances[sourceIndex], geometryBounds) + extraGapAdvance;
                currentOffset += IsValidPositiveAdvance(clusterAdvance) ? clusterAdvance : 0f;
            }

            sourceRunIndex++;
        }

        var groupedRuns = new PositionedCodepointRun[groups.Length];
        for (var i = 0; i < groups.Length; i++)
        {
            var group = groups[i];
            var text = CreateWrappedTextLengthRunText(lineRuns, codepoints, group.Start, group.End, group.CharCount);
            groupedRuns[i] = new PositionedCodepointRun(group.StyleSource, text, group.Placements);
        }

        positionedRuns = groupedRuns;
        return true;
    }
}

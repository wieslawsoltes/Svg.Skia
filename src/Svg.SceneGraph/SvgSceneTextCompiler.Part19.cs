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

    private static bool TryCreateInlineSizeTextPathFragment(
        SvgTextBase svgTextBase,
        float currentX,
        float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out InlineSizeTextPathFragment fragment)
    {
        fragment = default;
        if (!TryGetSingleInlineSizeTextPathChild(svgTextBase, out var textPath) ||
            textPath is null ||
            IsVerticalWritingMode(svgTextBase) ||
            IsVerticalWritingMode(textPath) ||
            IsRightToLeft(svgTextBase) ||
            HasOwnTextLengthAdjustment(svgTextBase) ||
            textPath.Method == SvgTextPathMethod.Stretch ||
            ResolveTextOverflowMarker(svgTextBase) is not null ||
            HasActiveShapeTextLayout(svgTextBase) ||
            HasNonNoneCssTextProperty(svgTextBase.ShapeSubtract) ||
            HasInlineSizeLayout(textPath) ||
            HasNestedTextPathContent(textPath) ||
            svgTextBase.Dx.Count > 1 ||
            svgTextBase.Dy.Count > 0 ||
            HasRecursiveTextPathReference(textPath) ||
            !TryResolveTextPathGeometry(textPath, viewport, out _, out var skPath, out var textPathGeometryBounds, out var pathSamples, out var pathLength, out var isClosedLoop) ||
            !TryCollectTextPathRuns(textPath, viewport, out var runs) ||
            runs.Count == 0)
        {
            return false;
        }

        if (HasOwnTextLengthAdjustment(textPath) && runs.Count != 1)
        {
            return false;
        }

        if (!TryMeasureInlineSizeTextPathRunsAdvance(textPath, runs, viewport, textPathGeometryBounds, assetLoader, out var totalAdvance))
        {
            return false;
        }

        if (totalAdvance <= 0f)
        {
            return false;
        }

        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);

        if (!TryGetInlineSize(svgTextBase, viewport, assetLoader, isVertical: false, out var inlineSize) ||
            inlineSize <= 0f ||
            totalAdvance > inlineSize + TextLengthTolerance)
        {
            return false;
        }

        var textAlign = GetTextAnchorAlign(svgTextBase, geometryBounds);
        var contentStart = GetAlignedStartCoordinate(currentX, inlineSize, textAlign);
        var textPathAlign = GetTextAnchorAlign(textPath, textPathGeometryBounds);
        var anchorX = GetAnchorCoordinateFromAlignedStart(contentStart, totalAdvance, textPathAlign);
        ResolveTextPathChunkOffsets(textPath, useCurrentPositionOffset: true, anchorX, currentY, viewport, assetLoader, pathSamples, out var horizontalOffset, out var verticalOffset);

        var startOffset = horizontalOffset + ResolveTextPathStartOffset(textPath, skPath, viewport, pathLength);
        var pathOffset = ApplyTextAnchor(textPath, startOffset, textPathGeometryBounds, totalAdvance);
        pathOffset = ApplyTextPathSideOffset(textPath, pathOffset, pathLength, totalAdvance);

        fragment = new InlineSizeTextPathFragment(
            textPath,
            runs.ToArray(),
            pathSamples,
            isClosedLoop,
            textPathGeometryBounds,
            pathOffset,
            verticalOffset,
            anchorX,
            currentY,
            contentStart + totalAdvance,
            currentY,
            totalAdvance);
        return true;
    }

    private static bool TryGetSingleInlineSizeTextPathChild(SvgTextBase svgTextBase, out SvgTextPath? textPath)
    {
        textPath = null;
        return TryGetSingleInlineSizeTextPathChild(GetContentNodeList(svgTextBase), ref textPath) && textPath is not null;
    }

    private static bool TryGetSingleInlineSizeTextPathChild(IReadOnlyList<ISvgNode> contentNodes, ref SvgTextPath? textPath)
    {
        for (var i = 0; i < contentNodes.Count; i++)
        {
            var node = contentNodes[i];
            switch (node)
            {
                case SvgTextPath candidate:
                    if (!CanRenderTextSubtree(candidate) ||
                        textPath is not null)
                    {
                        return false;
                    }

                    textPath = candidate;
                    break;

                case SvgAnchor svgAnchor:
                    if (!CanRenderTextSubtree(svgAnchor) ||
                        !TryGetSingleInlineSizeTextPathChild(GetContentNodeList(svgAnchor), ref textPath))
                    {
                        return false;
                    }

                    break;

                case SvgTextSpan svgTextSpan:
                    if (!CanRenderTextSubtree(svgTextSpan) ||
                        HasExplicitTextPositioning(svgTextSpan) ||
                        !TryGetSingleInlineSizeTextPathChild(GetContentNodeList(svgTextSpan), ref textPath))
                    {
                        return false;
                    }

                    break;

                case not SvgTextBase:
                    if (!string.IsNullOrWhiteSpace(node.Content))
                    {
                        return false;
                    }

                    break;

                default:
                    return false;
            }
        }

        return true;
    }

    private static bool HasNestedTextPathContent(SvgTextPath svgTextPath)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        var contentNodes = GetContentNodeList(svgTextPath);
        for (var i = 0; i < contentNodes.Count; i++)
        {
            if (contentNodes[i] is SvgTextPath ||
                contentNodes[i] is SvgTextBase childTextBase && HasNestedTextPathContent(childTextBase))
            {
                return true;
            }
        }

        return false;
    }

    private static bool HasNestedTextPathContent(SvgTextBase svgTextBase)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        var contentNodes = GetContentNodeList(svgTextBase);
        for (var i = 0; i < contentNodes.Count; i++)
        {
            if (contentNodes[i] is SvgTextPath ||
                contentNodes[i] is SvgTextBase childTextBase && HasNestedTextPathContent(childTextBase))
            {
                return true;
            }
        }

        return false;
    }

    private static float GetAnchorCoordinateFromAlignedStart(float alignedStart, float totalAdvance, SKTextAlign textAlign)
    {
        return textAlign switch
        {
            SKTextAlign.Center => alignedStart + (totalAdvance * 0.5f),
            SKTextAlign.Right => alignedStart + totalAdvance,
            _ => alignedStart
        };
    }

    private static bool TryCreateInlineSizeTextOverflowLayout(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        float currentX,
        float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out InlineSizeTextOverflowLayout? layout)
    {
        layout = null;
        if (!CanUseInlineSizeTextOverflowLayout(svgTextBase, runs, geometryBounds, assetLoader) ||
            !TryPrepareInlineSizeSequentialTextRuns(svgTextBase, runs, geometryBounds, assetLoader, out var preparedText) ||
            preparedText is null)
        {
            return false;
        }

        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);

        var textAlign = GetTextAnchorAlign(svgTextBase, geometryBounds);
        if (!TryCreateInlineSizeTextArea(
                svgTextBase,
                preparedText.Runs,
                currentX,
                currentY,
                viewport,
                geometryBounds,
                assetLoader,
                textAlign,
                out var textArea,
                out var firstLineBlockCoordinate) ||
            textArea is null ||
            GetInlineSizeTextAreaExtent(textArea) <= 0f)
        {
            return false;
        }

        var allowsWrapping = AllowsInlineSizeWrapping(svgTextBase, preparedText.Runs);
        return allowsWrapping
            ? TryCreateWrappedInlineSizeTextLayout(
                svgTextBase,
                preparedText.Runs,
                textArea,
                firstLineBlockCoordinate,
                textAlign,
                geometryBounds,
                assetLoader,
                out layout)
            : TryCreateSingleLineInlineSizeTextLayout(
                svgTextBase,
                preparedText.Runs,
                preparedText.TotalAdvance,
                textArea,
                firstLineBlockCoordinate,
                textAlign,
                geometryBounds,
                assetLoader,
                out layout);
    }

    private static bool TryPrepareInlineSizeSequentialTextRuns(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out PreparedSequentialText? preparedText)
    {
        var canIgnoreRootTextLength = HasOwnTextLengthAdjustment(svgTextBase) &&
                                      HasExplicitLineBreakRun(runs);
        for (var i = 0; i < runs.Count; i++)
        {
            if (!CanPrepareInlineSizeTextRun(
                    runs[i],
                    geometryBounds,
                    assetLoader,
                    canIgnoreRootTextLength && ReferenceEquals(runs[i].StyleSource, svgTextBase)))
            {
                preparedText = null;
                return false;
            }
        }

        if (runs.Count == 0 ||
            !s_preparedTextEngine.TryPrepareSequentialText(runs, geometryBounds, assetLoader, out var prepared) ||
            prepared.Runs.Count != runs.Count)
        {
            preparedText = null;
            return false;
        }

        preparedText = prepared;
        return true;
    }

    private static float GetInlineSizeTextAreaExtent(InlineSizeTextArea textArea)
    {
        return textArea.IsVertical ? textArea.Bounds.Height : textArea.Bounds.Width;
    }

    private static InlineSizeFlow GetInlineSizeFlow(SvgTextBase svgTextBase)
    {
        if (IsVerticalWritingMode(svgTextBase))
        {
            return IsVerticalLeftToRightBlockFlow(svgTextBase)
                ? InlineSizeFlow.VerticalLeftToRightColumns
                : InlineSizeFlow.VerticalRightToLeftColumns;
        }

        return IsRightToLeft(svgTextBase)
            ? InlineSizeFlow.HorizontalRightToLeft
            : InlineSizeFlow.HorizontalLeftToRight;
    }

    private static bool IsVerticalInlineSizeFlow(InlineSizeFlow flow)
    {
        return flow is InlineSizeFlow.VerticalRightToLeftColumns or InlineSizeFlow.VerticalLeftToRightColumns;
    }

    private static bool IsHorizontalRightToLeftInlineSizeFlow(InlineSizeFlow flow)
    {
        return flow == InlineSizeFlow.HorizontalRightToLeft;
    }

    private static int GetInlineSizeBlockProgression(InlineSizeFlow flow)
    {
        return flow == InlineSizeFlow.VerticalRightToLeftColumns ? -1 : 1;
    }

    private static bool IsVerticalLeftToRightBlockFlow(SvgTextBase svgTextBase)
    {
        var writingMode = GetInheritedTextAttribute(svgTextBase, "writing-mode");
        return string.Equals(writingMode?.Trim(), "vertical-lr", StringComparison.OrdinalIgnoreCase);
    }

    private static float SumInlineSizeTextRunAdvances(IReadOnlyList<InlineSizeTextRun> runs)
    {
        var advance = 0f;
        for (var i = 0; i < runs.Count; i++)
        {
            advance += runs[i].Advance;
        }

        return advance;
    }

    private static InlineSizeTextRun[] CreateVisualInlineSizeTextRuns(
        SvgTextBase svgTextBase,
        IReadOnlyList<InlineSizeTextRun> logicalRuns,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (!NeedsInlineSizeBidiOrdering(svgTextBase, logicalRuns))
        {
            return logicalRuns.ToArray();
        }

        var combinedText = string.Concat(logicalRuns.Select(static run => run.Text));
        if (!CanUseInlineSizeBidiOrdering(svgTextBase, combinedText))
        {
            return logicalRuns.ToArray();
        }

        var baseDirection = IsRightToLeft(svgTextBase) ? SvgTextDirection.RightToLeft : SvgTextDirection.LeftToRight;
        var bidiRuns = CreateLogicalBidiRuns(svgTextBase, combinedText, baseDirection, logicalRuns);
        if (bidiRuns.Count <= 1)
        {
            return logicalRuns.ToArray();
        }

        var runEndIndices = new int[logicalRuns.Count];
        var charIndex = 0;
        for (var i = 0; i < logicalRuns.Count; i++)
        {
            charIndex += logicalRuns[i].Text.Length;
            runEndIndices[i] = charIndex;
        }

        var visualRuns = new List<InlineSizeTextRun>(logicalRuns.Count);
        foreach (var bidiRun in bidiRuns)
        {
            var startCharIndex = bidiRun.StartCharIndex;
            var endCharIndex = startCharIndex + bidiRun.Length;
            while (startCharIndex < endCharIndex)
            {
                var runIndex = GetSequentialRunIndex(runEndIndices, startCharIndex);
                var previousRunEnd = runIndex == 0 ? 0 : runEndIndices[runIndex - 1];
                var chunkEndCharIndex = Math.Min(endCharIndex, runEndIndices[runIndex]);
                if (chunkEndCharIndex <= startCharIndex)
                {
                    break;
                }

                var sourceRun = logicalRuns[runIndex];
                var chunk = sourceRun.Text.Substring(startCharIndex - previousRunEnd, chunkEndCharIndex - startCharIndex);
                if (!string.IsNullOrEmpty(chunk))
                {
                    var advance = MeasureTextAdvance(sourceRun.StyleSource, chunk, geometryBounds, assetLoader);
                    visualRuns.Add(new InlineSizeTextRun(sourceRun.StyleSource, chunk, advance, startCharIndex));
                }

                startCharIndex = chunkEndCharIndex;
            }
        }

        return visualRuns.Count > 0 ? visualRuns.ToArray() : logicalRuns.ToArray();
    }

    private static bool ShouldPlacePlainTextInlineSizeLineRightToLeft(
        SvgTextBase svgTextBase,
        bool isVertical,
        IReadOnlyList<InlineSizeTextRun> logicalRuns)
    {
        if (isVertical ||
            SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase) != SvgUnicodeBidiMode.PlainText)
        {
            return false;
        }

        for (var runIndex = 0; runIndex < logicalRuns.Count; runIndex++)
        {
            var text = logicalRuns[runIndex].Text;
            if (string.IsNullOrEmpty(text))
            {
                continue;
            }

            var codepoints = SplitCodepointsReadOnly(text);
            for (var i = 0; i < codepoints.Count; i++)
            {
                var direction = SvgTextBidiResolver.GetStrongDirection(codepoints[i]);
                if (direction != 0)
                {
                    return direction < 0;
                }
            }
        }

        return false;
    }

    private static float GetInlineSizeVisualRunCursorX(InlineSizeTextLine line)
    {
        return line.PlaceVisualRunsRightToLeft
            ? line.StartX + SumInlineSizeTextRunAdvances(line.VisualRuns)
            : line.StartX;
    }

    private static float TakeInlineSizeVisualRunX(InlineSizeTextLine line, InlineSizeTextRun run, ref float cursorX)
    {
        if (line.PlaceVisualRunsRightToLeft)
        {
            cursorX -= run.Advance;
            return cursorX;
        }

        var runX = cursorX;
        cursorX += run.Advance;
        return runX;
    }

    private static bool NeedsInlineSizeBidiOrdering(SvgTextBase svgTextBase, IReadOnlyList<InlineSizeTextRun> logicalRuns)
    {
        if (logicalRuns.Count == 0)
        {
            return false;
        }

        var combinedText = string.Concat(logicalRuns.Select(static run => run.Text));
        if (SvgTextBidiResolver.NeedsVisualOrdering(svgTextBase, combinedText))
        {
            return true;
        }

        var baseDirection = IsRightToLeft(svgTextBase) ? SvgTextDirection.RightToLeft : SvgTextDirection.LeftToRight;
        var paragraphMode = SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase);
        for (var i = 0; i < logicalRuns.Count; i++)
        {
            var mode = SvgTextBidiResolver.ResolveUnicodeBidi(logicalRuns[i].StyleSource);
            if (mode == SvgUnicodeBidiMode.Normal)
            {
                continue;
            }

            var direction = SvgTextBidiResolver.ResolveDirection(logicalRuns[i].StyleSource);
            if (mode != paragraphMode || direction != baseDirection)
            {
                return true;
            }
        }

        return false;
    }

    private static bool TryCreateSingleLineInlineSizeTextLayout(
        SvgTextBase svgTextBase,
        IReadOnlyList<PreparedSequentialRun> preparedRuns,
        float totalAdvance,
        InlineSizeTextArea textArea,
        float firstLineBlockCoordinate,
        SKTextAlign textAlign,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out InlineSizeTextOverflowLayout? layout)
    {
        layout = null;
        var flow = GetInlineSizeFlow(svgTextBase);
        var isVertical = IsVerticalInlineSizeFlow(flow);
        var lineAdvance = GetInlineSizeLineAdvance(preparedRuns, geometryBounds, assetLoader);
        var area = textArea.IsShapeInside
            ? textArea.ResolveWrappedLineArea(0, firstLineBlockCoordinate, lineAdvance, GetInlineSizeBlockProgression(flow))
            : textArea.ResolveLineArea(firstLineBlockCoordinate, lineAdvance);
        if (area.InlineSize <= 0f)
        {
            return false;
        }

        var contentStart = area.Start;
        var inlineSize = area.InlineSize;
        var inlineDirection = isVertical ? area.InlineProgression : 1;
        var overflows = totalAdvance > inlineSize + TextLengthTolerance;
        if (!overflows && textAlign == SKTextAlign.Left && !textArea.IsShapeInside && !textArea.HasShapeSubtract)
        {
            return false;
        }

        var marker = overflows ? ResolveTextOverflowMarker(svgTextBase) : null;
        var layoutRuns = marker is null
            ? CreateInlineSizeTextRuns(preparedRuns)
            : CreateEllipsizedInlineSizeTextRuns(preparedRuns, inlineSize, marker, geometryBounds, assetLoader);
        if (layoutRuns.Length == 0)
        {
            return false;
        }

        var renderedAdvance = SumInlineSizeTextRunAdvances(layoutRuns);
        var blockCoordinate = area.BlockCoordinate;
        var drawX = isVertical
            ? blockCoordinate
            : IsHorizontalRightToLeftInlineSizeFlow(flow)
                ? contentStart + inlineSize - renderedAdvance
                : contentStart;
        var drawY = isVertical
            ? inlineDirection < 0 ? contentStart + inlineSize : contentStart
            : blockCoordinate;
        var clipRect = overflows
            ? CreateInlineSizeClipRect(svgTextBase, layoutRuns, drawX, drawY, contentStart, inlineSize, geometryBounds, assetLoader)
            : SKRect.Empty;
        if (overflows && clipRect.IsEmpty)
        {
            return false;
        }

        var visualRuns = CreateVisualInlineSizeTextRuns(svgTextBase, layoutRuns, geometryBounds, assetLoader);
        var placeVisualRunsRightToLeft = ShouldPlacePlainTextInlineSizeLineRightToLeft(svgTextBase, isVertical, layoutRuns);
        var line = new InlineSizeTextLine(layoutRuns, visualRuns, clipRect, drawX, drawY, totalAdvance, placeVisualRunsRightToLeft, overflows);
        layout = new InlineSizeTextOverflowLayout(
            new[] { line },
            isVertical ? drawX : drawX + totalAdvance,
            isVertical ? drawY + (totalAdvance * inlineDirection) : drawY);
        return true;
    }
}

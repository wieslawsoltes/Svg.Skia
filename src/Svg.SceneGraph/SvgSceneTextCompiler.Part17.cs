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

    private static bool TryDrawInlineSizeTextOverflowRuns(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        if (!TryCreateInlineSizeTextOverflowLayout(svgTextBase, runs, currentX, currentY, viewport, geometryBounds, assetLoader, out var layout) ||
            layout is null)
        {
            return false;
        }

        for (var lineIndex = 0; lineIndex < layout.Lines.Count; lineIndex++)
        {
            var line = layout.Lines[lineIndex];
            if (line.ShouldClip)
            {
                canvas.Save();
                canvas.ClipRect(line.ClipRect, SKClipOperation.Intersect);
            }

            if (line.PlaceVisualRunsRightToLeft)
            {
                var cursorX = GetInlineSizeVisualRunCursorX(line);
                for (var i = 0; i < line.VisualRuns.Count; i++)
                {
                    var run = line.VisualRuns[i];
                    var drawX = TakeInlineSizeVisualRunX(line, run, ref cursorX);
                    var drawY = line.BaselineY;
                    DrawTextStringAlignedLeft(
                        run.StyleSource,
                        run.Text,
                        ref drawX,
                        ref drawY,
                        geometryBounds,
                        ignoreAttributes,
                        canvas,
                        assetLoader,
                        getElementAddressKey,
                        contextPaint);
                }
            }
            else
            {
                var drawX = line.StartX;
                var drawY = line.BaselineY;
                for (var i = 0; i < line.VisualRuns.Count; i++)
                {
                    var run = line.VisualRuns[i];
                    DrawTextStringAlignedLeft(
                        run.StyleSource,
                        run.Text,
                        ref drawX,
                        ref drawY,
                        geometryBounds,
                        ignoreAttributes,
                        canvas,
                        assetLoader,
                        getElementAddressKey,
                        contextPaint);
                }
            }

            if (line.ShouldClip)
            {
                canvas.Restore();
            }
        }

        currentX = layout.FinalX;
        currentY = layout.FinalY;
        return true;
    }

    private static bool TryMeasureInlineSizeTextOverflowRuns(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds)
    {
        if (!TryCreateInlineSizeTextOverflowLayout(svgTextBase, runs, currentX, currentY, viewport, viewport, assetLoader, out var layout) ||
            layout is null)
        {
            return false;
        }

        for (var lineIndex = 0; lineIndex < layout.Lines.Count; lineIndex++)
        {
            var line = layout.Lines[lineIndex];
            if (line.PlaceVisualRunsRightToLeft)
            {
                var cursorX = GetInlineSizeVisualRunCursorX(line);
                for (var i = 0; i < line.VisualRuns.Count; i++)
                {
                    var run = line.VisualRuns[i];
                    var drawX = TakeInlineSizeVisualRunX(line, run, ref cursorX);
                    var drawY = line.BaselineY;
                    var runBounds = MeasureTextStringBoundsAlignedLeft(run.StyleSource, run.Text, drawX, drawY, viewport, assetLoader, rotations: null, out _);
                    if (!line.ShouldClip)
                    {
                        UnionBounds(ref bounds, runBounds);
                    }
                    else if (TryIntersectRect(runBounds, line.ClipRect, out var clippedRunBounds))
                    {
                        UnionBounds(ref bounds, clippedRunBounds);
                    }
                }
            }
            else
            {
                var drawX = line.StartX;
                var drawY = line.BaselineY;
                for (var i = 0; i < line.VisualRuns.Count; i++)
                {
                    var run = line.VisualRuns[i];
                    var runBounds = MeasureTextStringBoundsAlignedLeft(run.StyleSource, run.Text, drawX, drawY, viewport, assetLoader, rotations: null, out var advance);
                    if (!line.ShouldClip)
                    {
                        UnionBounds(ref bounds, runBounds);
                    }
                    else if (TryIntersectRect(runBounds, line.ClipRect, out var clippedRunBounds))
                    {
                        UnionBounds(ref bounds, clippedRunBounds);
                    }

                    ApplyInlineAdvance(run.StyleSource, ref drawX, ref drawY, advance);
                }
            }
        }

        currentX = layout.FinalX;
        currentY = layout.FinalY;
        return true;
    }

    private static bool TryDrawInlineSizeTextPathFragment(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        if (TryDrawInlineSizeTextPathFlowLayout(
                svgTextBase,
                ref currentX,
                ref currentY,
                viewport,
                geometryBounds,
                ignoreAttributes,
                canvas,
                assetLoader,
                getElementAddressKey,
                contextPaint))
        {
            return true;
        }

        if (!TryCreateInlineSizeTextPathFragment(svgTextBase, currentX, currentY, viewport, geometryBounds, assetLoader, out var fragment))
        {
            return false;
        }

        var drawX = fragment.AnchorX;
        var drawY = fragment.BaselineY;
        if (DrawTextPath(fragment.TextPath, ref drawX, ref drawY, useCurrentPositionOffset: true, viewport, ignoreAttributes, canvas, assetLoader, references: null, getElementAddressKey, contextPaint) != TextPathRenderResult.Rendered)
        {
            return false;
        }

        currentX = fragment.FinalX;
        currentY = fragment.FinalY;
        return true;
    }

    private static bool TryMeasureInlineSizeTextPathFragment(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds)
    {
        if (TryMeasureInlineSizeTextPathFlowLayout(svgTextBase, ref currentX, ref currentY, viewport, assetLoader, ref bounds))
        {
            return true;
        }

        if (!TryCreateInlineSizeTextPathFragment(svgTextBase, currentX, currentY, viewport, viewport, assetLoader, out var fragment))
        {
            return false;
        }

        var measureX = fragment.AnchorX;
        var measureY = fragment.BaselineY;
        if (MeasureTextPath(fragment.TextPath, ref measureX, ref measureY, useCurrentPositionOffset: true, viewport, assetLoader, ref bounds) != TextPathRenderResult.Rendered)
        {
            return false;
        }

        currentX = fragment.FinalX;
        currentY = fragment.FinalY;
        return true;
    }

    private static bool TryDrawInlineSizeTextPathFlowLayout(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        if (!TryCreateInlineSizeTextPathFlowLayout(svgTextBase, currentX, currentY, viewport, geometryBounds, assetLoader, out var layout) ||
            layout is null)
        {
            return false;
        }

        for (var lineIndex = 0; lineIndex < layout.Lines.Count; lineIndex++)
        {
            var line = layout.Lines[lineIndex];
            var drawX = line.StartX;
            var drawY = line.BaselineY;
            for (var runIndex = 0; runIndex < line.RunIndexes.Length; runIndex++)
            {
                var run = layout.Runs[line.RunIndexes[runIndex]];
                if (run.Kind == InlineSizeTextPathFlowRunKind.Text)
                {
                    var runStartX = drawX;
                    var runStartY = drawY;
                    DrawTextStringAlignedLeft(
                        run.StyleSource,
                        run.Text,
                        ref drawX,
                        ref drawY,
                        geometryBounds,
                        ignoreAttributes,
                        canvas,
                        assetLoader,
                        getElementAddressKey,
                        contextPaint);
                    drawX = runStartX + run.Advance;
                    drawY = runStartY;
                }
                else
                {
                    if (!TryDrawInlineSizeTextPathFlowRun(
                            run,
                            drawX,
                            drawY,
                            viewport,
                            geometryBounds,
                            ignoreAttributes,
                            canvas,
                            assetLoader,
                            getElementAddressKey,
                            contextPaint))
                    {
                        return false;
                    }

                    drawX += run.Advance;
                }
            }
        }

        currentX = layout.FinalX;
        currentY = layout.FinalY;
        return true;
    }

    private static bool TryMeasureInlineSizeTextPathFlowLayout(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds)
    {
        if (!TryCreateInlineSizeTextPathFlowLayout(svgTextBase, currentX, currentY, viewport, viewport, assetLoader, out var layout) ||
            layout is null)
        {
            return false;
        }

        for (var lineIndex = 0; lineIndex < layout.Lines.Count; lineIndex++)
        {
            var line = layout.Lines[lineIndex];
            var drawX = line.StartX;
            var drawY = line.BaselineY;
            for (var runIndex = 0; runIndex < line.RunIndexes.Length; runIndex++)
            {
                var run = layout.Runs[line.RunIndexes[runIndex]];
                if (run.Kind == InlineSizeTextPathFlowRunKind.Text)
                {
                    var runBounds = MeasureTextStringBoundsAlignedLeft(run.StyleSource, run.Text, drawX, drawY, viewport, assetLoader, rotations: null, out _);
                    UnionBounds(ref bounds, runBounds);
                    drawX += run.Advance;
                }
                else
                {
                    if (!TryMeasureInlineSizeTextPathFlowRun(run, drawX, drawY, viewport, assetLoader, ref bounds))
                    {
                        return false;
                    }

                    drawX += run.Advance;
                }
            }
        }

        currentX = layout.FinalX;
        currentY = layout.FinalY;
        return true;
    }

    private static bool TryDrawInlineSizeTextPathFlowRun(
        InlineSizeTextPathFlowRun run,
        float startX,
        float baselineY,
        SKRect viewport,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        if (!TryResolveInlineSizeTextPathFlowOffsets(run, startX, baselineY, viewport, assetLoader, out var hOffset, out var verticalOffset) ||
            run.TextPath is null ||
            run.TextPathRuns is null ||
            run.PathSamples is null)
        {
            return false;
        }

        if (run.TextPath.Method == SvgTextPathMethod.Stretch)
        {
            if (!TryCreateStretchedTextPathRunPaths(run.TextPathRuns, run.PathSamples, run.PathLength, run.IsClosedLoop, hOffset, verticalOffset, viewport, run.GeometryBounds, assetLoader, out var stretchedRuns, out _, out _, run.SpecifiedLengthOverride))
            {
                return false;
            }

            DrawStretchedTextPathRuns(stretchedRuns, viewport, geometryBounds, ignoreAttributes, canvas, assetLoader, references: null, getElementAddressKey, contextPaint);
            return true;
        }

        if (!TryCreateTextPathRunPlacements(run.TextPathRuns, run.PathSamples, run.IsClosedLoop, hOffset, verticalOffset, viewport, run.GeometryBounds, assetLoader, out var positionedRuns, out _, out _, run.SpecifiedLengthOverride))
        {
            return false;
        }

        DrawPositionedTextPathRuns(positionedRuns, viewport, geometryBounds, ignoreAttributes, canvas, assetLoader, references: null, getElementAddressKey, contextPaint);
        return true;
    }

    private static bool TryMeasureInlineSizeTextPathFlowRun(
        InlineSizeTextPathFlowRun run,
        float startX,
        float baselineY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds)
    {
        if (!TryResolveInlineSizeTextPathFlowOffsets(run, startX, baselineY, viewport, assetLoader, out var hOffset, out var verticalOffset) ||
            run.TextPath is null ||
            run.TextPathRuns is null ||
            run.PathSamples is null)
        {
            return false;
        }

        if (run.TextPath.Method == SvgTextPathMethod.Stretch)
        {
            if (!TryCreateStretchedTextPathRunPaths(run.TextPathRuns, run.PathSamples, run.PathLength, run.IsClosedLoop, hOffset, verticalOffset, viewport, run.GeometryBounds, assetLoader, out var stretchedRuns, out _, out _, run.SpecifiedLengthOverride))
            {
                return false;
            }

            for (var i = 0; i < stretchedRuns.Count; i++)
            {
                UnionBounds(ref bounds, stretchedRuns[i].Path.Bounds);
            }

            return true;
        }

        if (!TryCreateTextPathRunPlacements(run.TextPathRuns, run.PathSamples, run.IsClosedLoop, hOffset, verticalOffset, viewport, run.GeometryBounds, assetLoader, out var positionedRuns, out _, out _, run.SpecifiedLengthOverride))
        {
            return false;
        }

        var fallbackResolver = positionedRuns.Count > 0
            ? GetFallbackCodepointResolver(positionedRuns[0].StyleSource)
            : GetFallbackCodepointResolver(run.TextPath!);
        for (var i = 0; i < positionedRuns.Count; i++)
        {
            var runBounds = GetPositionedTextPathRunBounds(positionedRuns[i], run.GeometryBounds, assetLoader, fallbackResolver);
            UnionBounds(ref bounds, runBounds);
        }

        return true;
    }

    private static bool TryResolveInlineSizeTextPathFlowOffsets(
        InlineSizeTextPathFlowRun run,
        float startX,
        float baselineY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out float hOffset,
        out float verticalOffset)
    {
        hOffset = 0f;
        verticalOffset = 0f;
        if (run.TextPath is null ||
            run.PathSamples is null ||
            run.Advance <= 0f)
        {
            return false;
        }

        var textPathAlign = GetTextAnchorAlign(run.TextPath, run.GeometryBounds);
        var anchorX = GetAnchorCoordinateFromAlignedStart(startX, run.Advance, textPathAlign);
        ResolveTextPathChunkOffsets(run.TextPath, useCurrentPositionOffset: true, anchorX, baselineY, viewport, assetLoader, run.PathSamples, out var horizontalOffset, out verticalOffset);
        var startOffset = horizontalOffset + run.ResolvedStartOffset;
        hOffset = ApplyTextAnchor(run.TextPath, startOffset, run.GeometryBounds, run.Advance);
        hOffset = ApplyTextPathSideOffset(run.TextPath, hOffset, run.PathLength, run.Advance);
        return true;
    }

    private static bool TryCreateInlineSizeTextPathFlowLayout(
        SvgTextBase svgTextBase,
        float currentX,
        float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out InlineSizeTextPathFlowLayout? layout)
    {
        layout = null;
        if (!HasInlineSizeLayout(svgTextBase) ||
            IsVerticalWritingMode(svgTextBase) ||
            IsRightToLeft(svgTextBase) ||
            ResolveTextOverflowMarker(svgTextBase) is not null ||
            HasActiveShapeTextLayout(svgTextBase) ||
            HasNonNoneCssTextProperty(svgTextBase.ShapeSubtract))
        {
            return false;
        }

        if (!TryCollectInlineSizeTextPathFlowSegments(svgTextBase, viewport, geometryBounds, assetLoader, out var runs, out var segments) ||
            runs.Length == 0 ||
            segments.Length == 0 ||
            !runs.Any(static run => run.Kind == InlineSizeTextPathFlowRunKind.TextPath))
        {
            return false;
        }

        if (!TryApplyRootTextLengthToInlineSizeTextPathFlow(svgTextBase, viewport, runs, segments))
        {
            return false;
        }

        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);
        var textAlign = GetTextAnchorAlign(svgTextBase, geometryBounds);
        if (!TryCreateInlineSizeTextArea(
                svgTextBase,
                Array.Empty<PreparedSequentialRun>(),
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

        var lineAdvanceRuns = CreateInlineSizeTextPathLineAdvanceRuns(runs);
        var lineAdvance = GetInlineSizeLineAdvance(lineAdvanceRuns, geometryBounds, assetLoader);
        var maxLineSearchCount = textArea.GetMaxWrappedLineSearchCount(firstLineBlockCoordinate, lineAdvance, segments.Length, blockProgression: 1);
        if (maxLineSearchCount <= 0)
        {
            return false;
        }

        var logicalLines = AllowsInlineSizeTextPathFlowWrapping(svgTextBase, runs)
            ? CreateWrappedInlineSizeTextPathFlowLines(
                segments,
                runs,
                lineIndex => textArea.ResolveWrappedLineArea(lineIndex, firstLineBlockCoordinate, lineAdvance, blockProgression: 1),
                maxLineSearchCount,
                PreservesLineEdgeWhitespace(runs))
            : CreateSingleLineInlineSizeTextPathFlowLines(segments, runs, textArea.ResolveLineArea(firstLineBlockCoordinate, lineAdvance));
        if (logicalLines.Count == 0)
        {
            return false;
        }

        var lines = new List<InlineSizeTextPathFlowLine>(logicalLines.Count);
        var finalX = currentX;
        var finalY = currentY;
        for (var i = 0; i < logicalLines.Count; i++)
        {
            var logicalLine = logicalLines[i];
            if (logicalLine.Area.InlineSize <= 0f ||
                logicalLine.RunIndexes.Length == 0)
            {
                continue;
            }

            var startX = logicalLine.Area.Start;
            var baselineY = logicalLine.Area.BlockCoordinate;
            lines.Add(new InlineSizeTextPathFlowLine(logicalLine.RunIndexes, logicalLine.Advance, startX, baselineY));
            finalX = startX + logicalLine.Advance;
            finalY = baselineY;
        }

        if (lines.Count == 0)
        {
            return false;
        }

        layout = new InlineSizeTextPathFlowLayout(runs, lines.ToArray(), finalX, finalY);
        return true;
    }

    private readonly record struct InlineSizeTextPathLogicalLine(int[] RunIndexes, float Advance, InlineSizeLineArea Area);
}

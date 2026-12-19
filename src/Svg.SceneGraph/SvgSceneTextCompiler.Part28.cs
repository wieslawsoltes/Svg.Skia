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

    private static float GetPreparedSequentialRunBoundaryAdvance(
        IReadOnlyList<PreparedSequentialRun> runs,
        int runIndex,
        SKRect geometryBounds)
    {
        if (runIndex < 0 || runIndex >= runs.Count - 1)
        {
            return 0f;
        }

        return GetTextRunTrailingSpacingAdvance(runs[runIndex].StyleSource, runs[runIndex].Text, geometryBounds);
    }

    private static float GetTextRunTrailingSpacingAdvance(
        SvgTextBase styleSource,
        string text,
        SKRect geometryBounds)
    {
        if (string.IsNullOrEmpty(text))
        {
            return 0f;
        }

        var hasLetterSpacing = HasSpacingAdjustment(styleSource.LetterSpacing);
        var hasWordSpacing = HasSpacingAdjustment(styleSource.WordSpacing);
        if (!hasLetterSpacing && !hasWordSpacing)
        {
            return 0f;
        }

        if (IsSimpleAsciiSequentialCompileText(text))
        {
            var trailingChar = text[text.Length - 1];
            var asciiSpacing = 0f;
            if (hasLetterSpacing)
            {
                asciiSpacing += ResolveSpacingValue(styleSource, styleSource.LetterSpacing, geometryBounds, 0f);
            }

            if (hasWordSpacing && char.IsWhiteSpace(trailingChar))
            {
                asciiSpacing += ResolveSpacingValue(styleSource, styleSource.WordSpacing, geometryBounds, 0f);
            }

            return asciiSpacing;
        }

        var lastCodepointStart = GetLastCodepointStart(text);
        if (lastCodepointStart < 0 || lastCodepointStart >= text.Length)
        {
            return 0f;
        }

        var codepoint = text.Substring(lastCodepointStart);
        var spacing = 0f;
        if (hasLetterSpacing && !SuppressesLetterSpacingForRun(text) && SupportsLetterSpacing(codepoint))
        {
            spacing += ResolveSpacingValue(styleSource, styleSource.LetterSpacing, geometryBounds, 0f);
        }

        if (hasWordSpacing && IsWhitespaceCodepoint(codepoint))
        {
            spacing += ResolveSpacingValue(styleSource, styleSource.WordSpacing, geometryBounds, 0f);
        }

        return spacing;
    }

    private static bool TryCollectTextPathRuns(
        IEnumerable<ISvgNode> contentNodes,
        SvgTextBase styleSource,
        SvgTextBase textPathSource,
        SKRect viewport,
        List<TextPathRun> runs,
        ref bool trimLeadingWhitespace,
        ref bool previousEndedWithSpace)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        var contentNodeList = ToContentNodeList(contentNodes);
        for (var nodeIndex = 0; nodeIndex < contentNodeList.Count; nodeIndex++)
        {
            var node = contentNodeList[nodeIndex];
            switch (node)
            {
                case SvgAnchor svgAnchor:
                    if (!CanRenderTextSubtree(svgAnchor))
                    {
                        break;
                    }

                    if (!TryCollectTextPathRuns(GetContentNodeList(svgAnchor), CreateAnchorTextStyleSource(svgAnchor), textPathSource, viewport, runs, ref trimLeadingWhitespace, ref previousEndedWithSpace))
                    {
                        return false;
                    }

                    break;

                case SvgTextSpan svgTextSpan:
                    if (!CanRenderTextSubtree(svgTextSpan))
                    {
                        break;
                    }

                    var firstRunIndex = runs.Count;
                    var childTrimLeadingWhitespace = trimLeadingWhitespace || previousEndedWithSpace;
                    var childPreviousEndedWithSpace = false;
                    if (!TryCollectTextPathRuns(GetContentNodeList(svgTextSpan), svgTextSpan, textPathSource, viewport, runs, ref childTrimLeadingWhitespace, ref childPreviousEndedWithSpace))
                    {
                        return false;
                    }

                    if (runs.Count > firstRunIndex)
                    {
                        var dx = GetTextPathRunOffset(svgTextSpan.Dx, UnitRenderingType.HorizontalOffset, svgTextSpan, viewport);
                        var dy = GetTextPathRunOffset(svgTextSpan.Dy, UnitRenderingType.VerticalOffset, svgTextSpan, viewport);
                        var x = GetTextPathRunAbsolutePosition(svgTextSpan.X, UnitRenderingType.HorizontalOffset, svgTextSpan, viewport);
                        var y = GetTextPathRunAbsolutePosition(svgTextSpan.Y, UnitRenderingType.VerticalOffset, svgTextSpan, viewport);
                        runs[firstRunIndex] = runs[firstRunIndex] with
                        {
                            Dx = runs[firstRunIndex].Dx + dx,
                            Dy = runs[firstRunIndex].Dy + dy,
                            X = x ?? runs[firstRunIndex].X,
                            Y = y ?? runs[firstRunIndex].Y
                        };

                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = childPreviousEndedWithSpace;
                    }

                    break;

                case SvgTextPath:
                    break;

                case SvgTextRef:
                    return false;

                case not SvgTextBase:
                    if (string.IsNullOrEmpty(node.Content))
                    {
                        break;
                    }

                    var text = PrepareText(
                        styleSource,
                        node.Content,
                        trimLeadingWhitespace: trimLeadingWhitespace,
                        trimTrailingWhitespace: IsTerminalContentNode(contentNodeList, nodeIndex));
                    if (!string.IsNullOrEmpty(text))
                    {
                        if (previousEndedWithSpace &&
                            CollapsesTextWhitespace(styleSource) &&
                            text![0] == ' ')
                        {
                            text = text.TrimStart(' ');
                        }

                        if (!string.IsNullOrEmpty(text))
                        {
                            runs.Add(new TextPathRun(styleSource, textPathSource, text!, 0f, 0f, null, null));
                            trimLeadingWhitespace = false;
                            previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                        }
                    }

                    break;
            }
        }

        return true;
    }

    private static float GetTextPathRunOffset(SvgUnitCollection values, UnitRenderingType renderingType, SvgTextBase svgTextBase, SKRect viewport)
    {
        return values is { Count: > 0 }
            ? values[0].ToDeviceValue(renderingType, svgTextBase, viewport)
            : 0f;
    }

    private static float? GetTextPathRunAbsolutePosition(SvgUnitCollection values, UnitRenderingType renderingType, SvgTextBase svgTextBase, SKRect viewport)
    {
        return values is { Count: > 0 }
            ? values[0].ToDeviceValue(renderingType, svgTextBase, viewport)
            : null;
    }

    private static bool HasExplicitStartOffset(SvgTextPath svgTextPath)
    {
        return svgTextPath.StartOffset != SvgUnit.None && svgTextPath.StartOffset != SvgUnit.Empty;
    }

    private static bool HasInlineTextPathGeometry(SvgTextPath svgTextPath)
    {
        return svgTextPath.PathData is { Count: > 0 };
    }

    private static SvgTextBase ResolveTextPathLengthSource(TextPathRun run)
    {
        return HasOwnTextLengthAdjustment(run.StyleSource)
            ? run.StyleSource
            : run.TextPathSource;
    }

    private static SvgTextBase ResolveTextPathFilterSource(TextPathRun run)
    {
        return run.StyleSource is SvgVisualElement visualElement &&
               visualElement.Filter is not null &&
               !FilterEffectsService.IsNone(visualElement.Filter)
            ? run.StyleSource
            : run.TextPathSource;
    }

    private static bool HasRecursiveTextPathReference(SvgTextPath svgTextPath)
    {
        return !HasInlineTextPathGeometry(svgTextPath) &&
               SvgService.HasRecursiveReference(svgTextPath, static e => SvgService.GetEffectiveReferenceUri(e, e.ReferencedPath), new HashSet<Uri>());
    }

    private static float GetTextPathInitialGlyphOffset(IReadOnlyList<TextPathRun> runs, SKRect geometryBounds, ISvgAssetLoader assetLoader)
    {
        var advanceCache = new Dictionary<TextRunAdvanceCacheKey, float>();
        for (var runIndex = 0; runIndex < runs.Count; runIndex++)
        {
            var run = runs[runIndex];
            if (string.IsNullOrEmpty(run.Text))
            {
                continue;
            }

            var codepoints = SplitCodepointsReadOnly(run.Text);
            for (var i = 0; i < codepoints.Count; i++)
            {
                var advance = MeasureTextAdvanceCached(run.StyleSource, codepoints[i], geometryBounds, assetLoader, advanceCache);
                if (advance > 0f)
                {
                    return advance * 0.5f;
                }
            }
        }

        return 0f;
    }

    private static float MeasureTextPathRunsAdvance(IReadOnlyList<TextPathRun> runs, SKRect geometryBounds, ISvgAssetLoader assetLoader)
    {
        var advanceCache = new Dictionary<TextRunAdvanceCacheKey, float>();
        var totalAdvance = 0f;
        for (var i = 0; i < runs.Count; i++)
        {
            totalAdvance += MeasureTextAdvanceCached(runs[i].StyleSource, runs[i].Text, geometryBounds, assetLoader, advanceCache);
        }

        return totalAdvance;
    }

    private static float ResolveTextPathHorizontalOffset(
        SvgTextPath svgTextPath,
        float startOffset,
        float pathLength,
        SKRect geometryBounds,
        IReadOnlyList<TextPathRun> runs,
        ISvgAssetLoader assetLoader)
    {
        var textAlign = GetTextAnchorAlign(svgTextPath, geometryBounds);
        if (textAlign == SKTextAlign.Left &&
            (svgTextPath.Side != SvgTextPathSide.Right || pathLength <= 0f))
        {
            return startOffset;
        }

        var totalAdvance = MeasureTextPathRunsAdvance(runs, geometryBounds, assetLoader);
        var hOffset = GetAlignedStartCoordinate(startOffset, totalAdvance, textAlign);
        return ApplyTextPathSideOffset(svgTextPath, hOffset, pathLength, totalAdvance);
    }

    private static bool TryMeasureInlineSizeTextPathRunsAdvance(
        SvgTextPath textPath,
        IReadOnlyList<TextPathRun> runs,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out float totalAdvance,
        IDictionary<TextRunAdvanceCacheKey, float>? advanceCache = null)
    {
        totalAdvance = 0f;
        if (runs.Count == 0)
        {
            return false;
        }

        advanceCache ??= new Dictionary<TextRunAdvanceCacheKey, float>();

        if (HasOwnTextLengthAdjustment(textPath))
        {
            return runs.Count == 1 &&
                   TryGetOwnTextLength(textPath, viewport, IsVerticalWritingMode(textPath), out totalAdvance) &&
                   totalAdvance > 0f;
        }

        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            if (run.X.HasValue)
            {
                totalAdvance = Math.Max(0f, run.X.Value);
            }

            totalAdvance = Math.Max(0f, totalAdvance + run.Dx);
            var lengthSource = ResolveTextPathLengthSource(run);
            if (!ReferenceEquals(lengthSource, run.TextPathSource) &&
                TryGetOwnTextLength(lengthSource, viewport, IsVerticalWritingMode(run.StyleSource), out var specifiedLength) &&
                specifiedLength > 0f)
            {
                totalAdvance += specifiedLength;
                continue;
            }

            totalAdvance += MeasureTextAdvanceCached(run.StyleSource, run.Text, geometryBounds, assetLoader, advanceCache);
        }

        return totalAdvance > 0f;
    }

    private static void DrawPositionedTextPathRuns(
        IReadOnlyList<PositionedTextPathRun> runs,
        SKRect viewport,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        if (runs.Count == 0)
        {
            return;
        }

        var fallbackResolver = GetFallbackCodepointResolver(runs[0].StyleSource);
        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            if (TryDrawFilteredPositionedTextPathRun(run, viewport, geometryBounds, ignoreAttributes, canvas, assetLoader, references, getElementAddressKey, fallbackResolver, contextPaint))
            {
                continue;
            }

            DrawPositionedTextPathRun(run, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, includeFill: true, includeStroke: true, includeDecorations: true, fallbackResolver, contextPaint);
        }
    }

    private static SKRect GetPositionedTextPathRunBounds(
        PositionedTextPathRun run,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        FallbackCodepointResolver? fallbackResolver)
    {
        return run.HasFastBounds && !run.FastBounds.IsEmpty
            ? run.FastBounds
            : MeasureCodepointPlacementBounds(
                run.StyleSource,
                run.Text,
                run.Placements,
                geometryBounds,
                assetLoader,
                out _,
                fallbackResolver);
    }

    private static void DrawStretchedTextPathRuns(
        IReadOnlyList<StretchedTextPathRun> runs,
        SKRect viewport,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            if (TryDrawFilteredStretchedTextPathRun(run, viewport, geometryBounds, ignoreAttributes, canvas, assetLoader, references, getElementAddressKey, contextPaint))
            {
                continue;
            }

            DrawStretchedTextPathRun(run, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, includeFill: true, includeStroke: true, includeDecorations: true, contextPaint);
        }
    }

    private static void DrawStretchedTextPathRun(
        StretchedTextPathRun run,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        bool includeFill,
        bool includeStroke,
        bool includeDecorations,
        SvgSceneContextPaint? contextPaint)
    {
        using var commandSource = PushTextCommandSource(canvas, run.CommandSource, getElementAddressKey);
        var drawDecorations = includeDecorations && run.Decorations.Count > 0;
        _ = DrawTextPaintOrder(run.StyleSource, includeFill, includeStroke, drawDecorations, phase =>
        {
            switch (phase)
            {
                case TextPaintPhase.Fill:
                    if (SvgScenePaintingService.IsValidFill(run.StyleSource))
                    {
                        var fillPaint = SvgScenePaintingService.GetFillPaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                        if (fillPaint is not null)
                        {
                            canvas.DrawPath(run.Path, fillPaint);
                        }
                    }

                    break;

                case TextPaintPhase.Stroke:
                    if (SvgScenePaintingService.IsValidStroke(run.StyleSource, geometryBounds))
                    {
                        var strokePaint = SvgScenePaintingService.GetStrokePaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                        if (strokePaint is not null)
                        {
                            canvas.DrawPath(run.Path, strokePaint);
                        }
                    }

                    break;

                case TextPaintPhase.Decorations:
                    DrawStretchedTextPathDecorations(run.Decorations, geometryBounds, ignoreAttributes, canvas, assetLoader, contextPaint);
                    break;
            }

            return 0f;
        });
    }

    private static void DrawStretchedTextPathDecorations(
        IReadOnlyList<StretchedTextPathDecorationRun> decorations,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        SvgSceneContextPaint? contextPaint)
    {
        for (var i = 0; i < decorations.Count; i++)
        {
            var decoration = decorations[i];
            if (!ShouldDrawDecorationKind(decoration.Kind))
            {
                continue;
            }

            var fillPaint = SvgScenePaintingService.IsValidFill(decoration.Layer.PaintSource)
                ? SvgScenePaintingService.GetFillPaint(decoration.Layer.PaintSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint)
                : null;
            var strokePaint = SvgScenePaintingService.IsValidStroke(decoration.Layer.PaintSource, geometryBounds)
                ? SvgScenePaintingService.GetStrokePaint(decoration.Layer.PaintSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint)
                : null;

            if (fillPaint is null && strokePaint is null)
            {
                continue;
            }

            DrawDecorationPath(decoration.Path, decoration.Layer.PaintSource, fillPaint, strokePaint, canvas);
        }
    }

    private static void DrawPositionedTextPathRun(
        PositionedTextPathRun run,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        bool includeFill,
        bool includeStroke,
        bool includeDecorations,
        FallbackCodepointResolver fallbackResolver,
        SvgSceneContextPaint? contextPaint)
    {
        using var commandSource = PushTextCommandSource(canvas, run.StyleSource, getElementAddressKey);
        var drawDecorations = includeDecorations && HasTextDecorationLayers(run.StyleSource);
        _ = DrawTextPaintOrder(run.StyleSource, includeFill, includeStroke, drawDecorations, phase =>
        {
            switch (phase)
            {
                case TextPaintPhase.Fill:
                    if (SvgScenePaintingService.IsValidFill(run.StyleSource))
                    {
                        var fillPaint = SvgScenePaintingService.GetFillPaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                        if (fillPaint is not null)
                        {
                            _ = DrawCodepointPlacements(run.StyleSource, run.Text, run.Placements, geometryBounds, fillPaint, canvas, assetLoader, fallbackResolver);
                        }
                    }

                    break;

                case TextPaintPhase.Stroke:
                    if (SvgScenePaintingService.IsValidStroke(run.StyleSource, geometryBounds))
                    {
                        var strokePaint = SvgScenePaintingService.GetStrokePaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                        if (strokePaint is not null)
                        {
                            _ = DrawCodepointPlacements(run.StyleSource, run.Text, run.Placements, geometryBounds, strokePaint, canvas, assetLoader, fallbackResolver);
                        }
                    }

                    break;

                case TextPaintPhase.Decorations:
                    DrawTextDecorations(
                        ResolveTextDecorationLayers(run.StyleSource),
                        run.StyleSource,
                        run.Text,
                        run.Placements,
                        geometryBounds,
                        ignoreAttributes,
                        canvas,
                        assetLoader,
                        contextPaint);
                    break;
            }

            return 0f;
        });
    }
}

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

    private static bool TryCreateLinearDecorationPath(
        float startX,
        float baselineY,
        float advance,
        SKPaint metricsPaint,
        SKFontMetrics metrics,
        SvgTextDecoration decorationKind,
        out SKPath path)
    {
        path = new SKPath();
        if (!TryGetDecorationBand(metricsPaint, metrics, decorationKind, out var topOffset, out var bottomOffset))
        {
            return false;
        }

        var top = baselineY + topOffset;
        var bottom = baselineY + bottomOffset;
        var rectTop = Math.Min(top, bottom);
        var rectBottom = Math.Max(top, bottom);
        var height = rectBottom - rectTop;
        if (advance <= 0f || height <= 0f)
        {
            return false;
        }

        path.AddRect(SKRect.Create(startX, rectTop, advance, height));
        return true;
    }

    private static bool TryCreatePositionedDecorationPath(
        PositionedCodepointPlacement placement,
        float leftOffset,
        float rightOffset,
        SKPaint metricsPaint,
        SKFontMetrics metrics,
        SvgTextDecoration decorationKind,
        out SKPath path)
    {
        path = new SKPath();
        if (!TryGetDecorationBand(metricsPaint, metrics, decorationKind, out var topOffset, out var bottomOffset))
        {
            return false;
        }

        var points = new[]
        {
            TransformDecorationPoint(placement, leftOffset, topOffset),
            TransformDecorationPoint(placement, rightOffset, topOffset),
            TransformDecorationPoint(placement, rightOffset, bottomOffset),
            TransformDecorationPoint(placement, leftOffset, bottomOffset)
        };
        path.AddPoly(points, close: true);
        return true;
    }

    private static void DrawDecorationPath(
        SKPath path,
        SvgVisualElement paintOrderSource,
        SKPaint? fillPaint,
        SKPaint? strokePaint,
        SKCanvas canvas)
    {
        _ = DrawTextPaintOrder(paintOrderSource, fillPaint is not null, strokePaint is not null, includeDecorations: false, phase =>
        {
            switch (phase)
            {
                case TextPaintPhase.Fill:
                    canvas.DrawPath(path, fillPaint!);
                    break;

                case TextPaintPhase.Stroke:
                    canvas.DrawPath(path, strokePaint!);
                    break;
            }

            return 0f;
        });
    }

    private static bool TryGetDecorationBand(
        SKPaint metricsPaint,
        SKFontMetrics metrics,
        SvgTextDecoration decorationKind,
        out float topOffset,
        out float bottomOffset)
    {
        topOffset = 0f;
        bottomOffset = 0f;

        var fallbackThickness = Math.Max(1f, metricsPaint.TextSize * 0.05f);
        switch (decorationKind)
        {
            case SvgTextDecoration.Overline:
                {
                    var thickness = GetDecorationThickness(metrics.UnderlineThickness, fallbackThickness);
                    var center = metrics.Ascent;
                    topOffset = center - (thickness * 0.5f);
                    bottomOffset = center + (thickness * 0.5f);
                    return true;
                }
            case SvgTextDecoration.LineThrough:
                {
                    var thickness = GetDecorationThickness(metrics.StrikeoutThickness, fallbackThickness);
                    var center = metrics.StrikeoutPosition.GetValueOrDefault((metrics.Ascent + metrics.Descent) * 0.35f);
                    topOffset = center - (thickness * 0.5f);
                    bottomOffset = center + (thickness * 0.5f);
                    return true;
                }
            case SvgTextDecoration.Underline:
                {
                    var thickness = GetDecorationThickness(metrics.UnderlineThickness, fallbackThickness);
                    var center = metrics.UnderlinePosition.GetValueOrDefault(Math.Max(metrics.Descent * 0.5f, metricsPaint.TextSize * 0.08f));
                    topOffset = center - (thickness * 0.5f);
                    bottomOffset = center + (thickness * 0.5f);
                    return true;
                }
            default:
                return false;
        }
    }

    private static float GetDecorationThickness(float? explicitThickness, float fallbackThickness)
    {
        var thickness = explicitThickness.GetValueOrDefault();
        return thickness > 0f ? thickness : fallbackThickness;
    }

    private static SKPaint CreateTextMetricsPaint(SvgTextBase svgTextBase, SKRect geometryBounds)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;
        return paint;
    }

    private static bool CanUseSkiaTextMetrics(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (!SvgFontTextRenderer.HasFontEntries(svgTextBase, assetLoader))
        {
            return true;
        }

        var paint = CreateTextMetricsPaint(svgTextBase, geometryBounds);
        return !SvgFontTextRenderer.TryGetLayout(svgTextBase, text, paint, assetLoader, out _);
    }

    private static bool CanUseSkiaTextMetrics(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader)
    {
        if (!SvgFontTextRenderer.HasFontEntries(svgTextBase, assetLoader))
        {
            return true;
        }

        return !SvgFontTextRenderer.TryGetLayout(svgTextBase, text, paint, assetLoader, out _);
    }

    private static IEnumerable<ISvgNode> GetContentNodes(SvgElement element)
    {
        if (element.Nodes is null || element.Nodes.Count < 1)
        {
            foreach (var child in element.Children)
            {
                if (child is ISvgNode svgNode &&
                    child is not ISvgDescriptiveElement &&
                    child is not NonSvgElement)
                {
                    yield return svgNode;
                }
            }
        }
        else
        {
            foreach (var node in element.Nodes)
            {
                if (node is NonSvgElement)
                {
                    continue;
                }

                yield return node;
            }
        }
    }

    // Owner of each content list handed out by GetContentNodeList, so that a trailing-whitespace decision can look past
    // the end of a tspan to the rest of the text element (#660 follow-up: whitespace across element boundaries).
    private static readonly ConditionalWeakTable<IReadOnlyList<ISvgNode>, SvgElement> s_contentNodeListOwners = new();

    private static IReadOnlyList<ISvgNode> GetContentNodeList(SvgElement element)
    {
        var list = GetContentNodeListCore(element);
        if (list.Count > 0 && !s_contentNodeListOwners.TryGetValue(list, out _))
        {
            try
            {
                s_contentNodeListOwners.Add(list, element);
            }
            catch (ArgumentException)
            {
                // Registered concurrently for the same list; the owner is the same element.
            }
        }

        return list;
    }

    private static IReadOnlyList<ISvgNode> GetContentNodeListCore(SvgElement element)
    {
        if (element.Nodes is { Count: > 0 } nodes)
        {
            for (var i = 0; i < nodes.Count; i++)
            {
                if (nodes[i] is NonSvgElement)
                {
                    var filteredNodes = new List<ISvgNode>(nodes.Count - 1);
                    for (var j = 0; j < nodes.Count; j++)
                    {
                        if (nodes[j] is not NonSvgElement)
                        {
                            filteredNodes.Add(nodes[j]);
                        }
                    }

                    return filteredNodes;
                }
            }

            return nodes as IReadOnlyList<ISvgNode> ?? nodes.ToList();
        }

        if (element.Children.Count == 0)
        {
            return Array.Empty<ISvgNode>();
        }

        var contentNodes = new List<ISvgNode>(element.Children.Count);
        foreach (var child in element.Children)
        {
            if (child is ISvgNode svgNode &&
                child is not ISvgDescriptiveElement &&
                child is not NonSvgElement)
            {
                contentNodes.Add(svgNode);
            }
        }

        return contentNodes;
    }

    private static IReadOnlyList<ISvgNode> ToContentNodeList(IEnumerable<ISvgNode> contentNodes)
    {
        return contentNodes as IReadOnlyList<ISvgNode> ?? contentNodes.ToList();
    }

    private static bool IsEmptyAltGlyph(SvgAltGlyph altGlyph)
    {
        var contentNodes = GetContentNodeList(altGlyph);
        for (var i = 0; i < contentNodes.Count; i++)
        {
            if (contentNodes[i] is SvgTextBase ||
                !string.IsNullOrEmpty(contentNodes[i].Content))
            {
                return false;
            }
        }

        return true;
    }

    private static bool TryDrawSequentialTextRuns(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        bool trimLeadingWhitespaceAtStart,
        SvgSceneContextPaint? contextPaint)
    {
        var hasInlineSizeLayout = HasInlineSizeLayout(svgTextBase);
        if (!hasInlineSizeLayout &&
            HasPreparedSequentialTextContainerBarriers(svgTextBase))
        {
            return false;
        }

        if (hasInlineSizeLayout &&
            TryDrawInlineSizeTextPathFragment(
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

        var preservePreLineBreaks = hasInlineSizeLayout && PreservesInlineLineBreaksInTextSubtree(svgTextBase);
        if (!TryCollectSequentialTextRuns(svgTextBase, requireAnchorContent: false, IsTextReferenceRenderingEnabled(assetLoader), trimLeadingWhitespaceAtStart, out var runs, preservePreLineBreaks))
        {
            return false;
        }

        if (TryDrawInlineSizeTextOverflowRuns(
                svgTextBase,
                runs,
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

        if (hasInlineSizeLayout &&
            HasPreparedSequentialTextContainerBarriers(svgTextBase))
        {
            return false;
        }

        if (preservePreLineBreaks &&
            !TryCollectSequentialTextRuns(svgTextBase, requireAnchorContent: false, IsTextReferenceRenderingEnabled(assetLoader), trimLeadingWhitespaceAtStart, out runs))
        {
            return false;
        }

        if (TryDrawShapedSequentialTextRuns(svgTextBase, runs, ref currentX, ref currentY, viewport, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, contextPaint))
        {
            return true;
        }

        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);
        var isVertical = IsVerticalWritingMode(svgTextBase);
        var textAlign = GetTextAnchorAlign(svgTextBase, geometryBounds);
        if (textAlign == SKTextAlign.Left)
        {
            var startAlignedX = currentX;
            var startAlignedY = currentY;
            for (var i = 0; i < runs.Count; i++)
            {
                DrawTextStringAlignedLeft(runs[i].StyleSource, runs[i].Text, ref startAlignedX, ref startAlignedY, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, contextPaint);
                ApplyInlineAdvance(runs[i].StyleSource, ref startAlignedX, ref startAlignedY, GetSequentialRunBoundaryAdvance(runs, i, geometryBounds));
            }

            currentX = startAlignedX;
            currentY = startAlignedY;
            return true;
        }

        if (!TryPrepareSequentialTextRuns(runs, geometryBounds, assetLoader, out var preparedText) ||
            preparedText is null)
        {
            return false;
        }

        var totalAdvance = preparedText.TotalAdvance;
        var inlineOrigin = isVertical
            ? GetVerticalInlineStartCoordinate(svgTextBase, currentY, totalAdvance, textAlign)
            : GetAlignedStartCoordinate(currentX, totalAdvance, textAlign);
        var drawX = isVertical ? currentX : inlineOrigin;
        var drawY = isVertical ? inlineOrigin : currentY;

        for (var i = 0; i < preparedText.Runs.Count; i++)
        {
            var preparedRun = preparedText.Runs[i];
            DrawTextStringAlignedLeft(preparedRun.StyleSource, preparedRun.Text, ref drawX, ref drawY, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, contextPaint);
            ApplyInlineAdvance(preparedRun.StyleSource, ref drawX, ref drawY, GetPreparedSequentialRunBoundaryAdvance(preparedText.Runs, i, geometryBounds));
        }

        currentX = drawX;
        currentY = drawY;

        return true;
    }

    private static bool TryMeasureSequentialTextRuns(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds,
        bool trimLeadingWhitespaceAtStart)
    {
        var hasInlineSizeLayout = HasInlineSizeLayout(svgTextBase);
        if (!hasInlineSizeLayout &&
            HasPreparedSequentialTextContainerBarriers(svgTextBase))
        {
            return false;
        }

        if (hasInlineSizeLayout &&
            TryMeasureInlineSizeTextPathFragment(
                svgTextBase,
                ref currentX,
                ref currentY,
                viewport,
                assetLoader,
                ref bounds))
        {
            return true;
        }

        var preservePreLineBreaks = hasInlineSizeLayout && PreservesInlineLineBreaksInTextSubtree(svgTextBase);
        if (!TryCollectSequentialTextRuns(svgTextBase, requireAnchorContent: false, IsTextReferenceRenderingEnabled(assetLoader), trimLeadingWhitespaceAtStart, out var runs, preservePreLineBreaks))
        {
            return false;
        }

        if (TryMeasureInlineSizeTextOverflowRuns(svgTextBase, runs, ref currentX, ref currentY, viewport, assetLoader, ref bounds))
        {
            return true;
        }

        if (hasInlineSizeLayout &&
            HasPreparedSequentialTextContainerBarriers(svgTextBase))
        {
            return false;
        }

        if (preservePreLineBreaks &&
            !TryCollectSequentialTextRuns(svgTextBase, requireAnchorContent: false, IsTextReferenceRenderingEnabled(assetLoader), trimLeadingWhitespaceAtStart, out runs))
        {
            return false;
        }

        if (TryMeasureShapedSequentialTextRuns(svgTextBase, runs, ref currentX, ref currentY, viewport, assetLoader, ref bounds))
        {
            return true;
        }

        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);
        var isVertical = IsVerticalWritingMode(svgTextBase);
        var textAlign = GetTextAnchorAlign(svgTextBase, viewport);
        if (!hasInlineSizeLayout &&
            !isVertical &&
            textAlign == SKTextAlign.Left &&
            CanMeasureSequentialTextRunsDirectly(runs))
        {
            var startAlignedX = currentX;
            var startAlignedY = currentY;
            for (var i = 0; i < runs.Count; i++)
            {
                var run = runs[i];
                var runBounds = MeasureTextStringBoundsAlignedLeft(run.StyleSource, run.Text, startAlignedX, startAlignedY, viewport, assetLoader, rotations: null, out var advance);
                UnionBounds(ref bounds, runBounds);
                ApplyInlineAdvance(run.StyleSource, ref startAlignedX, ref startAlignedY, advance + GetSequentialRunBoundaryAdvance(runs, i, viewport));
            }

            currentX = startAlignedX;
            currentY = startAlignedY;
            return true;
        }

        if (!TryPrepareSequentialTextRuns(runs, viewport, assetLoader, out var preparedText) ||
            preparedText is null)
        {
            return false;
        }

        if (textAlign == SKTextAlign.Left)
        {
            var startAlignedX = currentX;
            var startAlignedY = currentY;
            for (var i = 0; i < preparedText.Runs.Count; i++)
            {
                var preparedRun = preparedText.Runs[i];
                var runBounds = MeasureTextStringBoundsAlignedLeft(preparedRun.StyleSource, preparedRun.Text, startAlignedX, startAlignedY, viewport, assetLoader, rotations: null, out _);
                UnionBounds(ref bounds, runBounds);
                ApplyInlineAdvance(preparedRun.StyleSource, ref startAlignedX, ref startAlignedY, preparedRun.Advance);
            }

            currentX = startAlignedX;
            currentY = startAlignedY;
            return true;
        }

        var totalAdvance = preparedText.TotalAdvance;
        var inlineOrigin = isVertical
            ? GetVerticalInlineStartCoordinate(svgTextBase, currentY, totalAdvance, textAlign)
            : GetAlignedStartCoordinate(currentX, totalAdvance, textAlign);
        var drawX = isVertical ? currentX : inlineOrigin;
        var drawY = isVertical ? inlineOrigin : currentY;

        for (var i = 0; i < preparedText.Runs.Count; i++)
        {
            var preparedRun = preparedText.Runs[i];
            var runBounds = MeasureTextStringBoundsAlignedLeft(preparedRun.StyleSource, preparedRun.Text, drawX, drawY, viewport, assetLoader, rotations: null, out _);
            UnionBounds(ref bounds, runBounds);
            ApplyInlineAdvance(preparedRun.StyleSource, ref drawX, ref drawY, preparedRun.Advance);
        }

        currentX = drawX;
        currentY = drawY;

        return true;
    }

    private static bool CanMeasureSequentialTextRunsDirectly(
        IReadOnlyList<SequentialTextRun> runs)
    {
        if (runs.Count == 0)
        {
            return false;
        }

        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            if (IsVerticalWritingMode(run.StyleSource) ||
                HasPerGlyphLayoutAdjustments(run.StyleSource, run.Text) ||
                !IsSimpleAsciiSequentialCompileText(run.Text))
            {
                return false;
            }
        }

        return true;
    }
}

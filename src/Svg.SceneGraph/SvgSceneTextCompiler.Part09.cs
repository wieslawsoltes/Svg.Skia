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

    private static bool HasRenderableTextContentAfter(IReadOnlyList<ISvgNode> contentNodes, int index)
    {
        for (var i = index + 1; i < contentNodes.Count; i++)
        {
            if (contentNodes[i] is SvgTextBase textBase)
            {
                if (CanRenderTextSubtree(textBase) && CountRenderedTextCodepoints(textBase, StartsPositionedTextChunk(textBase)) > 0)
                {
                    return true;
                }

                continue;
            }

            if (!string.IsNullOrWhiteSpace(contentNodes[i].Content))
            {
                return true;
            }
        }

        return false;
    }

    private static bool ShouldSuppressInlineTextReferenceContent(IReadOnlyList<ISvgNode> contentNodes, int index)
    {
        return contentNodes[index] is SvgTextRef svgTextRef &&
               HasInlineTextReferenceFallbackContent(svgTextRef) &&
               HasRenderableTextContentBefore(contentNodes, index) &&
               HasRenderableTextContentAfter(contentNodes, index);
    }

    private static bool HasInlineTextReferenceFallbackContent(SvgTextRef svgTextRef)
    {
        foreach (var node in GetContentNodes(svgTextRef))
        {
            if (node is SvgElement)
            {
                return true;
            }

            if (!string.IsNullOrWhiteSpace(node.Content))
            {
                return true;
            }
        }

        return false;
    }

    private static bool ShouldAbortFollowingContentAfterFailedTextPath(IReadOnlyList<ISvgNode> contentNodes, int index)
    {
        return HasRenderableTextContentAfter(contentNodes, index);
    }

    private static bool HasRenderableTextBaseSibling(IReadOnlyList<ISvgNode> contentNodes, int index, int step)
    {
        for (var i = index + step; i >= 0 && i < contentNodes.Count; i += step)
        {
            if (contentNodes[i] is SvgTextBase textBase)
            {
                return CanRenderTextSubtree(textBase);
            }

            if (!string.IsNullOrWhiteSpace(contentNodes[i].Content))
            {
                return false;
            }
        }

        return false;
    }

    private static void DrawTextString(
        SvgTextBase svgTextBase,
        string text,
        ref float x,
        ref float y,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        Func<SvgElement?, string?>? getElementAddressKey,
        float[]? rotations,
        SvgSceneContextPaint? contextPaint)
    {
        using var commandSource = PushTextCommandSource(canvas, svgTextBase, getElementAddressKey);
        var drawX = x;
        var drawY = y;
        var paintedGlyphs = false;
        var advance = DrawTextPaintOrder(svgTextBase, includeFill: true, includeStroke: true, includeDecorations: true, phase =>
        {
            switch (phase)
            {
                case TextPaintPhase.Fill:
                    if (SvgScenePaintingService.IsValidFill(svgTextBase))
                    {
                        var fillPaint = SvgScenePaintingService.GetFillPaint(svgTextBase, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                        if (fillPaint is not null)
                        {
                            paintedGlyphs = true;
                            return DrawTextRuns(svgTextBase, text, drawX, drawY, geometryBounds, fillPaint, canvas, assetLoader, rotations);
                        }
                    }

                    break;

                case TextPaintPhase.Stroke:
                    if (SvgScenePaintingService.IsValidStroke(svgTextBase, geometryBounds))
                    {
                        var strokePaint = SvgScenePaintingService.GetStrokePaint(svgTextBase, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                        if (strokePaint is not null)
                        {
                            paintedGlyphs = true;
                            return DrawTextRuns(svgTextBase, text, drawX, drawY, geometryBounds, strokePaint, canvas, assetLoader, rotations);
                        }
                    }

                    break;

                case TextPaintPhase.Decorations:
                    DrawResolvedTextDecorations(svgTextBase, text, drawX, drawY, geometryBounds, ignoreAttributes, canvas, assetLoader, rotations, forceLeftAlign: false, contextPaint);
                    break;
            }

            return 0f;
        });
        if (!paintedGlyphs)
        {
            // SVG 1.1 §10.5: glyphs without a usable fill or stroke still advance the text position.
            _ = MeasureTextStringBounds(svgTextBase, text, x, y, geometryBounds, assetLoader, rotations, out advance);
        }

        ApplyInlineAdvance(svgTextBase, ref x, ref y, advance);
    }

    private static void AppendTextStringPath(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        SKPath path,
        float[]? rotations)
    {
        AppendTextRunsPath(svgTextBase, text, anchorX, anchorY, geometryBounds, assetLoader, path, forceLeftAlign: false, rotations);
    }

    private static void AppendTextStringPathAlignedLeft(
        SvgTextBase svgTextBase,
        string text,
        ref float x,
        ref float y,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        SKPath path,
        float[]? rotations = null)
    {
        var advance = AppendTextRunsPath(svgTextBase, text, x, y, geometryBounds, assetLoader, path, forceLeftAlign: true, rotations);
        ApplyInlineAdvance(svgTextBase, ref x, ref y, advance);
    }

    private static float AppendTextRunsPath(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        SKPath targetPath,
        bool forceLeftAlign,
        float[]? rotations)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        var textAlign = forceLeftAlign ? SKTextAlign.Left : paint.TextAlign;

        if (TryGetUniformRunRotation(svgTextBase, text, rotations, out var uniformRotation))
        {
            var rotatedPath = new SKPath();
            var rotatedAdvance = AppendTextRunsPath(svgTextBase, text, anchorX, anchorY, geometryBounds, assetLoader, rotatedPath, forceLeftAlign, Array.Empty<float>());
            RotatePath(rotatedPath, new SKPoint(anchorX, anchorY), uniformRotation);
            AppendPathCommands(targetPath, rotatedPath);
            return rotatedAdvance;
        }

        var isVertical = IsVerticalWritingMode(svgTextBase);
        if (isVertical &&
            TryCreateVerticalTextRunPlacements(svgTextBase, text, anchorX, anchorY, geometryBounds, textAlign, assetLoader, rotations, out var verticalPlacements, out var verticalAdvance))
        {
            _ = AppendVerticalTextRunPlacementsPath(svgTextBase, verticalPlacements, geometryBounds, assetLoader, targetPath);
            return verticalAdvance;
        }

        if ((isVertical || HasPerGlyphLayoutAdjustments(svgTextBase, text)) &&
            TryCreateAlignedCodepointPlacements(
                svgTextBase,
                text,
                anchorX,
                anchorY,
                geometryBounds,
                textAlign,
                assetLoader,
                rotations,
                out var placements,
                out var totalAdvance))
        {
            AppendCodepointPlacementsPath(svgTextBase, text, placements, geometryBounds, assetLoader, targetPath);
            return totalAdvance;
        }

        var currentX = anchorX;
        SvgFontTextRenderer.SvgFontLayout? svgFontLayout = null;
        if (SvgFontTextRenderer.TryGetLayout(svgTextBase, text, paint, assetLoader, out var candidateLayout))
        {
            svgFontLayout = candidateLayout;
        }

        if (!forceLeftAlign)
        {
            var naturalTotalAdvance = 0f;
            if (svgFontLayout is not null)
            {
                naturalTotalAdvance = EnsureWhitespaceAdvance(text, paint, assetLoader, svgFontLayout.Advance);
            }
            else
            {
                var typefaceSpans = assetLoader.FindTypefaces(text, paint);
                if (typefaceSpans.Count > 0)
                {
                    for (var i = 0; i < typefaceSpans.Count; i++)
                    {
                        naturalTotalAdvance += typefaceSpans[i].Advance;
                    }
                }
                else
                {
                    var bounds = new SKRect();
                    naturalTotalAdvance = assetLoader.MeasureText(text, paint, ref bounds);
                }

                naturalTotalAdvance = EnsureWhitespaceAdvance(text, paint, assetLoader, naturalTotalAdvance);
            }

            if (paint.TextAlign == SKTextAlign.Center)
            {
                currentX -= naturalTotalAdvance * 0.5f;
            }
            else if (paint.TextAlign == SKTextAlign.Right)
            {
                currentX -= naturalTotalAdvance;
            }
        }

        paint.TextAlign = SKTextAlign.Left;
        var isRightToLeft = IsRightToLeft(svgTextBase);
        if (svgFontLayout is not null)
        {
            svgFontLayout.AppendPath(targetPath, currentX, anchorY);
            return svgFontLayout.Advance;
        }

        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        var advance = 0f;
        var spans = assetLoader.FindTypefaces(fallbackText, paint);
        if (spans.Count == 0)
        {
            AppendPathCommands(targetPath, assetLoader.GetTextPath(fallbackText, paint, currentX, anchorY));
            var bounds = new SKRect();
            return assetLoader.MeasureText(fallbackText, paint, ref bounds);
        }

        var startIndex = isRightToLeft ? spans.Count - 1 : 0;
        var endIndex = isRightToLeft ? -1 : spans.Count;
        var step = isRightToLeft ? -1 : 1;
        for (var i = startIndex; i != endIndex; i += step)
        {
            var span = spans[i];
            var localPaint = paint.Clone();
            localPaint.Typeface = span.Typeface;
            AppendPathCommands(targetPath, assetLoader.GetTextPath(span.Text, localPaint, currentX, anchorY));
            currentX += span.Advance;
            advance += span.Advance;
        }

        return advance;
    }

    private static void AppendPositionedTextStringPath(
        SvgTextBase svgTextBase,
        string text,
        SKPoint[] points,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        SKPath path,
        float[]? rotations)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;

        var pointIndex = 0;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var point = points[pointIndex];
            var rotation = GetRotationDegrees(rotations, pointIndex);
            pointIndex++;
            var localPaint = paint.Clone();
            if (SvgFontTextRenderer.TryGetLayout(svgTextBase, codepoint, localPaint, assetLoader, out var svgFontLayout) &&
                svgFontLayout is not null)
            {
                AppendPositionedLayoutPath(path, svgFontLayout, point, rotation);
                continue;
            }

            var fallbackCodepoint = GetBrowserCompatibleFallbackText(svgTextBase, codepoint, assetLoader);
            var typefaceSpans = assetLoader.FindTypefaces(fallbackCodepoint, localPaint);
            if (typefaceSpans.Count > 0)
            {
                localPaint.Typeface = typefaceSpans[0].Typeface;
            }

            AppendPositionedTextPath(path, fallbackCodepoint, point, rotation, localPaint, assetLoader);
        }
    }

    private static float DrawTextRuns(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect geometryBounds,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        float[]? rotations)
    {
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);

        var textAlign = paint.TextAlign;
        if (TryDrawRotatedShapedGlyphRun(svgTextBase, text, anchorX, anchorY, geometryBounds, textAlign, paint, canvas, assetLoader, rotations, out var rotatedShapedAdvance))
        {
            return rotatedShapedAdvance;
        }

        var isVertical = IsVerticalWritingMode(svgTextBase);
        if (isVertical &&
            TryCreateVerticalTextRunPlacements(svgTextBase, text, anchorX, anchorY, geometryBounds, textAlign, assetLoader, rotations, out var verticalPlacements, out var verticalAdvance))
        {
            _ = DrawVerticalTextRunPlacements(svgTextBase, verticalPlacements, geometryBounds, paint, canvas, assetLoader);
            return verticalAdvance;
        }

        if (TryCreateMixedScriptSpacingRunLayout(svgTextBase, text, geometryBounds, paint, assetLoader, out var mixedLayout) &&
            mixedLayout is not null)
        {
            var mixedStartX = GetAlignedStartX(anchorX, mixedLayout.TotalAdvance, textAlign);
            DrawMixedScriptSpacingRun(svgTextBase, mixedLayout, mixedStartX, anchorY, geometryBounds, paint, canvas, assetLoader);
            return mixedLayout.TotalAdvance;
        }

        if (TryDrawSimpleScaledTextLengthRun(svgTextBase, text, anchorX, anchorY, geometryBounds, textAlign, paint, canvas, assetLoader, rotations, out var scaledTextLengthAdvance))
        {
            return scaledTextLengthAdvance;
        }

        if ((isVertical || HasPerGlyphLayoutAdjustments(svgTextBase, text)) &&
            TryCreateAlignedCodepointPlacements(svgTextBase, text, anchorX, anchorY, geometryBounds, textAlign, assetLoader, rotations, out var placements, out var totalAdvance))
        {
            if (!TryDrawPositionedTextBlob(svgTextBase, text, placements, geometryBounds, paint, canvas, assetLoader))
            {
                _ = DrawCodepointPlacements(svgTextBase, text, placements, geometryBounds, paint, canvas, assetLoader);
            }

            return totalAdvance;
        }

        if (SvgFontTextRenderer.TryGetLayout(svgTextBase, text, paint, assetLoader, out var svgFontLayout) && svgFontLayout is not null)
        {
            var svgAdvance = EnsureWhitespaceAdvance(text, paint, assetLoader, svgFontLayout.Advance);
            var alignedStartX = GetAlignedStartX(anchorX, svgAdvance, textAlign);

            paint.TextAlign = SKTextAlign.Left;
            svgFontLayout.Draw(canvas, paint, alignedStartX, anchorY);
            return svgAdvance;
        }

        if (RequiresSyntheticSmallCaps(svgTextBase, text))
        {
            var smallCapsAdvance = DrawSyntheticSmallCapsRuns(svgTextBase, text, anchorX, anchorY, textAlign, paint, canvas, assetLoader);
            return smallCapsAdvance;
        }

        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (TryCreateBrowserCompatibleFullRunPaint(svgTextBase, fallbackText, paint, assetLoader, out var fullRunPaint, out var shapedText))
        {
            fullRunPaint.TextAlign = SKTextAlign.Left;
            if (TryCreateBrowserBidiShapedGlyphRun(svgTextBase, fallbackText, fullRunPaint, assetLoader, out var bidiShapedRun, out var bidiShapedAdvance))
            {
                var shapedRunStartX = GetAlignedStartX(anchorX, bidiShapedAdvance, textAlign);
                DrawShapedGlyphRun(bidiShapedRun, shapedRunStartX, anchorY, fullRunPaint, canvas);
                return bidiShapedAdvance;
            }

            var fullRunMeasureBounds = new SKRect();
            var fullRunAdvance = EnsureWhitespaceAdvance(
                fallbackText,
                fullRunPaint,
                assetLoader,
                assetLoader.MeasureText(shapedText, fullRunPaint, ref fullRunMeasureBounds));

            if (TryCreateBrowserShapedGlyphRun(svgTextBase, fallbackText, fullRunPaint, assetLoader, out var shapedRun, out var shapedAdvance))
            {
                var shapedRunStartX = GetAlignedStartX(anchorX, shapedAdvance, textAlign);
                DrawShapedGlyphRun(shapedRun, shapedRunStartX, anchorY, fullRunPaint, canvas);
                return shapedAdvance;
            }

            var fullRunStartX = GetAlignedStartX(anchorX, fullRunAdvance, textAlign);
            canvas.DrawText(shapedText, fullRunStartX, anchorY, fullRunPaint);
            return fullRunAdvance;
        }

        var usesVisualSpanText = TryGetBrowserCompatibleVisualText(svgTextBase, fallbackText, out var visualText);
        var spanText = usesVisualSpanText
            ? visualText
            : fallbackText;
        var typefaceSpans = assetLoader.FindTypefaces(spanText, paint);
        var naturalTotalAdvance = 0f;
        if (typefaceSpans.Count == 0)
        {
            var scratchBounds = new SKRect();
            naturalTotalAdvance = assetLoader.MeasureText(spanText, paint, ref scratchBounds);
        }
        else
        {
            foreach (var span in typefaceSpans)
            {
                naturalTotalAdvance += span.Advance;
            }
        }

        naturalTotalAdvance = EnsureWhitespaceAdvance(fallbackText, paint, assetLoader, naturalTotalAdvance);

        var currentX = GetAlignedStartX(anchorX, naturalTotalAdvance, textAlign);
        var startX = currentX;

        paint.TextAlign = SKTextAlign.Left;
        if (typefaceSpans.Count == 1)
        {
            var typefaceSpan = typefaceSpans[0];
            paint.Typeface = typefaceSpan.Typeface;
            if (TryCreateBrowserShapedGlyphRun(svgTextBase, spanText, paint, assetLoader, out var shapedRun, out var shapedAdvance))
            {
                DrawShapedGlyphRun(shapedRun, GetAlignedStartX(anchorX, shapedAdvance, textAlign), anchorY, paint, canvas);
                return shapedAdvance;
            }

            var runPaint = paint.Clone();
            canvas.DrawText(typefaceSpan.Text, currentX, anchorY, runPaint);
            return naturalTotalAdvance;
        }

        if (typefaceSpans.Count == 0)
        {
            canvas.DrawText(spanText, currentX, anchorY, paint);
            return naturalTotalAdvance;
        }

        var isRightToLeft = !usesVisualSpanText && IsRightToLeft(svgTextBase);
        var startIndex = isRightToLeft ? typefaceSpans.Count - 1 : 0;
        var endIndex = isRightToLeft ? -1 : typefaceSpans.Count;
        var step = isRightToLeft ? -1 : 1;
        for (var i = startIndex; i != endIndex; i += step)
        {
            var typefaceSpan = typefaceSpans[i];
            paint.Typeface = typefaceSpan.Typeface;
            canvas.DrawText(typefaceSpan.Text, currentX, anchorY, paint);
            currentX += typefaceSpan.Advance;
            if (i + step != endIndex)
            {
                paint = paint.Clone();
            }
        }

        return naturalTotalAdvance;
    }

    private static bool IsRightToLeft(SvgTextBase svgTextBase)
    {
        return SvgTextBidiResolver.IsRightToLeft(svgTextBase);
    }

    private static bool IsVerticalWritingMode(SvgTextBase svgTextBase)
    {
        return PaintingService.IsVerticalWritingMode(svgTextBase);
    }

    private static int GetInlineAdvanceDirection(SvgTextBase svgTextBase)
    {
        return UsesVerticalRightToLeftInlineDirection(svgTextBase) ? -1 : 1;
    }

    private static SKTextAlign GetLogicalStartTextAlign(SvgTextBase svgTextBase)
    {
        return UsesVerticalRightToLeftInlineDirection(svgTextBase)
            ? SKTextAlign.Right
            : SKTextAlign.Left;
    }

    private static bool UsesVerticalRightToLeftInlineDirection(SvgTextBase svgTextBase)
    {
        if (!IsVerticalWritingMode(svgTextBase) || !IsRightToLeft(svgTextBase))
        {
            return false;
        }

        var writingMode = GetInheritedTextAttribute(svgTextBase, "writing-mode")?.Trim();
        return writingMode is not null &&
               (writingMode.Equals("vertical-rl", StringComparison.OrdinalIgnoreCase) ||
                writingMode.Equals("vertical-lr", StringComparison.OrdinalIgnoreCase));
    }

    private static bool UsesCssVerticalWritingMode(SvgTextBase svgTextBase)
    {
        var writingMode = GetInheritedTextAttribute(svgTextBase, "writing-mode")?.Trim();
        return writingMode is not null &&
               (writingMode.Equals("vertical-rl", StringComparison.OrdinalIgnoreCase) ||
                writingMode.Equals("vertical-lr", StringComparison.OrdinalIgnoreCase));
    }

    private static SvgDominantBaseline GetDefaultDominantBaseline(SvgTextBase svgTextBase)
    {
        return UsesCssVerticalWritingMode(svgTextBase) ? SvgDominantBaseline.Central : SvgDominantBaseline.Alphabetic;
    }

    private static void ApplyInlineAdvance(SvgTextBase svgTextBase, ref float currentX, ref float currentY, float advance)
    {
        if (IsVerticalWritingMode(svgTextBase))
        {
            currentY += advance * GetInlineAdvanceDirection(svgTextBase);
        }
        else
        {
            currentX += advance;
        }
    }

    private static void MoveToAfterPositionedRun(SvgTextBase svgTextBase, SKPoint lastPoint, float advance, out float currentX, out float currentY)
    {
        currentX = lastPoint.X;
        currentY = lastPoint.Y;
        ApplyInlineAdvance(svgTextBase, ref currentX, ref currentY, advance);
    }

    private static SKPoint GetBaselineShiftVector(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader)
    {
        var baselineShift = GetBaselineOffset(svgTextBase, viewport, assetLoader);
        return IsVerticalWritingMode(svgTextBase)
            ? new SKPoint(-baselineShift, 0f)
            : new SKPoint(0f, baselineShift);
    }

    private static float GetCodepointRotationDegrees(SvgTextBase svgTextBase, string codepoint, float[]? rotations, int index)
    {
        var rotation = GetRotationDegrees(rotations, index);
        if (!IsVerticalWritingMode(svgTextBase))
        {
            return rotation;
        }

        return rotation + GetVerticalGlyphRotationDegrees(svgTextBase, codepoint);
    }
}

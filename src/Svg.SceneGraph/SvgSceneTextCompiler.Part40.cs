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

    private static float MeasureNaturalTextAdvanceHorizontalUncached(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader)
    {
        if (SvgFontTextRenderer.TryGetLayout(svgTextBase, text, paint, assetLoader, out var svgFontLayout) &&
            svgFontLayout is not null)
        {
            return EnsureWhitespaceAdvance(text, paint, assetLoader, svgFontLayout.Advance);
        }

        if (RequiresSyntheticSmallCaps(svgTextBase, text))
        {
            return MeasureSyntheticSmallCapsAdvance(svgTextBase, text, paint, assetLoader);
        }

        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (TryCreateBrowserCompatibleFullRunPaint(svgTextBase, fallbackText, paint, assetLoader, out var fullRunPaint, out var shapedText))
        {
            var fullRunMeasureBounds = new SKRect();
            return EnsureWhitespaceAdvance(
                fallbackText,
                fullRunPaint,
                assetLoader,
                assetLoader.MeasureText(shapedText, fullRunPaint, ref fullRunMeasureBounds));
        }

        var spans = assetLoader.FindTypefaces(fallbackText, paint);
        if (spans.Count > 0)
        {
            var totalAdvance = 0f;
            for (var i = 0; i < spans.Count; i++)
            {
                totalAdvance += spans[i].Advance;
            }

            return EnsureWhitespaceAdvance(fallbackText, paint, assetLoader, totalAdvance);
        }

        var bounds = new SKRect();
        return EnsureWhitespaceAdvance(fallbackText, paint, assetLoader, assetLoader.MeasureText(fallbackText, paint, ref bounds));
    }

    private static float ApplyTextAnchor(SvgTextBase svgTextBase, float anchorCoordinate, SKRect geometryBounds, float totalAdvance)
    {
        return GetAlignedStartCoordinate(anchorCoordinate, totalAdvance, GetTextAnchorAlign(svgTextBase, geometryBounds));
    }

    private static float ApplyTextPathSideOffset(SvgTextPath svgTextPath, float hOffset, float pathLength, float totalAdvance)
    {
        if (svgTextPath.Side != SvgTextPathSide.Right || pathLength <= 0f)
        {
            return hOffset;
        }

        return pathLength - hOffset - totalAdvance;
    }

    private static SKTextAlign GetTextAnchorAlign(SvgTextBase svgTextBase, SKRect geometryBounds)
    {
        if (IsVerticalWritingMode(svgTextBase))
        {
            var isRightToLeft = IsRightToLeft(svgTextBase);
            return svgTextBase.TextAnchor switch
            {
                SvgTextAnchor.Middle => SKTextAlign.Center,
                SvgTextAnchor.End => isRightToLeft ? SKTextAlign.Left : SKTextAlign.Right,
                _ => isRightToLeft ? SKTextAlign.Right : SKTextAlign.Left
            };
        }

        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        return paint.TextAlign;
    }

    private static bool TryCreateBrowserCompatibleFullRunPaint(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out SKPaint runPaint,
        out string shapedText)
    {
        runPaint = paint.Clone();
        shapedText = text;

        if (string.IsNullOrEmpty(text) ||
            assetLoader is not ISvgTextRunTypefaceResolver resolver ||
            !ShouldUseBrowserCompatibleRunTypeface(svgTextBase, text))
        {
            return false;
        }

        var runTypeface = resolver.FindRunTypeface(text, runPaint);
        if (runTypeface is null)
        {
            return false;
        }

        runPaint.Typeface = runTypeface;
        shapedText = ApplyBrowserCompatibleBidiControls(svgTextBase, text);
        return !string.IsNullOrEmpty(shapedText);
    }

    private static bool ShouldUseBrowserCompatibleRunTypeface(SvgTextBase svgTextBase, string text)
    {
        if (string.IsNullOrEmpty(text))
        {
            return false;
        }

        return SvgTextBidiResolver.ResolveDirection(svgTextBase) == SvgTextDirection.RightToLeft ||
               SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase) != SvgUnicodeBidiMode.Normal ||
               ContainsBrowserCompatibleRunCodepoint(text);
    }

    private static void DrawTextStringAlignedLeft(
        SvgTextBase svgTextBase,
        string text,
        ref float x,
        ref float y,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint,
        float[]? rotations = null)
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
                            return DrawTextRunsAlignedLeft(svgTextBase, text, drawX, drawY, geometryBounds, fillPaint, canvas, assetLoader, rotations);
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
                            return DrawTextRunsAlignedLeft(svgTextBase, text, drawX, drawY, geometryBounds, strokePaint, canvas, assetLoader, rotations);
                        }
                    }

                    break;

                case TextPaintPhase.Decorations:
                    DrawResolvedTextDecorations(svgTextBase, text, drawX, drawY, geometryBounds, ignoreAttributes, canvas, assetLoader, rotations, forceLeftAlign: true, contextPaint);
                    break;
            }

            return 0f;
        });
        if (!paintedGlyphs)
        {
            // SVG 1.1 §10.5: glyphs without a usable fill or stroke still advance the text position.
            _ = MeasureTextStringBoundsAlignedLeft(svgTextBase, text, x, y, geometryBounds, assetLoader, rotations, out advance);
        }

        ApplyInlineAdvance(svgTextBase, ref x, ref y, advance);
    }

    private static float DrawTextRunsAlignedLeft(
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
        paint.TextAlign = SKTextAlign.Left;

        var inlineStartAlign = GetLogicalStartTextAlign(svgTextBase);
        var isVertical = IsVerticalWritingMode(svgTextBase);
        if (isVertical &&
            TryCreateVerticalTextRunPlacements(svgTextBase, text, anchorX, anchorY, geometryBounds, inlineStartAlign, assetLoader, rotations, out var verticalPlacements, out var verticalAdvance))
        {
            _ = DrawVerticalTextRunPlacements(svgTextBase, verticalPlacements, geometryBounds, paint, canvas, assetLoader);
            return verticalAdvance;
        }

        if (CanNeedMixedScriptSpacingRunLayout(svgTextBase, text, assetLoader) &&
            TryCreateMixedScriptSpacingRunLayout(svgTextBase, text, geometryBounds, paint, assetLoader, out var mixedLayout) &&
            mixedLayout is not null)
        {
            DrawMixedScriptSpacingRun(svgTextBase, mixedLayout, anchorX, anchorY, geometryBounds, paint, canvas, assetLoader);
            return mixedLayout.TotalAdvance;
        }

        if (TryDrawSimpleScaledTextLengthRun(svgTextBase, text, anchorX, anchorY, geometryBounds, inlineStartAlign, paint, canvas, assetLoader, rotations, out var scaledTextLengthAdvance))
        {
            return scaledTextLengthAdvance;
        }

        if ((isVertical || HasPerGlyphLayoutAdjustments(svgTextBase, text)) &&
            TryCreateAlignedCodepointPlacements(svgTextBase, text, anchorX, anchorY, geometryBounds, inlineStartAlign, assetLoader, rotations, out var placements, out var totalAdvance))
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
            svgFontLayout.Draw(canvas, paint, anchorX, anchorY);
            return svgAdvance;
        }

        if (RequiresSyntheticSmallCaps(svgTextBase, text))
        {
            var smallCapsAdvance = DrawSyntheticSmallCapsRuns(svgTextBase, text, anchorX, anchorY, SKTextAlign.Left, paint, canvas, assetLoader);
            return smallCapsAdvance;
        }

        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (TryCreateBrowserCompatibleFullRunPaint(svgTextBase, fallbackText, paint, assetLoader, out var fullRunPaint, out var shapedText))
        {
            if (TryCreateBrowserBidiShapedGlyphRun(svgTextBase, fallbackText, fullRunPaint, assetLoader, out var bidiShapedRun, out var bidiShapedAdvance))
            {
                DrawShapedGlyphRun(bidiShapedRun, anchorX, anchorY, fullRunPaint, canvas);
                return bidiShapedAdvance;
            }

            var fullRunMeasureBounds = new SKRect();
            var measuredAdvance = EnsureWhitespaceAdvance(
                fallbackText,
                fullRunPaint,
                assetLoader,
                assetLoader.MeasureText(shapedText, fullRunPaint, ref fullRunMeasureBounds));

            if (TryCreateBrowserShapedGlyphRun(svgTextBase, fallbackText, fullRunPaint, assetLoader, out var shapedRun, out var shapedAdvance))
            {
                DrawShapedGlyphRun(shapedRun, anchorX, anchorY, fullRunPaint, canvas);
                return shapedAdvance;
            }

            canvas.DrawText(shapedText, anchorX, anchorY, fullRunPaint);
            return measuredAdvance;
        }

        var spanText = TryGetBrowserCompatibleVisualText(svgTextBase, fallbackText, out var visualText)
            ? visualText
            : fallbackText;
        var typefaceSpans = assetLoader.FindTypefaces(spanText, paint);
        if (typefaceSpans.Count == 0)
        {
            var scratchBounds = new SKRect();
            var measuredAdvance = EnsureWhitespaceAdvance(spanText, paint, assetLoader, assetLoader.MeasureText(spanText, paint, ref scratchBounds));
            canvas.DrawText(spanText, anchorX, anchorY, paint);
            return measuredAdvance;
        }

        if (typefaceSpans.Count == 1)
        {
            var typefaceSpan = typefaceSpans[0];
            paint.Typeface = typefaceSpan.Typeface;
            if (TryCreateBrowserShapedGlyphRun(svgTextBase, spanText, paint, assetLoader, out var shapedRun, out var shapedAdvance))
            {
                DrawShapedGlyphRun(shapedRun, anchorX, anchorY, paint, canvas);
                return shapedAdvance;
            }

            var runPaint = paint.Clone();
            canvas.DrawText(typefaceSpan.Text, anchorX, anchorY, runPaint);
            return EnsureWhitespaceAdvance(spanText, paint, assetLoader, typefaceSpan.Advance);
        }

        var currentX = anchorX;
        var naturalTotalAdvance = 0f;
        for (var i = 0; i < typefaceSpans.Count; i++)
        {
            var typefaceSpan = typefaceSpans[i];
            paint.Typeface = typefaceSpan.Typeface;
            canvas.DrawText(typefaceSpan.Text, currentX, anchorY, paint);
            currentX += typefaceSpan.Advance;
            naturalTotalAdvance += typefaceSpan.Advance;
            if (i + 1 < typefaceSpans.Count)
            {
                paint = paint.Clone();
            }
        }

        naturalTotalAdvance = EnsureWhitespaceAdvance(spanText, paint, assetLoader, naturalTotalAdvance);
        return naturalTotalAdvance;
    }

    private static SKRect MeasureTextStringBoundsAlignedLeft(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        float[]? rotations,
        out float advance)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, viewport, paint);
        paint.TextAlign = SKTextAlign.Left;

        var inlineStartAlign = GetLogicalStartTextAlign(svgTextBase);
        var isVertical = IsVerticalWritingMode(svgTextBase);
        if (isVertical &&
            TryCreateVerticalTextRunPlacements(svgTextBase, text, anchorX, anchorY, viewport, inlineStartAlign, assetLoader, rotations, out var verticalPlacements, out var verticalAdvance))
        {
            advance = verticalAdvance;
            return MeasureVerticalTextRunPlacementsBounds(svgTextBase, verticalPlacements, viewport, assetLoader, out _);
        }

        if ((isVertical || HasPerGlyphLayoutAdjustments(svgTextBase, text)) &&
            TryCreateAlignedCodepointPlacements(svgTextBase, text, anchorX, anchorY, viewport, inlineStartAlign, assetLoader, rotations, out var placements, out var totalAdvance))
        {
            advance = totalAdvance;
            return MeasureCodepointPlacementBounds(svgTextBase, text, placements, viewport, assetLoader, out _);
        }

        if (SvgFontTextRenderer.TryGetLayout(svgTextBase, text, paint, assetLoader, out var svgFontLayout) && svgFontLayout is not null)
        {
            advance = EnsureWhitespaceAdvance(text, paint, assetLoader, svgFontLayout.Advance);
            return ExpandTextBoundsWithAdvanceBox(svgTextBase, svgFontLayout.GetBounds(anchorX, anchorY), anchorX, anchorY, advance, paint, assetLoader);
        }

        if (RequiresSyntheticSmallCaps(svgTextBase, text))
        {
            return MeasureSyntheticSmallCapsBounds(svgTextBase, text, anchorX, anchorY, SKTextAlign.Left, paint, assetLoader, out advance);
        }

        if (TryMeasureFallbackTextBounds(svgTextBase, text, anchorX, anchorY, paint, assetLoader, out var measuredBounds, out advance))
        {
            return ExpandTextBoundsWithAdvanceBox(svgTextBase, measuredBounds, anchorX, anchorY, advance, paint, assetLoader);
        }

        advance = MeasureTextAdvance(svgTextBase, text, viewport, assetLoader);
        var metrics = assetLoader.GetFontMetrics(paint);
        return new SKRect(anchorX, anchorY + metrics.Ascent, anchorX + advance, anchorY + metrics.Descent);
    }

    private static bool TryMeasureFallbackTextBounds(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out SKRect bounds,
        out float advance)
    {
        bounds = SKRect.Empty;
        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (string.IsNullOrEmpty(fallbackText))
        {
            advance = 0f;
            return false;
        }

        var currentX = anchorX;
        advance = 0f;
        if (TryCreateBrowserCompatibleFullRunPaint(svgTextBase, fallbackText, paint, assetLoader, out var fullRunPaint, out var shapedText))
        {
            var fullRunMeasureBounds = new SKRect();
            advance = EnsureWhitespaceAdvance(
                fallbackText,
                fullRunPaint,
                assetLoader,
                assetLoader.MeasureText(shapedText, fullRunPaint, ref fullRunMeasureBounds));

            if (!fullRunMeasureBounds.IsEmpty)
            {
                bounds = new SKRect(
                    anchorX + fullRunMeasureBounds.Left,
                    anchorY + fullRunMeasureBounds.Top,
                    anchorX + fullRunMeasureBounds.Right,
                    anchorY + fullRunMeasureBounds.Bottom);
            }
            else if (TryGetRenderedTextLocalBounds(shapedText, fullRunPaint, assetLoader, out var fullRunBounds))
            {
                bounds = new SKRect(
                    anchorX + fullRunBounds.Left,
                    anchorY + fullRunBounds.Top,
                    anchorX + fullRunBounds.Right,
                    anchorY + fullRunBounds.Bottom);
            }

            bounds = ExpandTextBoundsWithAdvanceBox(svgTextBase, bounds, anchorX, anchorY, advance, fullRunPaint, assetLoader);
            return true;
        }

        var spans = assetLoader.FindTypefaces(fallbackText, paint);
        if (spans.Count > 0)
        {
            for (var i = 0; i < spans.Count; i++)
            {
                var localPaint = paint.Clone();
                localPaint.Typeface = spans[i].Typeface;

                var spanBounds = SKRect.Empty;
                var spanMeasureBounds = new SKRect();
                var measuredAdvance = assetLoader.MeasureText(spans[i].Text, localPaint, ref spanMeasureBounds);
                if (!spanMeasureBounds.IsEmpty)
                {
                    spanBounds = spanMeasureBounds;
                }
                else if (TryGetRenderedTextLocalBounds(spans[i].Text, localPaint, assetLoader, out var renderedBounds))
                {
                    spanBounds = renderedBounds;
                }

                var spanAdvance = EnsureWhitespaceAdvance(spans[i].Text, localPaint, assetLoader, spans[i].Advance > 0f ? spans[i].Advance : measuredAdvance);
                if (!spanBounds.IsEmpty)
                {
                    UnionBounds(ref bounds, new SKRect(
                        currentX + spanBounds.Left,
                        anchorY + spanBounds.Top,
                        currentX + spanBounds.Right,
                        anchorY + spanBounds.Bottom));
                }

                UnionBounds(ref bounds, GetTextAdvanceBox(svgTextBase, currentX, anchorY, spanAdvance, localPaint, assetLoader));
                currentX += spanAdvance;
                advance += spanAdvance;
            }

            return !bounds.IsEmpty || advance > 0f;
        }

        var measureBounds = new SKRect();
        advance = EnsureWhitespaceAdvance(fallbackText, paint, assetLoader, assetLoader.MeasureText(fallbackText, paint, ref measureBounds));
        var textBounds = measureBounds;
        if (textBounds.IsEmpty &&
            !TryGetRenderedTextLocalBounds(fallbackText, paint, assetLoader, out textBounds))
        {
            textBounds = new SKRect();
        }

        if (textBounds.IsEmpty)
        {
            bounds = GetTextAdvanceBox(svgTextBase, anchorX, anchorY, advance, paint, assetLoader);
            return advance > 0f;
        }

        bounds = new SKRect(
            anchorX + textBounds.Left,
            anchorY + textBounds.Top,
            anchorX + textBounds.Right,
            anchorY + textBounds.Bottom);
        bounds = ExpandTextBoundsWithAdvanceBox(svgTextBase, bounds, anchorX, anchorY, advance, paint, assetLoader);
        return true;
    }

    private static SKRect ExpandTextBoundsWithAdvanceBox(
        SvgTextBase svgTextBase,
        SKRect bounds,
        float anchorX,
        float anchorY,
        float advance,
        SKPaint paint,
        ISvgAssetLoader assetLoader)
    {
        var advanceBounds = GetTextAdvanceBox(svgTextBase, anchorX, anchorY, advance, paint, assetLoader);
        if (bounds.IsEmpty)
        {
            return advanceBounds;
        }

        UnionBounds(ref bounds, advanceBounds);
        return bounds;
    }

    private static SKRect GetTextAdvanceBox(
        SvgTextBase svgTextBase,
        float anchorX,
        float anchorY,
        float advance,
        SKPaint paint,
        ISvgAssetLoader assetLoader)
    {
        var metrics = assetLoader.GetFontMetrics(paint);
        if (!IsVerticalWritingMode(svgTextBase))
        {
            return new SKRect(anchorX, anchorY + metrics.Ascent, anchorX + advance, anchorY + metrics.Descent);
        }

        var endY = anchorY + (advance * GetInlineAdvanceDirection(svgTextBase));
        return new SKRect(
            anchorX + metrics.Ascent,
            Math.Min(anchorY, endY),
            anchorX + metrics.Descent,
            Math.Max(anchorY, endY));
    }

    private static string? PrepareText(
        SvgTextBase svgTextBase,
        string? value,
        bool trimLeadingWhitespace = true,
        bool trimTrailingWhitespace = false,
        bool preservePreLineBreaks = false)
    {
        // Normalize text before either preformatted rendering or guarded inline-size layout.
        value = ApplyTransformation(svgTextBase, value);
        if (value is null)
        {
            return null;
        }

        var whiteSpace = GetTextWhiteSpaceModel(svgTextBase);
        var preserveLineBreaks = preservePreLineBreaks && whiteSpace.PreservesSegmentBreaks;
        if (TryUseAlreadyPreparedText(value, whiteSpace, trimLeadingWhitespace, trimTrailingWhitespace, out var preparedValue))
        {
            return preparedValue;
        }

        value = NormalizeTextWhiteSpace(value, whiteSpace, preserveLineBreaks);

        if (whiteSpace.DiscardsDocumentWhiteSpace)
        {
            return RemoveCssDocumentWhiteSpace(value);
        }

        value = ApplyWhiteSpaceTrim(value, whiteSpace, trimLeadingWhitespace, trimTrailingWhitespace);
        if (whiteSpace.PreservesTextWhitespace)
        {
            return value;
        }

        var normalizedValue = trimTrailingWhitespace
            ? (IsCssDocumentWhiteSpaceOnly(value)
                ? TrimCssDocumentWhiteSpace(value)
                : trimLeadingWhitespace
                    ? TrimCssDocumentWhiteSpace(value)
                    : TrimCssDocumentWhiteSpaceEnd(value))
            : trimLeadingWhitespace
                ? TrimCssDocumentWhiteSpaceStart(value)
                : value;

        return s_multipleSpaces.Replace(normalizedValue, " ");
    }
}

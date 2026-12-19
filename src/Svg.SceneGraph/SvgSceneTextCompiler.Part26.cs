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

    private static SvgTextBase GetLastTextRunStyle(IReadOnlyList<PreparedSequentialRun> runs)
    {
        for (var i = runs.Count - 1; i >= 0; i--)
        {
            if (!string.IsNullOrEmpty(runs[i].Text))
            {
                return runs[i].StyleSource;
            }
        }

        return runs[0].StyleSource;
    }

    private static SvgTextBase GetLastTextRunStyle(IReadOnlyList<InlineSizeTextRun> runs)
    {
        for (var i = runs.Count - 1; i >= 0; i--)
        {
            if (!string.IsNullOrEmpty(runs[i].Text))
            {
                return runs[i].StyleSource;
            }
        }

        return runs[0].StyleSource;
    }

    private static float GetInlineSizeLineAdvance(
        IReadOnlyList<PreparedSequentialRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        return GetInlineSizeLineAdvance(CreateInlineSizeTextRuns(runs), geometryBounds, assetLoader);
    }

    private static float GetInlineSizeLineAdvance(
        IReadOnlyList<InlineSizeTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var lineAdvance = 0f;
        for (var i = 0; i < runs.Count; i++)
        {
            var paint = new SKPaint();
            PaintingService.SetPaintText(runs[i].StyleSource, geometryBounds, paint);
            var metrics = assetLoader.GetFontMetrics(paint);
            EnsureUsableFontMetrics(ref metrics, paint.TextSize);
            lineAdvance = Math.Max(lineAdvance, ResolveInlineSizeLineAdvance(runs[i].StyleSource, geometryBounds, assetLoader, paint, metrics));
        }

        return lineAdvance > 0f ? lineAdvance : 12f;
    }

    private static float ResolveInlineSizeLineAdvance(
        SvgTextBase styleSource,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        SKPaint paint,
        SKFontMetrics metrics)
    {
        var normalAdvance = Math.Max(metrics.Descent - metrics.Ascent, paint.TextSize * 1.2f);
        if (!TryResolveLineHeight(styleSource, geometryBounds, assetLoader, paint.TextSize, out var lineHeight) ||
            lineHeight <= 0f)
        {
            return normalAdvance;
        }

        return lineHeight;
    }

    private static bool TryResolveLineHeight(
        SvgTextBase styleSource,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        float fontSize,
        out float lineHeight)
    {
        lineHeight = 0f;
        var rawLineHeight = styleSource.ComputedStyle.LineHeight;
        if (string.IsNullOrWhiteSpace(rawLineHeight) ||
            rawLineHeight.Equals("normal", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var value = rawLineHeight.Trim();
        if (float.TryParse(value, NumberStyles.Float, CultureInfo.InvariantCulture, out var multiplier))
        {
            lineHeight = fontSize * multiplier;
            return true;
        }

        try
        {
            var unit = SvgUnitConverter.Parse(value.AsSpan());
            lineHeight = unit.Type == SvgUnitType.Percentage
                ? fontSize * unit.Value / 100f
                : ResolveTextUnitValue(unit, UnitRenderingType.Vertical, styleSource, geometryBounds, assetLoader);
            return true;
        }
        catch (Exception exception) when (exception is not SvgProcessingLimitException)
        {
            return false;
        }
    }

    private static string TakeTextByAdvance(
        SvgTextBase styleSource,
        string text,
        float maxAdvance,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out float advance)
    {
        advance = 0f;
        if (string.IsNullOrEmpty(text) || maxAdvance <= 0f)
        {
            return string.Empty;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        var naturalAdvances = MeasureNaturalCodepointAdvances(styleSource, text, codepoints, geometryBounds, assetLoader);
        var builder = new StringBuilder(text.Length);
        for (var i = 0; i < codepoints.Count; i++)
        {
            var codepointAdvance = i < naturalAdvances.Length ? naturalAdvances[i] : MeasureTextAdvance(styleSource, codepoints[i], geometryBounds, assetLoader);
            if (advance + codepointAdvance > maxAdvance + TextLengthTolerance)
            {
                break;
            }

            builder.Append(codepoints[i]);
            advance += codepointAdvance;
        }

        return builder.ToString();
    }

    private static SKRect CreateInlineSizeClipRect(
        SvgTextBase svgTextBase,
        IReadOnlyList<InlineSizeTextRun> runs,
        float startX,
        float startY,
        float clipInlineStart,
        float inlineSize,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (IsVerticalWritingMode(svgTextBase))
        {
            var left = float.PositiveInfinity;
            var right = float.NegativeInfinity;

            void IncludeVerticalMetrics(SvgTextBase styleSource)
            {
                var paint = new SKPaint();
                PaintingService.SetPaintText(styleSource, geometryBounds, paint);
                var metrics = assetLoader.GetFontMetrics(paint);
                EnsureUsableFontMetrics(ref metrics, paint.TextSize);
                left = Math.Min(left, startX + metrics.Top);
                right = Math.Max(right, startX + metrics.Bottom);
            }

            if (runs.Count == 0)
            {
                IncludeVerticalMetrics(svgTextBase);
            }
            else
            {
                for (var i = 0; i < runs.Count; i++)
                {
                    IncludeVerticalMetrics(runs[i].StyleSource);
                }
            }

            if (float.IsInfinity(left) || float.IsInfinity(right) || right <= left)
            {
                return SKRect.Empty;
            }

            return new SKRect(left, clipInlineStart, right, clipInlineStart + inlineSize);
        }

        var top = float.PositiveInfinity;
        var bottom = float.NegativeInfinity;

        void IncludeMetrics(SvgTextBase styleSource)
        {
            var paint = new SKPaint();
            PaintingService.SetPaintText(styleSource, geometryBounds, paint);
            var metrics = assetLoader.GetFontMetrics(paint);
            EnsureUsableFontMetrics(ref metrics, paint.TextSize);
            top = Math.Min(top, startY + metrics.Top);
            bottom = Math.Max(bottom, startY + metrics.Bottom);
        }

        if (runs.Count == 0)
        {
            IncludeMetrics(svgTextBase);
        }
        else
        {
            for (var i = 0; i < runs.Count; i++)
            {
                IncludeMetrics(runs[i].StyleSource);
            }
        }

        if (float.IsInfinity(top) || float.IsInfinity(bottom) || bottom <= top)
        {
            return SKRect.Empty;
        }

        return new SKRect(clipInlineStart, top, clipInlineStart + inlineSize, bottom);
    }

    private static bool TryIntersectRect(SKRect left, SKRect right, out SKRect intersection)
    {
        intersection = SKRect.Empty;
        if (left.IsEmpty || right.IsEmpty)
        {
            return false;
        }

        var x1 = Math.Max(left.Left, right.Left);
        var y1 = Math.Max(left.Top, right.Top);
        var x2 = Math.Min(left.Right, right.Right);
        var y2 = Math.Min(left.Bottom, right.Bottom);
        if (x2 <= x1 || y2 <= y1)
        {
            return false;
        }

        intersection = new SKRect(x1, y1, x2, y2);
        return true;
    }

    private static bool TryDrawShapedSequentialTextRuns(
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
        if (!TryShapeSequentialRuns(svgTextBase, runs, geometryBounds, assetLoader, out var combinedText, out var totalAdvance, out var segments))
        {
            return false;
        }

        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);
        var inlineOrigin = ApplyTextAnchor(svgTextBase, currentX, geometryBounds, totalAdvance);
        var drawX = inlineOrigin;
        var drawY = currentY;

        for (var i = 0; i < segments.Count; i++)
        {
            if (segments[i].Glyphs.Length == 0 || segments[i].Points.Length == 0)
            {
                continue;
            }

            var absolutePoints = OffsetPoints(segments[i].Points, drawX, drawY);
            var textBlob = SKTextBlob.CreatePositionedGlyphs(segments[i].Glyphs, absolutePoints);
            using var commandSource = PushTextCommandSource(canvas, segments[i].StyleSource, getElementAddressKey);

            _ = DrawTextPaintOrder(segments[i].StyleSource, includeFill: true, includeStroke: true, includeDecorations: false, phase =>
            {
                switch (phase)
                {
                    case TextPaintPhase.Fill:
                        if (SvgScenePaintingService.IsValidFill(segments[i].StyleSource))
                        {
                            var fillPaint = SvgScenePaintingService.GetFillPaint(segments[i].StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                            if (fillPaint is not null)
                            {
                                PaintingService.SetPaintText(segments[i].StyleSource, geometryBounds, fillPaint);
                                fillPaint.TextAlign = SKTextAlign.Left;
                                canvas.DrawText(textBlob, 0f, 0f, fillPaint);
                            }
                        }

                        break;

                    case TextPaintPhase.Stroke:
                        if (SvgScenePaintingService.IsValidStroke(segments[i].StyleSource, geometryBounds))
                        {
                            var strokePaint = SvgScenePaintingService.GetStrokePaint(segments[i].StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                            if (strokePaint is not null)
                            {
                                PaintingService.SetPaintText(segments[i].StyleSource, geometryBounds, strokePaint);
                                strokePaint.TextAlign = SKTextAlign.Left;
                                canvas.DrawText(textBlob, 0f, 0f, strokePaint);
                            }
                        }

                        break;
                }

                return 0f;
            });
        }

        currentX = inlineOrigin + totalAdvance;
        currentY = drawY;
        return true;
    }

    private static bool TryCreateBrowserShapedGlyphRun(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out ShapedGlyphRun shapedRun,
        out float advance)
    {
        shapedRun = default;
        advance = 0f;
        var containsCursiveText = ContainsCursiveTrackingCodepoint(text);
        var containsEmojiText = ContainsEmojiPresentationCodepoint(text);
        if (string.IsNullOrEmpty(text) ||
            (!containsCursiveText && !containsEmojiText) ||
            HasEffectiveSpacingAdjustments(svgTextBase, text) ||
            assetLoader is not ISvgTextDirectedGlyphRunResolver glyphRunResolver)
        {
            return false;
        }

        if (containsCursiveText && ContainsMixedStrongDirections(text))
        {
            return false;
        }

        var shapedText = ApplyBrowserCompatibleBidiControls(svgTextBase, text);
        var rightToLeft = containsCursiveText || IsRightToLeft(svgTextBase);
        if (!glyphRunResolver.TryShapeGlyphRun(shapedText, paint, rightToLeft, out shapedRun) ||
            shapedRun.Glyphs.Length == 0 ||
            shapedRun.Points.Length != shapedRun.Glyphs.Length)
        {
            shapedRun = default;
            return false;
        }

        advance = EnsureWhitespaceAdvance(text, paint, assetLoader, shapedRun.Advance);
        return advance > 0f;
    }

    private static bool TryCreateBrowserBidiShapedGlyphRun(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out ShapedGlyphRun shapedRun,
        out float advance)
    {
        shapedRun = default;
        advance = 0f;
        if (string.IsNullOrEmpty(text) ||
            SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase) != SvgUnicodeBidiMode.Normal ||
            SvgTextBidiResolver.ResolveDirection(svgTextBase) != SvgTextDirection.RightToLeft ||
            !ContainsMixedStrongDirections(text) ||
            HasEffectiveSpacingAdjustments(svgTextBase, text) ||
            assetLoader is not ISvgTextDirectedGlyphRunResolver glyphRunResolver)
        {
            return false;
        }

        var visualRuns = CreateLogicalBidiRuns(svgTextBase, text, SvgTextDirection.RightToLeft);
        if (visualRuns.Count <= 1)
        {
            return false;
        }

        var glyphs = new List<ushort>();
        var points = new List<SKPoint>();
        var clusters = new List<int>();
        var currentAdvance = 0f;
        for (var i = 0; i < visualRuns.Count; i++)
        {
            var visualRun = visualRuns[i];
            var runText = text.Substring(visualRun.StartCharIndex, visualRun.Length);
            if (!glyphRunResolver.TryShapeGlyphRun(runText, paint, visualRun.Direction == SvgTextDirection.RightToLeft, out var run) ||
                run.Glyphs.Length == 0 ||
                run.Points.Length != run.Glyphs.Length ||
                run.Clusters.Length != run.Glyphs.Length)
            {
                return false;
            }

            for (var glyphIndex = 0; glyphIndex < run.Glyphs.Length; glyphIndex++)
            {
                glyphs.Add(run.Glyphs[glyphIndex]);
                points.Add(new SKPoint(run.Points[glyphIndex].X + currentAdvance, run.Points[glyphIndex].Y));
                clusters.Add(visualRun.StartCharIndex + run.Clusters[glyphIndex]);
            }

            currentAdvance += run.Advance;
        }

        if (glyphs.Count == 0 || currentAdvance <= 0f)
        {
            return false;
        }

        advance = EnsureWhitespaceAdvance(text, paint, assetLoader, currentAdvance);
        shapedRun = new ShapedGlyphRun(glyphs.ToArray(), points.ToArray(), clusters.ToArray(), advance);
        return true;
    }

    private static bool TryCreateMixedScriptSpacingRunLayout(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out MixedScriptSpacingRunLayout? layout)
    {
        layout = null;
        if (!CanNeedMixedScriptSpacingRunLayout(svgTextBase, text, assetLoader) ||
            assetLoader is not ISvgTextDirectedGlyphRunResolver glyphRunResolver)
        {
            return false;
        }

        var firstCursiveCharIndex = -1;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            if (IsCursiveTrackingCodepoint(codepoint))
            {
                firstCursiveCharIndex = charIndex - codepoint.Length;
                break;
            }
        }

        if (firstCursiveCharIndex <= 0 || firstCursiveCharIndex >= text.Length)
        {
            return false;
        }

        var prefixText = text.Substring(0, firstCursiveCharIndex);
        var suffixText = text.Substring(firstCursiveCharIndex);
        if (string.IsNullOrWhiteSpace(prefixText) ||
            string.IsNullOrWhiteSpace(suffixText))
        {
            return false;
        }

        var trailingText = string.Empty;
        var trailingAdvance = 0f;
        var trailingStart = GetLastCodepointStart(suffixText);
        if (trailingStart > 0)
        {
            var trailingCodepoint = suffixText.Substring(trailingStart);
            if (IsNeutralTrailingPunctuation(trailingCodepoint))
            {
                trailingText = trailingCodepoint;
                suffixText = suffixText.Substring(0, trailingStart);
                if (string.IsNullOrWhiteSpace(suffixText))
                {
                    return false;
                }
            }
        }

        var suffixPaint = paint.Clone();
        if (assetLoader is ISvgTextRunTypefaceResolver runTypefaceResolver)
        {
            var runTypeface = runTypefaceResolver.FindRunTypeface(suffixText, suffixPaint);
            if (runTypeface is not null)
            {
                suffixPaint.Typeface = runTypeface;
            }
        }

        if (suffixPaint.Typeface is null)
        {
            var spans = assetLoader.FindTypefaces(suffixText, suffixPaint);
            if (spans.Count != 1)
            {
                return false;
            }

            suffixPaint.Typeface = spans[0].Typeface;
        }

        if (!glyphRunResolver.TryShapeGlyphRun(suffixText, suffixPaint, rightToLeft: true, out var suffixGlyphRun) ||
            suffixGlyphRun.Glyphs.Length == 0 ||
            suffixGlyphRun.Points.Length != suffixGlyphRun.Glyphs.Length)
        {
            return false;
        }

        var prefixAdvance = MeasureCodepointSpacingAdvance(svgTextBase, prefixText, geometryBounds, assetLoader, includeTrailingSpacing: false);
        var boundaryAdvance = GetTextRunTrailingSpacingAdvance(svgTextBase, prefixText, geometryBounds);
        var suffixAdvance = EnsureWhitespaceAdvance(suffixText, suffixPaint, assetLoader, suffixGlyphRun.Advance);
        if (!string.IsNullOrEmpty(trailingText))
        {
            var trailingBounds = new SKRect();
            trailingAdvance = EnsureWhitespaceAdvance(trailingText, suffixPaint, assetLoader, assetLoader.MeasureText(trailingText, suffixPaint, ref trailingBounds));
        }

        if (prefixAdvance <= 0f || suffixAdvance <= 0f)
        {
            return false;
        }

        layout = new MixedScriptSpacingRunLayout(
            prefixText,
            prefixAdvance,
            boundaryAdvance,
            suffixGlyphRun,
            suffixPaint,
            suffixAdvance,
            trailingText,
            trailingAdvance,
            prefixAdvance + boundaryAdvance + suffixAdvance + trailingAdvance);
        return true;
    }

    private static bool IsNeutralTrailingPunctuation(string codepoint)
    {
        return codepoint is "." or "," or ":" or ";" or "!" or "?";
    }

    private static float MeasureCodepointSpacingAdvance(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool includeTrailingSpacing)
    {
        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0)
        {
            return 0f;
        }

        var naturalAdvances = MeasureNaturalCodepointAdvances(svgTextBase, text, codepoints, geometryBounds, assetLoader);
        var hasLetterSpacing = HasSpacingAdjustment(svgTextBase.LetterSpacing) && !SuppressesLetterSpacingForRun(codepoints);
        var hasWordSpacing = HasSpacingAdjustment(svgTextBase.WordSpacing);
        var totalAdvance = 0f;
        for (var i = 0; i < codepoints.Count; i++)
        {
            totalAdvance += naturalAdvances[i];
            if (i < codepoints.Count - 1 || includeTrailingSpacing)
            {
                if (hasLetterSpacing && SupportsLetterSpacing(codepoints[i]))
                {
                    totalAdvance += ResolveSpacingValue(svgTextBase, svgTextBase.LetterSpacing, geometryBounds, naturalAdvances[i]);
                }

                if (hasWordSpacing && IsWhitespaceCodepoint(codepoints[i]))
                {
                    totalAdvance += ResolveSpacingValue(svgTextBase, svgTextBase.WordSpacing, geometryBounds, naturalAdvances[i]);
                }
            }
        }

        return totalAdvance;
    }
}

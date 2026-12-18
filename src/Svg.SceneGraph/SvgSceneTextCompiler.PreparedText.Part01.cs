using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Text;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal static partial class SvgSceneTextCompiler
{

    private static float[] MeasureNaturalCodepointAdvancesCore(
        SvgTextBase svgTextBase,
        string? text,
        IReadOnlyList<string> codepoints,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (codepoints.Count == 0)
        {
            return Array.Empty<float>();
        }

        if (IsVerticalWritingMode(svgTextBase))
        {
            var verticalAdvances = new float[codepoints.Count];
            for (var i = 0; i < codepoints.Count; i++)
            {
                verticalAdvances[i] = MeasureNaturalTextAdvanceCore(svgTextBase, codepoints[i], geometryBounds, assetLoader);
            }

            return verticalAdvances;
        }

        text ??= GetSplitCodepointTextOrConcat(codepoints);
        if (string.IsNullOrEmpty(text))
        {
            return Array.Empty<float>();
        }

        var hasSimpleCacheKey = TryCreateSimpleNaturalCodepointAdvanceCacheKey(
            svgTextBase,
            assetLoader,
            text,
            geometryBounds,
            out var simpleCacheKey);
        if (hasSimpleCacheKey &&
            TryGetCachedSimpleNaturalCodepointAdvances(simpleCacheKey, out var cachedSimpleAdvances))
        {
            return cachedSimpleAdvances;
        }

        var isRightToLeft = IsRightToLeft(svgTextBase);
        var requiresSyntheticSmallCaps = RequiresSyntheticSmallCaps(svgTextBase, text);
        var usesBrowserCompatibleRunTypeface = ShouldUseBrowserCompatibleRunTypeface(svgTextBase, text);
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;

        var cacheKey = CreateNaturalCodepointAdvanceCacheKey(
            assetLoader,
            text,
            paint,
            isRightToLeft,
            requiresSyntheticSmallCaps,
            usesBrowserCompatibleRunTypeface);
        if (TryGetCachedNaturalCodepointAdvances(cacheKey, out var cachedAdvances))
        {
            if (hasSimpleCacheKey)
            {
                CacheSimpleNaturalCodepointAdvances(simpleCacheKey, cachedAdvances);
            }

            return cachedAdvances;
        }

        if (TryMeasureNaturalCodepointAdvancesFromSimpleShapedRun(
                svgTextBase,
                text,
                codepoints,
                geometryBounds,
                paint,
                assetLoader,
                isRightToLeft,
                requiresSyntheticSmallCaps,
                usesBrowserCompatibleRunTypeface,
                out var shapedAdvances))
        {
            CacheNaturalCodepointAdvances(cacheKey, shapedAdvances);
            if (hasSimpleCacheKey)
            {
                CacheSimpleNaturalCodepointAdvances(simpleCacheKey, shapedAdvances);
            }

            return shapedAdvances;
        }

        if (TryMeasureNaturalCodepointAdvancesFromClusteredShapedRun(
                text,
                codepoints,
                paint,
                assetLoader,
                isRightToLeft,
                requiresSyntheticSmallCaps,
                usesBrowserCompatibleRunTypeface,
                out var clusteredAdvances))
        {
            PreserveMeasuredTotalAdvance(svgTextBase, codepoints, geometryBounds, assetLoader, clusteredAdvances);
            CacheNaturalCodepointAdvances(cacheKey, clusteredAdvances);
            if (hasSimpleCacheKey)
            {
                CacheSimpleNaturalCodepointAdvances(simpleCacheKey, clusteredAdvances);
            }

            return clusteredAdvances;
        }

        var advances = new float[codepoints.Count];
        var builder = new StringBuilder();
        var previousAdvance = 0f;

        for (var i = 0; i < codepoints.Count; i++)
        {
            var prefixText = builder.ToString();
            builder.Append(codepoints[i]);
            var currentAdvance = MeasureNaturalTextAdvanceCore(svgTextBase, builder.ToString(), geometryBounds, assetLoader);
            var codepointAdvance = currentAdvance - previousAdvance;
            if (IsWhitespaceCodepoint(codepoints[i]))
            {
                var contextualWhitespaceAdvance = MeasureContextualWhitespaceAdvance(svgTextBase, prefixText, codepoints[i], geometryBounds, assetLoader);
                if (IsValidPositiveAdvance(contextualWhitespaceAdvance))
                {
                    codepointAdvance = contextualWhitespaceAdvance;
                }
            }

            if (!IsValidPositiveAdvance(codepointAdvance))
            {
                codepointAdvance = 0f;
            }

            advances[i] = codepointAdvance;
            previousAdvance += codepointAdvance;
        }

        if (MayNeedClusteredNaturalCodepointAdvances(codepoints))
        {
            PreserveMeasuredTotalAdvance(svgTextBase, codepoints, geometryBounds, assetLoader, advances);
        }

        CacheNaturalCodepointAdvances(cacheKey, advances);
        if (hasSimpleCacheKey)
        {
            CacheSimpleNaturalCodepointAdvances(simpleCacheKey, advances);
        }

        return advances;
    }

    private static void PreserveMeasuredTotalAdvance(
        SvgTextBase svgTextBase,
        IReadOnlyList<string> codepoints,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        float[] advances)
    {
        if (codepoints.Count == 0 || advances.Length != codepoints.Count)
        {
            return;
        }

        var targetIndex = FindAdvanceReconciliationTargetIndex(codepoints, advances);
        if (targetIndex < 0)
        {
            return;
        }

        var text = GetSplitCodepointTextOrConcat(codepoints);
        var measuredAdvance = MeasureNaturalTextAdvanceCore(svgTextBase, text, geometryBounds, assetLoader);
        var distributedAdvance = advances.Sum();
        var delta = measuredAdvance - distributedAdvance;
        const float epsilon = 0.01f;
        if (Math.Abs(delta) <= epsilon)
        {
            return;
        }

        var adjustedAdvance = advances[targetIndex] + delta;
        if (!float.IsNaN(adjustedAdvance) && !float.IsInfinity(adjustedAdvance) && adjustedAdvance >= 0f)
        {
            advances[targetIndex] = adjustedAdvance;
        }
    }

    private static int FindAdvanceReconciliationTargetIndex(IReadOnlyList<string> codepoints, IReadOnlyList<float> advances)
    {
        for (var i = codepoints.Count - 1; i >= 0; i--)
        {
            if (IsWhitespaceCodepoint(codepoints[i]))
            {
                return i;
            }
        }

        for (var i = advances.Count - 1; i >= 0; i--)
        {
            if (IsValidPositiveAdvance(advances[i]))
            {
                return i;
            }
        }

        return advances.Count > 0 ? advances.Count - 1 : -1;
    }

    private static float MeasureTextAdvanceCore(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var isVertical = IsVerticalWritingMode(svgTextBase);
        if (isVertical &&
            TryCreateVerticalTextRunPlacements(svgTextBase, text, 0f, 0f, geometryBounds, SKTextAlign.Left, assetLoader, explicitRotations: null, out _, out var verticalAdvance))
        {
            return verticalAdvance;
        }

        if (CanNeedMixedScriptSpacingRunLayout(svgTextBase, text, assetLoader))
        {
            var paint = CreateTextMetricsPaint(svgTextBase, geometryBounds);
            if (TryCreateMixedScriptSpacingRunLayout(svgTextBase, text, geometryBounds, paint, assetLoader, out var mixedLayout) &&
                mixedLayout is not null)
            {
                return mixedLayout.TotalAdvance;
            }
        }

        if ((isVertical || HasPerGlyphLayoutAdjustments(svgTextBase, text)) &&
            TryCreateAlignedCodepointPlacements(svgTextBase, text, 0f, 0f, geometryBounds, SKTextAlign.Left, assetLoader, explicitRotations: null, out _, out var totalAdvance))
        {
            return totalAdvance;
        }

        return MeasureNaturalTextAdvanceCore(svgTextBase, text, geometryBounds, assetLoader);
    }

    private static float MeasureNaturalTextAdvanceCore(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (IsVerticalWritingMode(svgTextBase))
        {
            var codepoints = SplitCodepointsReadOnly(text);
            var totalAdvance = 0f;
            for (var i = 0; i < codepoints.Count; i++)
            {
                totalAdvance += MeasureNaturalTextAdvanceHorizontal(svgTextBase, codepoints[i], geometryBounds, assetLoader);
            }

            return totalAdvance;
        }

        return MeasureNaturalTextAdvanceHorizontal(svgTextBase, text, geometryBounds, assetLoader);
    }

    private static bool TryGetCachedNaturalTextAdvance(
        NaturalTextAdvanceCacheKey cacheKey,
        out float advance)
    {
        return s_naturalTextAdvanceCache.TryGetValue(cacheKey, out advance);
    }

    private static void CacheNaturalTextAdvance(
        NaturalTextAdvanceCacheKey cacheKey,
        float advance)
    {
        s_naturalTextAdvanceCache.TryAdd(cacheKey, advance);
        TrimNaturalTextAdvanceCacheIfNeeded();
    }

    private static NaturalTextAdvanceCacheKey CreateNaturalTextAdvanceCacheKey(
        SvgTextBase svgTextBase,
        ISvgAssetLoader assetLoader,
        string text,
        SKPaint paint,
        bool isRightToLeft,
        bool requiresSyntheticSmallCaps,
        bool usesBrowserCompatibleRunTypeface)
    {
        var ownerDocument = svgTextBase.OwnerDocument;
        return new NaturalTextAdvanceCacheKey(
            RuntimeHelpers.GetHashCode(assetLoader),
            ownerDocument is null ? 0 : RuntimeHelpers.GetHashCode(ownerDocument),
            svgTextBase is SvgAltGlyph ? RuntimeHelpers.GetHashCode(svgTextBase) : 0,
            text,
            svgTextBase.FontFamily,
            svgTextBase.FontStyle,
            svgTextBase.FontVariant,
            svgTextBase.FontWeight,
            SvgTextBidiResolver.ResolveDirection(svgTextBase),
            SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase),
            GetNaturalTextAdvanceLanguage(svgTextBase),
            assetLoader.EnableSvgFonts,
            paint.TextSize,
            paint.LcdRenderText,
            paint.SubpixelText,
            paint.TextEncoding,
            paint.FontFeatureSettings,
            paint.FontKerning,
            paint.FontVariantLigatures,
            paint.Typeface?.FamilyName,
            paint.Typeface?.FontWeight ?? SKFontStyleWeight.Normal,
            paint.Typeface?.FontWidth ?? SKFontStyleWidth.Normal,
            paint.Typeface?.FontSlant ?? SKFontStyleSlant.Upright,
            isRightToLeft,
            requiresSyntheticSmallCaps,
            usesBrowserCompatibleRunTypeface);
    }

    private static string? GetNaturalTextAdvanceLanguage(SvgTextBase svgTextBase)
    {
        for (SvgElement? current = svgTextBase; current is not null; current = current.Parent)
        {
            if (TryGetNaturalTextLanguage(current, out var language))
            {
                return NormalizeNaturalTextAdvanceLanguage(language);
            }
        }

        return null;
    }

    private static bool TryGetNaturalTextLanguage(SvgElement element, out string language)
    {
        if (element.TryGetAttribute("xml:lang", out language) && !string.IsNullOrWhiteSpace(language) ||
            element.TryGetAttribute("lang", out language) && !string.IsNullOrWhiteSpace(language))
        {
            return true;
        }

        if (element.CustomAttributes.TryGetValue(
                "http://www.w3.org/XML/1998/namespace:lang",
                out var namespacedLanguage) &&
            !string.IsNullOrWhiteSpace(namespacedLanguage))
        {
            language = namespacedLanguage ?? string.Empty;
            return true;
        }

        foreach (var attribute in element.CustomAttributes)
        {
            if (attribute.Key.EndsWith(":lang", StringComparison.Ordinal) &&
                !string.IsNullOrWhiteSpace(attribute.Value))
            {
                language = attribute.Value;
                return true;
            }
        }

        language = string.Empty;
        return false;
    }

    private static string NormalizeNaturalTextAdvanceLanguage(string value)
    {
        return value.Trim().Replace('_', '-');
    }

    private static bool TryGetCachedLineStats(
        LineStatsCacheKey cacheKey,
        out PreparedLineStats stats)
    {
        return s_lineStatsCache.TryGetValue(cacheKey, out stats!);
    }

    private static void CacheLineStats(
        LineStatsCacheKey cacheKey,
        PreparedLineStats stats)
    {
        s_lineStatsCache.TryAdd(cacheKey, stats);
        TrimLineStatsCacheIfNeeded();
    }

    private static bool TryCreateLineStatsCacheKey(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out LineStatsCacheKey cacheKey)
    {
        cacheKey = default;
        if (string.IsNullOrEmpty(text))
        {
            return false;
        }

        var isRightToLeft = IsRightToLeft(svgTextBase);
        var requiresSyntheticSmallCaps = RequiresSyntheticSmallCaps(svgTextBase, text);
        var usesBrowserCompatibleRunTypeface = ShouldUseBrowserCompatibleRunTypeface(svgTextBase, text);
        var ownerDocument = svgTextBase.OwnerDocument;
        cacheKey = new LineStatsCacheKey(
            RuntimeHelpers.GetHashCode(assetLoader),
            ownerDocument is null ? 0 : RuntimeHelpers.GetHashCode(ownerDocument),
            svgTextBase is SvgAltGlyph ? RuntimeHelpers.GetHashCode(svgTextBase) : 0,
            text,
            svgTextBase.FontFamily,
            svgTextBase.FontStyle,
            svgTextBase.FontVariant,
            svgTextBase.FontWeight,
            svgTextBase.FontStretch,
            SvgTextBidiResolver.ResolveDirection(svgTextBase),
            SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase),
            GetNaturalTextAdvanceLanguage(svgTextBase),
            assetLoader.EnableSvgFonts,
            paint.TextSize,
            paint.LcdRenderText,
            paint.SubpixelText,
            paint.TextEncoding,
            paint.FontFeatureSettings,
            paint.FontKerning,
            paint.FontVariantLigatures,
            paint.Typeface?.FamilyName,
            paint.Typeface?.FontWeight ?? SKFontStyleWeight.Normal,
            paint.Typeface?.FontWidth ?? SKFontStyleWidth.Normal,
            paint.Typeface?.FontSlant ?? SKFontStyleSlant.Upright,
            isRightToLeft,
            requiresSyntheticSmallCaps,
            usesBrowserCompatibleRunTypeface);
        return true;
    }

    private static void TrimLineStatsCacheIfNeeded()
    {
        if (s_lineStatsCache.Count > LineStatsCacheLimit)
        {
            s_lineStatsCache.Clear();
        }
    }

    private static void TrimNaturalTextAdvanceCacheIfNeeded()
    {
        if (s_naturalTextAdvanceCache.Count > NaturalTextAdvanceCacheLimit)
        {
            s_naturalTextAdvanceCache.Clear();
        }
    }

    private static PreparedLineStats MeasureLineStatsCore(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var paint = CreateTextMetricsPaint(svgTextBase, geometryBounds);
        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (string.IsNullOrEmpty(fallbackText))
        {
            return new PreparedLineStats(string.Empty, paint.Typeface, 0f, SKRect.Empty, usesResolvedRunTypeface: false);
        }

        if (TryCreateBrowserCompatibleFullRunPaint(svgTextBase, fallbackText, paint, assetLoader, out var fullRunPaint, out var shapedText))
        {
            var measureBounds = new SKRect();
            var advance = EnsureWhitespaceAdvance(
                fallbackText,
                fullRunPaint,
                assetLoader,
                assetLoader.MeasureText(shapedText, fullRunPaint, ref measureBounds));
            var relativeBounds = measureBounds;
            if (relativeBounds.IsEmpty)
            {
                relativeBounds = GetTextAdvanceBox(svgTextBase, 0f, 0f, advance, fullRunPaint, assetLoader);
            }
            else
            {
                relativeBounds = ExpandTextBoundsWithAdvanceBox(svgTextBase, relativeBounds, 0f, 0f, advance, fullRunPaint, assetLoader);
            }

            return new PreparedLineStats(shapedText, fullRunPaint.Typeface, advance, relativeBounds, usesResolvedRunTypeface: true);
        }

        var spans = assetLoader.FindTypefaces(fallbackText, paint);
        if (spans.Count > 0)
        {
            if (spans.Count == 1 &&
                spans[0] is var span &&
                span.Typeface is { } spanTypeface &&
                string.Equals(span.Text, fallbackText, StringComparison.Ordinal))
            {
                var runPaint = paint.Clone();
                runPaint.Typeface = spanTypeface;

                var measureBounds = new SKRect();
                var measuredAdvance = assetLoader.MeasureText(fallbackText, runPaint, ref measureBounds);
                var advance = EnsureWhitespaceAdvance(
                    fallbackText,
                    runPaint,
                    assetLoader,
                    span.Advance > 0f ? span.Advance : measuredAdvance);
                var relativeBounds = measureBounds;
                if (relativeBounds.IsEmpty &&
                    !TryGetRenderedTextLocalBounds(fallbackText, runPaint, assetLoader, out relativeBounds))
                {
                    relativeBounds = GetTextAdvanceBox(svgTextBase, 0f, 0f, advance, runPaint, assetLoader);
                }
                else
                {
                    relativeBounds = ExpandTextBoundsWithAdvanceBox(svgTextBase, relativeBounds, 0f, 0f, advance, runPaint, assetLoader);
                }

                return new PreparedLineStats(
                    ApplyBrowserCompatibleBidiControls(svgTextBase, fallbackText),
                    spanTypeface,
                    advance,
                    relativeBounds,
                    usesResolvedRunTypeface: true);
            }

            var currentX = 0f;
            var totalAdvance = 0f;
            var bounds = SKRect.Empty;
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
                        spanBounds.Top,
                        currentX + spanBounds.Right,
                        spanBounds.Bottom));
                }

                UnionBounds(ref bounds, GetTextAdvanceBox(svgTextBase, currentX, 0f, spanAdvance, localPaint, assetLoader));
                currentX += spanAdvance;
                totalAdvance += spanAdvance;
            }

            return new PreparedLineStats(
                ApplyBrowserCompatibleBidiControls(svgTextBase, fallbackText),
                paint.Typeface,
                totalAdvance,
                bounds,
                usesResolvedRunTypeface: false);
        }

        var fallbackMeasureBounds = new SKRect();
        var advanceWithoutTypefaceSpans = EnsureWhitespaceAdvance(fallbackText, paint, assetLoader, assetLoader.MeasureText(fallbackText, paint, ref fallbackMeasureBounds));
        var relativeFallbackBounds = fallbackMeasureBounds;
        if (relativeFallbackBounds.IsEmpty &&
            !TryGetRenderedTextLocalBounds(fallbackText, paint, assetLoader, out relativeFallbackBounds))
        {
            relativeFallbackBounds = GetTextAdvanceBox(svgTextBase, 0f, 0f, advanceWithoutTypefaceSpans, paint, assetLoader);
        }
        else
        {
            relativeFallbackBounds = ExpandTextBoundsWithAdvanceBox(svgTextBase, relativeFallbackBounds, 0f, 0f, advanceWithoutTypefaceSpans, paint, assetLoader);
        }

        return new PreparedLineStats(
            ApplyBrowserCompatibleBidiControls(svgTextBase, fallbackText),
            paint.Typeface,
            advanceWithoutTypefaceSpans,
            relativeFallbackBounds,
            usesResolvedRunTypeface: false);
    }
}

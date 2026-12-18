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
    private static readonly ConcurrentDictionary<SimpleCodepointAdvanceCacheKey, float> s_simpleCodepointAdvanceCache = new();
    private static readonly ConcurrentDictionary<SimpleNaturalTextAdvanceCacheKey, float> s_simpleNaturalTextAdvanceCache = new();
    private static readonly ConcurrentDictionary<SimpleNaturalCodepointAdvanceCacheKey, float[]> s_simpleNaturalCodepointAdvanceCache = new();
    private static readonly ConcurrentDictionary<NaturalTextAdvanceCacheKey, float> s_naturalTextAdvanceCache = new();
    private static readonly ConcurrentDictionary<NaturalCodepointAdvanceCacheKey, float[]> s_naturalCodepointAdvanceCache = new();
    private static readonly ConcurrentDictionary<RenderedTextLocalBoundsCacheKey, SKRect> s_renderedTextLocalBoundsCache = new();
    private static readonly ConcurrentDictionary<LineStatsCacheKey, PreparedLineStats> s_lineStatsCache = new();
    private const int SimpleCodepointAdvanceCacheLimit = 4096;
    private const int SimpleNaturalTextAdvanceCacheLimit = 4096;
    private const int SimpleNaturalCodepointAdvanceCacheLimit = 2048;
    private const int NaturalTextAdvanceCacheLimit = 2048;
    private const int NaturalCodepointAdvanceCacheLimit = 1024;
    private const int RenderedTextLocalBoundsCacheLimit = 4096;
    private const int LineStatsCacheLimit = 4096;
    private const int RenderedTextLocalBoundsCacheMaxTextLength = 64;

    private readonly record struct SimpleCodepointAdvanceCacheKey(
        int AssetLoaderId,
        string Codepoint,
        float TextSize,
        bool LcdRenderText,
        bool SubpixelText,
        SKTextEncoding TextEncoding,
        string? FontFeatureSettings,
        string? FontKerning,
        string? FontVariantLigatures,
        string? TypefaceFamilyName,
        SKFontStyleWeight TypefaceWeight,
        SKFontStyleWidth TypefaceWidth,
        SKFontStyleSlant TypefaceSlant);

    private readonly record struct SimpleNaturalTextAdvanceCacheKey(
        int AssetLoaderId,
        int OwnerDocumentId,
        string Text,
        string? FontFamily,
        SvgFontStyle FontStyle,
        SvgFontVariant FontVariant,
        SvgFontWeight FontWeight,
        SvgTextDirection Direction,
        SvgUnicodeBidiMode UnicodeBidi,
        string? Language,
        bool EnableSvgFonts,
        float TextSize,
        SKFontStyleWeight TypefaceWeight,
        SKFontStyleWidth TypefaceWidth,
        SKFontStyleSlant TypefaceSlant,
        bool RightToLeft,
        bool RequiresSyntheticSmallCaps,
        bool UsesBrowserCompatibleRunTypeface);

    private readonly record struct SimpleNaturalCodepointAdvanceCacheKey(
        int AssetLoaderId,
        int OwnerDocumentId,
        string Text,
        string? FontFamily,
        SvgFontStyle FontStyle,
        SvgFontVariant FontVariant,
        SvgFontWeight FontWeight,
        SvgTextDirection Direction,
        SvgUnicodeBidiMode UnicodeBidi,
        string? Language,
        bool EnableSvgFonts,
        float TextSize,
        SKFontStyleWeight TypefaceWeight,
        SKFontStyleWidth TypefaceWidth,
        SKFontStyleSlant TypefaceSlant);

    private readonly record struct NaturalTextAdvanceCacheKey(
        int AssetLoaderId,
        int OwnerDocumentId,
        int AltGlyphId,
        string Text,
        string? FontFamily,
        SvgFontStyle FontStyle,
        SvgFontVariant FontVariant,
        SvgFontWeight FontWeight,
        SvgTextDirection Direction,
        SvgUnicodeBidiMode UnicodeBidi,
        string? Language,
        bool EnableSvgFonts,
        float TextSize,
        bool LcdRenderText,
        bool SubpixelText,
        SKTextEncoding TextEncoding,
        string? FontFeatureSettings,
        string? FontKerning,
        string? FontVariantLigatures,
        string? TypefaceFamilyName,
        SKFontStyleWeight TypefaceWeight,
        SKFontStyleWidth TypefaceWidth,
        SKFontStyleSlant TypefaceSlant,
        bool RightToLeft,
        bool RequiresSyntheticSmallCaps,
        bool UsesBrowserCompatibleRunTypeface);

    private readonly record struct NaturalCodepointAdvanceCacheKey(
        int AssetLoaderId,
        string Text,
        float TextSize,
        bool LcdRenderText,
        bool SubpixelText,
        SKTextEncoding TextEncoding,
        string? FontFeatureSettings,
        string? FontKerning,
        string? FontVariantLigatures,
        string? TypefaceFamilyName,
        SKFontStyleWeight TypefaceWeight,
        SKFontStyleWidth TypefaceWidth,
        SKFontStyleSlant TypefaceSlant,
        bool RightToLeft,
        bool RequiresSyntheticSmallCaps,
        bool UsesBrowserCompatibleRunTypeface);

    private readonly record struct LineStatsCacheKey(
        int AssetLoaderId,
        int OwnerDocumentId,
        int AltGlyphId,
        string Text,
        string? FontFamily,
        SvgFontStyle FontStyle,
        SvgFontVariant FontVariant,
        SvgFontWeight FontWeight,
        SvgFontStretch FontStretch,
        SvgTextDirection Direction,
        SvgUnicodeBidiMode UnicodeBidi,
        string? Language,
        bool EnableSvgFonts,
        float TextSize,
        bool LcdRenderText,
        bool SubpixelText,
        SKTextEncoding TextEncoding,
        string? FontFeatureSettings,
        string? FontKerning,
        string? FontVariantLigatures,
        string? TypefaceFamilyName,
        SKFontStyleWeight TypefaceWeight,
        SKFontStyleWidth TypefaceWidth,
        SKFontStyleSlant TypefaceSlant,
        bool RightToLeft,
        bool RequiresSyntheticSmallCaps,
        bool UsesBrowserCompatibleRunTypeface);

    private readonly record struct RenderedTextLocalBoundsCacheKey(
        int AssetLoaderId,
        string Text,
        float TextSize,
        bool LcdRenderText,
        bool SubpixelText,
        SKTextEncoding TextEncoding,
        SKTextAlign TextAlign,
        string? FontFeatureSettings,
        string? FontKerning,
        string? FontVariantLigatures,
        string? TypefaceFamilyName,
        SKFontStyleWeight TypefaceWeight,
        SKFontStyleWidth TypefaceWidth,
        SKFontStyleSlant TypefaceSlant);

    // Keep flat sequential text preparation behind a swappable boundary so a future
    // Pretext-backed implementation can plug in without taking ownership of SVG placement.
    private interface ISvgPreparedTextEngine
    {
        bool TryPrepareFlatRun(
            SvgTextBase styleSource,
            string text,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader,
            out PreparedFlatTextRun preparedText);

        bool TryPrepareSequentialText(
            IReadOnlyList<SequentialTextRun> runs,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader,
            out PreparedSequentialText preparedText);

        float MeasureAdvance(
            SvgTextBase styleSource,
            string text,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader);

        float MeasureNaturalWidth(
            SvgTextBase styleSource,
            string text,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader);

        PreparedLineStats MeasureLineStats(
            SvgTextBase styleSource,
            string text,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader);

        float[] MeasureNaturalCodepointAdvances(
            SvgTextBase styleSource,
            IReadOnlyList<string> codepoints,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader);

        void ClearCaches();
    }

    private sealed class PreparedFlatTextRun
    {
        public PreparedFlatTextRun(
            SvgTextBase styleSource,
            string text,
            float advance,
            float naturalAdvance,
            float[] naturalCodepointAdvances)
        {
            StyleSource = styleSource;
            Text = text;
            Advance = advance;
            NaturalAdvance = naturalAdvance;
            NaturalCodepointAdvances = naturalCodepointAdvances;
        }

        public SvgTextBase StyleSource { get; }

        public string Text { get; }

        public float Advance { get; }

        public float NaturalAdvance { get; }

        public IReadOnlyList<float> NaturalCodepointAdvances { get; }
    }

    private sealed class PreparedLineStats
    {
        public PreparedLineStats(
            string drawText,
            SKTypeface? typeface,
            float advance,
            SKRect relativeBounds,
            bool usesResolvedRunTypeface)
        {
            DrawText = drawText;
            Typeface = typeface;
            Advance = advance;
            RelativeBounds = relativeBounds;
            UsesResolvedRunTypeface = usesResolvedRunTypeface;
        }

        public string DrawText { get; }

        public SKTypeface? Typeface { get; }

        public float Advance { get; }

        public SKRect RelativeBounds { get; }

        public bool UsesResolvedRunTypeface { get; }
    }

    private sealed record PreparedSequentialRun(
        SvgTextBase StyleSource,
        string Text,
        float Advance);

    private sealed class PreparedSequentialText
    {
        public PreparedSequentialText(PreparedSequentialRun[] runs, float totalAdvance)
        {
            Runs = runs;
            TotalAdvance = totalAdvance;
        }

        public IReadOnlyList<PreparedSequentialRun> Runs { get; }

        public float TotalAdvance { get; }
    }

    private sealed class CurrentSvgPreparedTextEngine : ISvgPreparedTextEngine
    {
        public bool TryPrepareFlatRun(
            SvgTextBase styleSource,
            string text,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader,
            out PreparedFlatTextRun preparedText)
        {
            var naturalCodepointAdvances = MeasureNaturalCodepointAdvancesCore(styleSource, text, SplitCodepointsReadOnly(text), geometryBounds, assetLoader);
            preparedText = new PreparedFlatTextRun(
                styleSource,
                text,
                MeasureTextAdvanceCore(styleSource, text, geometryBounds, assetLoader),
                MeasureNaturalTextAdvanceCore(styleSource, text, geometryBounds, assetLoader),
                naturalCodepointAdvances);
            return true;
        }

        public bool TryPrepareSequentialText(
            IReadOnlyList<SequentialTextRun> runs,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader,
            out PreparedSequentialText preparedText)
        {
            if (runs.Count == 0)
            {
                preparedText = null!;
                return false;
            }

            var preparedRuns = new PreparedSequentialRun[runs.Count];
            var totalAdvance = 0f;
            for (var i = 0; i < runs.Count; i++)
            {
                var run = runs[i];
                var advance = MeasureTextAdvanceCore(run.StyleSource, run.Text, geometryBounds, assetLoader);
                advance += GetSequentialRunBoundaryAdvance(runs, i, geometryBounds);
                preparedRuns[i] = new PreparedSequentialRun(run.StyleSource, run.Text, advance);
                totalAdvance += advance;
            }

            preparedText = new PreparedSequentialText(preparedRuns, totalAdvance);
            return true;
        }

        public float MeasureAdvance(
            SvgTextBase styleSource,
            string text,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader)
        {
            return MeasureTextAdvanceCore(styleSource, text, geometryBounds, assetLoader);
        }

        public float MeasureNaturalWidth(
            SvgTextBase styleSource,
            string text,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader)
        {
            return MeasureNaturalTextAdvanceCore(styleSource, text, geometryBounds, assetLoader);
        }

        public PreparedLineStats MeasureLineStats(
            SvgTextBase styleSource,
            string text,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader)
        {
            return MeasureLineStatsCached(styleSource, text, geometryBounds, assetLoader);
        }

        public float[] MeasureNaturalCodepointAdvances(
            SvgTextBase styleSource,
            IReadOnlyList<string> codepoints,
            SKRect geometryBounds,
            ISvgAssetLoader assetLoader)
        {
            return MeasureNaturalCodepointAdvancesCore(styleSource, text: null, codepoints, geometryBounds, assetLoader);
        }

        public void ClearCaches()
        {
            s_simpleCodepointAdvanceCache.Clear();
            s_simpleNaturalTextAdvanceCache.Clear();
            s_simpleNaturalCodepointAdvanceCache.Clear();
            s_naturalTextAdvanceCache.Clear();
            s_naturalCodepointAdvanceCache.Clear();
            s_renderedTextLocalBoundsCache.Clear();
            s_lineStatsCache.Clear();
        }
    }

    private static readonly ISvgPreparedTextEngine s_preparedTextEngine = new CurrentSvgPreparedTextEngine();

    private static bool TryPrepareFlatTextRun(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out PreparedFlatTextRun? preparedText)
    {
        if (!s_preparedTextEngine.TryPrepareFlatRun(svgTextBase, text, geometryBounds, assetLoader, out var prepared))
        {
            preparedText = null;
            return false;
        }

        preparedText = prepared;
        return true;
    }

    private static bool TryPrepareSequentialTextRuns(
        SvgTextBase svgTextBase,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool trimLeadingWhitespaceAtStart,
        out PreparedSequentialText? preparedText)
    {
        preparedText = null;

        if (HasPreparedSequentialTextContainerBarriers(svgTextBase) ||
            !TryCollectSequentialTextRuns(svgTextBase, requireAnchorContent: false, IsTextReferenceRenderingEnabled(assetLoader), trimLeadingWhitespaceAtStart, out var runs))
        {
            return false;
        }

        return TryPrepareSequentialTextRuns(runs, geometryBounds, assetLoader, out preparedText);
    }

    private static bool TryPrepareSequentialTextRuns(
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out PreparedSequentialText? preparedText)
    {
        if (!CanPrepareSequentialTextRuns(runs, geometryBounds, assetLoader) ||
            !s_preparedTextEngine.TryPrepareSequentialText(runs, geometryBounds, assetLoader, out var prepared) ||
            prepared.Runs.Count != runs.Count)
        {
            preparedText = null;
            return false;
        }

        preparedText = prepared;
        return true;
    }

    private static PreparedLineStats MeasureLineStats(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        return s_preparedTextEngine.MeasureLineStats(svgTextBase, text, geometryBounds, assetLoader);
    }

    private static PreparedLineStats MeasureLineStatsCached(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (string.IsNullOrEmpty(text))
        {
            return MeasureLineStatsCore(svgTextBase, text, geometryBounds, assetLoader);
        }

        var paint = CreateTextMetricsPaint(svgTextBase, geometryBounds);
        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (string.IsNullOrEmpty(fallbackText) ||
            !TryCreateLineStatsCacheKey(svgTextBase, fallbackText, paint, assetLoader, out var cacheKey))
        {
            return MeasureLineStatsCore(svgTextBase, text, geometryBounds, assetLoader);
        }

        if (TryGetCachedLineStats(cacheKey, out var cachedStats))
        {
            return cachedStats;
        }

        var stats = MeasureLineStatsCore(svgTextBase, text, geometryBounds, assetLoader);
        CacheLineStats(cacheKey, stats);
        return stats;
    }

    private static bool CanPrepareSequentialTextRuns(
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (runs.Count == 0)
        {
            return false;
        }

        for (var i = 0; i < runs.Count; i++)
        {
            if (!CanPrepareSequentialTextRun(runs[i], geometryBounds, assetLoader))
            {
                return false;
            }
        }

        return true;
    }

    private static bool CanPrepareSequentialTextRun(
        SequentialTextRun run,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool ignoreOwnTextLength = false)
    {
        if (IsVerticalWritingMode(run.StyleSource) ||
            (!ignoreOwnTextLength && HasOwnTextLengthAdjustment(run.StyleSource)))
        {
            return false;
        }

        return CanUseSkiaTextMetrics(run.StyleSource, run.Text, geometryBounds, assetLoader);
    }

    private static void ClearPreparedTextCaches()
    {
        s_preparedTextEngine.ClearCaches();
    }
}

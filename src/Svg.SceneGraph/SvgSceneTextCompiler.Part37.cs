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

    private static bool IsCursiveTrackingCodepoint(string codepoint)
    {
        if (string.IsNullOrEmpty(codepoint))
        {
            return false;
        }

        var scalar = char.ConvertToUtf32(codepoint, 0);
        return IsCursiveTrackingScalar(scalar);
    }

    private static bool IsCursiveTrackingScalar(int scalar)
    {
        return scalar switch
        {
            >= 0x0600 and <= 0x06FF => true, // Arabic
            >= 0x0750 and <= 0x077F => true, // Arabic Supplement
            >= 0x0870 and <= 0x089F => true, // Arabic Extended-B
            >= 0x08A0 and <= 0x08FF => true, // Arabic Extended-A
            >= 0x0700 and <= 0x074F => true, // Syriac
            >= 0x07C0 and <= 0x07FF => true, // NKo
            >= 0x0840 and <= 0x085F => true, // Mandaic
            >= 0x1800 and <= 0x18AF => true, // Mongolian
            >= 0xA840 and <= 0xA87F => true, // Phags-pa
            _ => false
        };
    }

    private static bool IsEmojiPresentationCodepoint(string codepoint)
    {
        if (string.IsNullOrEmpty(codepoint))
        {
            return false;
        }

        var scalar = char.ConvertToUtf32(codepoint, 0);
        return IsEmojiPresentationScalar(scalar);
    }

    private static bool IsEmojiPresentationScalar(int scalar)
    {
        return scalar switch
        {
            >= 0x1F000 and <= 0x1FAFF => true,
            >= 0x2600 and <= 0x27BF => true,
            _ => false
        };
    }

    private static bool TryReadNextScalar(string text, ref int charIndex, out int scalar)
    {
        if (charIndex >= text.Length)
        {
            scalar = 0;
            return false;
        }

        var start = charIndex++;
        if (charIndex < text.Length && char.IsHighSurrogate(text[start]) && char.IsLowSurrogate(text[charIndex]))
        {
            scalar = char.ConvertToUtf32(text[start], text[charIndex]);
            charIndex++;
            return true;
        }

        scalar = text[start];
        return true;
    }

    private static bool IsRightToLeftWritingModeValue(string? writingMode)
    {
        if (string.IsNullOrWhiteSpace(writingMode))
        {
            return false;
        }

        var value = writingMode.AsSpan().Trim();
        return value.Equals("rl".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
               value.Equals("rl-tb".AsSpan(), StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsValidPositiveAdvance(float advance)
    {
        return !float.IsNaN(advance) && !float.IsInfinity(advance) && advance > 0f;
    }

    private static bool IsWhitespaceOnlyText(string text)
    {
        for (var i = 0; i < text.Length; i++)
        {
            if (!char.IsWhiteSpace(text, i))
            {
                return false;
            }
        }

        return text.Length > 0;
    }

    private static IReadOnlyList<string> SplitCodepointsReadOnly(string text)
    {
        if (string.IsNullOrEmpty(text))
        {
            return Array.Empty<string>();
        }

        if (s_splitCodepointCache.TryGetValue(text, out var cachedCodepoints))
        {
            return cachedCodepoints;
        }

        var codepoints = SplitCodepointsUncached(text);
        var codepointArray = codepoints.Count == 0 ? Array.Empty<string>() : codepoints.ToArray();
        CacheSplitCodepointText(codepointArray, text);
        s_splitCodepointCache.TryAdd(text, codepointArray);
        TrimSplitCodepointCacheIfNeeded();
        return codepointArray;
    }

    private static List<string> SplitCodepoints(string text)
    {
        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0)
        {
            return [];
        }

        var list = new List<string>(codepoints);
        return list;
    }

    private static List<string> SplitCodepointsUncached(string text)
    {
        var codepoints = new List<string>(text.Length);
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            codepoints.Add(codepoint);
        }

        return codepoints;
    }

    private static void TrimSplitCodepointCacheIfNeeded()
    {
        if (s_splitCodepointCache.Count > SplitCodepointCacheLimit)
        {
            s_splitCodepointCache.Clear();
        }
    }

    private static void CacheSplitCodepointText(IReadOnlyList<string> codepoints, string text)
    {
        if (codepoints.Count == 0 ||
            s_splitCodepointTextCache.TryGetValue(codepoints, out _))
        {
            return;
        }

        lock (s_splitCodepointTextCacheLock)
        {
            if (!s_splitCodepointTextCache.TryGetValue(codepoints, out _))
            {
                s_splitCodepointTextCache.Add(codepoints, new SplitCodepointTextCacheEntry(text));
            }
        }
    }

    private static string GetSplitCodepointTextOrConcat(IReadOnlyList<string> codepoints)
    {
        return s_splitCodepointTextCache.TryGetValue(codepoints, out var entry)
            ? entry.Text
            : string.Concat(codepoints);
    }

    private static float[] MeasureNaturalCodepointAdvances(
        SvgTextBase svgTextBase,
        IReadOnlyList<string> codepoints,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        return s_preparedTextEngine.MeasureNaturalCodepointAdvances(svgTextBase, codepoints, geometryBounds, assetLoader);
    }

    private static float[] MeasureNaturalCodepointAdvances(
        SvgTextBase svgTextBase,
        string text,
        IReadOnlyList<string> codepoints,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        return MeasureNaturalCodepointAdvancesCore(svgTextBase, text, codepoints, geometryBounds, assetLoader);
    }

    private static bool TryMeasureNaturalCodepointAdvancesFromSimpleShapedRun(
        SvgTextBase svgTextBase,
        string text,
        IReadOnlyList<string> codepoints,
        SKRect geometryBounds,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        bool isRightToLeft,
        bool requiresSyntheticSmallCaps,
        bool usesBrowserCompatibleRunTypeface,
        out float[] advances)
    {
        advances = Array.Empty<float>();
        if (codepoints.Count <= 1)
        {
            return false;
        }

        if (isRightToLeft ||
            ContainsMixedStrongDirections(text) ||
            requiresSyntheticSmallCaps ||
            usesBrowserCompatibleRunTypeface ||
            !IsSimpleCodepointAdvanceShapingText(codepoints))
        {
            return false;
        }

        if (!CanUseSkiaTextMetrics(svgTextBase, text, paint, assetLoader))
        {
            return false;
        }

        if (!TryCreateSingleRunShapingPaint(text, paint, assetLoader, out var shapingPaint) ||
            !TryShapeCodepointRun(text, shapingPaint, assetLoader, out var shapedRun))
        {
            return false;
        }

        if (!TryExtractSimpleShapedRunClusterAdvances(codepoints, shapedRun, out var runAdvances))
        {
            return false;
        }

        return TryCreatePrefixEquivalentSimpleRunAdvances(
            svgTextBase,
            codepoints,
            geometryBounds,
            runAdvances,
            shapedRun.Advance,
            shapingPaint,
            assetLoader,
            out advances);
    }

    private static bool TryMeasureNaturalCodepointAdvancesFromClusteredShapedRun(
        string text,
        IReadOnlyList<string> codepoints,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        bool isRightToLeft,
        bool requiresSyntheticSmallCaps,
        bool usesBrowserCompatibleRunTypeface,
        out float[] advances)
    {
        advances = Array.Empty<float>();
        if (string.IsNullOrEmpty(text) ||
            codepoints.Count <= 1 ||
            isRightToLeft ||
            requiresSyntheticSmallCaps ||
            usesBrowserCompatibleRunTypeface ||
            !MayNeedClusteredNaturalCodepointAdvances(codepoints))
        {
            return false;
        }

        if (!TryCreateSingleRunShapingPaint(text, paint, assetLoader, out var shapingPaint) ||
            !TryShapeCodepointRun(text, shapingPaint, assetLoader, out var shapedRun) ||
            !TryExtractClusteredShapedRunAdvances(text, codepoints, shapedRun, out advances))
        {
            advances = Array.Empty<float>();
            return false;
        }

        return true;
    }

    private static bool MayNeedClusteredNaturalCodepointAdvances(IReadOnlyList<string> codepoints)
    {
        for (var i = 0; i < codepoints.Count; i++)
        {
            var codepoint = codepoints[i];
            if (string.IsNullOrEmpty(codepoint))
            {
                continue;
            }

            if (codepoint.Length != 1)
            {
                return true;
            }

            var scalar = char.ConvertToUtf32(codepoint, 0);
            if (scalar > 0x024F)
            {
                return true;
            }

            var category = CharUnicodeInfo.GetUnicodeCategory(codepoint, 0);
            if (category is UnicodeCategory.NonSpacingMark
                or UnicodeCategory.SpacingCombiningMark
                or UnicodeCategory.EnclosingMark
                or UnicodeCategory.Format
                or UnicodeCategory.Surrogate)
            {
                return true;
            }
        }

        return false;
    }

    private static bool TryGetCachedNaturalCodepointAdvances(
        NaturalCodepointAdvanceCacheKey cacheKey,
        out float[] advances)
    {
        if (s_naturalCodepointAdvanceCache.TryGetValue(cacheKey, out var cachedAdvances))
        {
            advances = cachedAdvances;
            return true;
        }

        advances = Array.Empty<float>();
        return false;
    }

    private static void CacheNaturalCodepointAdvances(
        NaturalCodepointAdvanceCacheKey cacheKey,
        float[] advances)
    {
        s_naturalCodepointAdvanceCache.TryAdd(cacheKey, advances);
        TrimNaturalCodepointAdvanceCacheIfNeeded();
    }

    private static NaturalCodepointAdvanceCacheKey CreateNaturalCodepointAdvanceCacheKey(
        ISvgAssetLoader assetLoader,
        string text,
        SKPaint paint,
        bool isRightToLeft,
        bool requiresSyntheticSmallCaps,
        bool usesBrowserCompatibleRunTypeface)
    {
        return new NaturalCodepointAdvanceCacheKey(
            RuntimeHelpers.GetHashCode(assetLoader),
            text,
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

    private static bool TryCreateSingleRunShapingPaint(
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out SKPaint shapingPaint)
    {
        shapingPaint = paint.Clone();

        if (assetLoader is ISvgTextRunTypefaceResolver runTypefaceResolver)
        {
            var runTypeface = runTypefaceResolver.FindRunTypeface(text, shapingPaint);
            if (runTypeface is not null)
            {
                shapingPaint.Typeface = runTypeface;
                return true;
            }
        }

        var spans = assetLoader.FindTypefaces(text, shapingPaint);
        if (spans.Count != 1 || spans[0].Text.Length != text.Length)
        {
            return false;
        }

        if (spans[0].Typeface is { } typeface)
        {
            shapingPaint.Typeface = typeface;
        }

        return shapingPaint.Typeface is not null;
    }

    private static bool TryCreateSingleSpanShapingPaint(
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out SKPaint shapingPaint)
    {
        shapingPaint = paint;
        var spans = assetLoader.FindTypefaces(text, paint);
        if (spans.Count != 1 || spans[0].Text.Length != text.Length)
        {
            return false;
        }

        shapingPaint = paint.Clone();
        if (spans[0].Typeface is { } typeface)
        {
            shapingPaint.Typeface = typeface;
        }

        return shapingPaint.Typeface is not null;
    }

    private static bool TryShapeCodepointRun(
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out ShapedGlyphRun shapedRun)
    {
        if (assetLoader is ISvgTextDirectedGlyphRunResolver directedGlyphRunResolver)
        {
            return directedGlyphRunResolver.TryShapeGlyphRun(text, paint, rightToLeft: false, out shapedRun);
        }

        if (assetLoader is ISvgTextGlyphRunResolver glyphRunResolver)
        {
            return glyphRunResolver.TryShapeGlyphRun(text, paint, out shapedRun);
        }

        shapedRun = default;
        return false;
    }

    private static bool TryExtractSimpleShapedRunClusterAdvances(
        IReadOnlyList<string> codepoints,
        ShapedGlyphRun shapedRun,
        out float[] runAdvances)
    {
        runAdvances = Array.Empty<float>();
        if (shapedRun.Glyphs.Length == 0 ||
            shapedRun.Points.Length != shapedRun.Glyphs.Length ||
            shapedRun.Clusters.Length != shapedRun.Glyphs.Length)
        {
            return false;
        }

        var codepointCharOffsets = new int[codepoints.Count + 1];
        var charIndex = 0;
        for (var i = 0; i < codepoints.Count; i++)
        {
            codepointCharOffsets[i] = charIndex;
            charIndex += codepoints[i].Length;
        }

        codepointCharOffsets[codepoints.Count] = charIndex;

        runAdvances = new float[codepoints.Count];
        var glyphIndex = 0;
        for (var codepointIndex = 0; codepointIndex < codepoints.Count; codepointIndex++)
        {
            if (glyphIndex >= shapedRun.Glyphs.Length)
            {
                runAdvances = Array.Empty<float>();
                return false;
            }

            var clusterStart = shapedRun.Clusters[glyphIndex];
            if (clusterStart != codepointCharOffsets[codepointIndex])
            {
                runAdvances = Array.Empty<float>();
                return false;
            }

            var clusterPointX = shapedRun.Points[glyphIndex].X;
            glyphIndex++;
            while (glyphIndex < shapedRun.Glyphs.Length && shapedRun.Clusters[glyphIndex] == clusterStart)
            {
                glyphIndex++;
            }

            var nextPointX = glyphIndex < shapedRun.Points.Length
                ? shapedRun.Points[glyphIndex].X
                : shapedRun.Advance;
            var advance = Math.Max(0f, nextPointX - clusterPointX);
            runAdvances[codepointIndex] = advance;
        }

        if (glyphIndex != shapedRun.Glyphs.Length)
        {
            runAdvances = Array.Empty<float>();
            return false;
        }

        return true;
    }

    private static bool TryExtractClusteredShapedRunAdvances(
        string text,
        IReadOnlyList<string> codepoints,
        ShapedGlyphRun shapedRun,
        out float[] advances)
    {
        advances = Array.Empty<float>();
        if (shapedRun.Glyphs.Length == 0 ||
            shapedRun.Points.Length != shapedRun.Glyphs.Length ||
            shapedRun.Clusters.Length != shapedRun.Glyphs.Length)
        {
            return false;
        }

        var resolver = SvgDefaultTextBoundaryResolver.Instance;
        var clusterStarts = new SortedSet<int>(resolver.GetGraphemeClusterStartCharIndexes(text));
        clusterStarts.Add(text.Length);
        var codepointCharOffsets = new int[codepoints.Count + 1];
        var charIndex = 0;
        for (var i = 0; i < codepoints.Count; i++)
        {
            codepointCharOffsets[i] = charIndex;
            charIndex += codepoints[i].Length;
        }

        codepointCharOffsets[codepoints.Count] = charIndex;
        if (charIndex != text.Length)
        {
            return false;
        }

        advances = new float[codepoints.Count];
        var glyphIndex = 0;
        var emittedCluster = false;
        var hasNonTrivialCluster = false;
        for (var codepointIndex = 0; codepointIndex < codepoints.Count; codepointIndex++)
        {
            var clusterStart = codepointCharOffsets[codepointIndex];
            if (!clusterStarts.Contains(clusterStart))
            {
                hasNonTrivialCluster = true;
                continue;
            }

            var view = clusterStarts.GetViewBetween(clusterStart + 1, text.Length);
            if (view.Count == 0)
            {
                return false;
            }

            var clusterEnd = view.Min;
            if (!TryFindShapedClusterAdvance(shapedRun, clusterStart, clusterEnd, ref glyphIndex, out var clusterAdvance))
            {
                return false;
            }

            if (IsValidPositiveAdvance(clusterAdvance))
            {
                advances[codepointIndex] = clusterAdvance;
                emittedCluster = true;
            }

            var nextCodepointEnd = codepointCharOffsets[Math.Min(codepoints.Count, codepointIndex + 1)];
            if (clusterEnd > nextCodepointEnd || clusterAdvance <= 0f)
            {
                hasNonTrivialCluster = true;
            }
        }

        return emittedCluster && hasNonTrivialCluster;
    }
}

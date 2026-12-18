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

    private static bool TryFindShapedClusterAdvance(
        ShapedGlyphRun shapedRun,
        int clusterStart,
        int clusterEnd,
        ref int glyphIndex,
        out float advance)
    {
        advance = 0f;
        while (glyphIndex < shapedRun.Clusters.Length && shapedRun.Clusters[glyphIndex] < clusterStart)
        {
            glyphIndex++;
        }

        if (glyphIndex >= shapedRun.Clusters.Length || shapedRun.Clusters[glyphIndex] >= clusterEnd)
        {
            return true;
        }

        var firstGlyphIndex = glyphIndex;
        var clusterPointX = shapedRun.Points[firstGlyphIndex].X;
        while (glyphIndex < shapedRun.Clusters.Length &&
               shapedRun.Clusters[glyphIndex] >= clusterStart &&
               shapedRun.Clusters[glyphIndex] < clusterEnd)
        {
            glyphIndex++;
        }

        var nextPointX = glyphIndex < shapedRun.Points.Length
            ? shapedRun.Points[glyphIndex].X
            : shapedRun.Advance;
        advance = Math.Max(0f, nextPointX - clusterPointX);
        return true;
    }

    private static bool TryCreatePrefixEquivalentSimpleRunAdvances(
        SvgTextBase svgTextBase,
        IReadOnlyList<string> codepoints,
        SKRect geometryBounds,
        IReadOnlyList<float> runAdvances,
        float totalAdvance,
        SKPaint shapingPaint,
        ISvgAssetLoader assetLoader,
        out float[] advances)
    {
        advances = Array.Empty<float>();
        if (codepoints.Count == 0 || runAdvances.Count != codepoints.Count)
        {
            return false;
        }

        var cache = new SimpleRunCodepointAdvanceCache();
        var prefixEquivalentAdvances = new float[codepoints.Count];
        var accumulatedAdvance = 0f;
        var previousRunDelta = 0f;

        for (var i = 0; i < codepoints.Count; i++)
        {
            if (!TryMeasureSimpleRunCodepointAdvance(codepoints[i], shapingPaint, assetLoader, ref cache, out var isolatedAdvance))
            {
                return false;
            }

            var prefixEquivalentAdvance = isolatedAdvance + previousRunDelta;
            if (!IsValidPositiveAdvance(prefixEquivalentAdvance))
            {
                prefixEquivalentAdvance = 0f;
            }

            prefixEquivalentAdvances[i] = prefixEquivalentAdvance;
            accumulatedAdvance += prefixEquivalentAdvance;
            previousRunDelta = runAdvances[i] - isolatedAdvance;
        }

        const float epsilon = 0.01f;
        if (Math.Abs(previousRunDelta) > epsilon || Math.Abs(accumulatedAdvance - totalAdvance) > epsilon)
        {
            return false;
        }

        if (!HasMatchingSampledPrefixMeasurements(svgTextBase, codepoints, geometryBounds, assetLoader, prefixEquivalentAdvances))
        {
            return false;
        }

        advances = prefixEquivalentAdvances;
        return true;
    }

    private static bool HasMatchingSampledPrefixMeasurements(
        SvgTextBase svgTextBase,
        IReadOnlyList<string> codepoints,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        IReadOnlyList<float> advances)
    {
        if (codepoints.Count == 0 || advances.Count != codepoints.Count)
        {
            return false;
        }

        const float epsilon = 0.05f;
        var firstWhitespaceIndex = -1;
        var lastWhitespaceIndex = -1;
        if (codepoints.Count > 8)
        {
            FindPrefixValidationWhitespaceIndices(codepoints, out firstWhitespaceIndex, out lastWhitespaceIndex);
        }

        var builder = new StringBuilder();
        var accumulatedAdvance = 0f;
        var previousSampleIndex = -1;
        var validatedSampleCount = 0;

        for (var i = 0; i < codepoints.Count; i++)
        {
            builder.Append(codepoints[i]);
            accumulatedAdvance += advances[i];

            if (!ShouldValidatePrefixAtIndex(i, codepoints.Count, firstWhitespaceIndex, lastWhitespaceIndex) ||
                i == previousSampleIndex)
            {
                continue;
            }

            var measuredAdvance = MeasureNaturalTextAdvance(svgTextBase, builder.ToString(), geometryBounds, assetLoader);
            if (Math.Abs(measuredAdvance - accumulatedAdvance) > epsilon)
            {
                return false;
            }

            previousSampleIndex = i;
            validatedSampleCount++;
        }

        return validatedSampleCount > 0;
    }

    private static void FindPrefixValidationWhitespaceIndices(
        IReadOnlyList<string> codepoints,
        out int firstWhitespaceIndex,
        out int lastWhitespaceIndex)
    {
        firstWhitespaceIndex = -1;
        lastWhitespaceIndex = -1;

        for (var i = 0; i < codepoints.Count; i++)
        {
            if (IsWhitespaceCodepoint(codepoints[i]))
            {
                firstWhitespaceIndex = i;
                break;
            }
        }

        for (var i = codepoints.Count - 1; i >= 0; i--)
        {
            if (IsWhitespaceCodepoint(codepoints[i]))
            {
                lastWhitespaceIndex = i;
                break;
            }
        }
    }

    private static bool ShouldValidatePrefixAtIndex(
        int index,
        int count,
        int firstWhitespaceIndex,
        int lastWhitespaceIndex)
    {
        if (count <= 8)
        {
            return true;
        }

        return index == 0 ||
               index == 1 ||
               index == count / 2 ||
               index == count - 2 ||
               index == count - 1 ||
               index == firstWhitespaceIndex ||
               index == lastWhitespaceIndex;
    }

    private static bool TryMeasureSimpleRunCodepointAdvance(
        string codepoint,
        SKPaint shapingPaint,
        ISvgAssetLoader assetLoader,
        ref SimpleRunCodepointAdvanceCache cache,
        out float advance)
    {
        if (cache.TryGetValue(codepoint, out advance))
        {
            return true;
        }

        var cacheKey = CreateSimpleCodepointAdvanceCacheKey(assetLoader, codepoint, shapingPaint);
        if (s_simpleCodepointAdvanceCache.TryGetValue(cacheKey, out advance))
        {
            cache.Set(codepoint, advance);
            return true;
        }

        var bounds = new SKRect();
        advance = assetLoader.MeasureText(codepoint, shapingPaint, ref bounds);
        advance = EnsureWhitespaceAdvance(codepoint, shapingPaint, assetLoader, advance);
        if (!IsValidPositiveAdvance(advance))
        {
            advance = 0f;
        }

        cache.Set(codepoint, advance);
        s_simpleCodepointAdvanceCache.TryAdd(cacheKey, advance);
        TrimSimpleCodepointAdvanceCacheIfNeeded();
        return true;
    }

    private struct SimpleRunCodepointAdvanceCache
    {
        private string? _key0;
        private string? _key1;
        private string? _key2;
        private string? _key3;
        private string? _key4;
        private string? _key5;
        private string? _key6;
        private string? _key7;
        private float _value0;
        private float _value1;
        private float _value2;
        private float _value3;
        private float _value4;
        private float _value5;
        private float _value6;
        private float _value7;
        private Dictionary<string, float>? _overflow;

        public bool TryGetValue(string key, out float value)
        {
            if (string.Equals(_key0, key, StringComparison.Ordinal))
            {
                value = _value0;
                return true;
            }

            if (string.Equals(_key1, key, StringComparison.Ordinal))
            {
                value = _value1;
                return true;
            }

            if (string.Equals(_key2, key, StringComparison.Ordinal))
            {
                value = _value2;
                return true;
            }

            if (string.Equals(_key3, key, StringComparison.Ordinal))
            {
                value = _value3;
                return true;
            }

            if (string.Equals(_key4, key, StringComparison.Ordinal))
            {
                value = _value4;
                return true;
            }

            if (string.Equals(_key5, key, StringComparison.Ordinal))
            {
                value = _value5;
                return true;
            }

            if (string.Equals(_key6, key, StringComparison.Ordinal))
            {
                value = _value6;
                return true;
            }

            if (string.Equals(_key7, key, StringComparison.Ordinal))
            {
                value = _value7;
                return true;
            }

            if (_overflow is not null && _overflow.TryGetValue(key, out value))
            {
                return true;
            }

            value = 0f;
            return false;
        }

        public void Set(string key, float value)
        {
            if (TrySetInline(key, value))
            {
                return;
            }

            _overflow ??= new Dictionary<string, float>(StringComparer.Ordinal);
            _overflow[key] = value;
        }

        private bool TrySetInline(string key, float value)
        {
            if (_key0 is null || string.Equals(_key0, key, StringComparison.Ordinal))
            {
                _key0 = key;
                _value0 = value;
                return true;
            }

            if (_key1 is null || string.Equals(_key1, key, StringComparison.Ordinal))
            {
                _key1 = key;
                _value1 = value;
                return true;
            }

            if (_key2 is null || string.Equals(_key2, key, StringComparison.Ordinal))
            {
                _key2 = key;
                _value2 = value;
                return true;
            }

            if (_key3 is null || string.Equals(_key3, key, StringComparison.Ordinal))
            {
                _key3 = key;
                _value3 = value;
                return true;
            }

            if (_key4 is null || string.Equals(_key4, key, StringComparison.Ordinal))
            {
                _key4 = key;
                _value4 = value;
                return true;
            }

            if (_key5 is null || string.Equals(_key5, key, StringComparison.Ordinal))
            {
                _key5 = key;
                _value5 = value;
                return true;
            }

            if (_key6 is null || string.Equals(_key6, key, StringComparison.Ordinal))
            {
                _key6 = key;
                _value6 = value;
                return true;
            }

            if (_key7 is null || string.Equals(_key7, key, StringComparison.Ordinal))
            {
                _key7 = key;
                _value7 = value;
                return true;
            }

            return false;
        }
    }

    private static SimpleCodepointAdvanceCacheKey CreateSimpleCodepointAdvanceCacheKey(
        ISvgAssetLoader assetLoader,
        string codepoint,
        SKPaint shapingPaint)
    {
        return new SimpleCodepointAdvanceCacheKey(
            RuntimeHelpers.GetHashCode(assetLoader),
            codepoint,
            shapingPaint.TextSize,
            shapingPaint.LcdRenderText,
            shapingPaint.SubpixelText,
            shapingPaint.TextEncoding,
            shapingPaint.FontFeatureSettings,
            shapingPaint.FontKerning,
            shapingPaint.FontVariantLigatures,
            shapingPaint.Typeface?.FamilyName,
            shapingPaint.Typeface?.FontWeight ?? SKFontStyleWeight.Normal,
            shapingPaint.Typeface?.FontWidth ?? SKFontStyleWidth.Normal,
            shapingPaint.Typeface?.FontSlant ?? SKFontStyleSlant.Upright);
    }

    private static void TrimSimpleCodepointAdvanceCacheIfNeeded()
    {
        if (s_simpleCodepointAdvanceCache.Count > SimpleCodepointAdvanceCacheLimit)
        {
            s_simpleCodepointAdvanceCache.Clear();
        }
    }

    private static void TrimNaturalCodepointAdvanceCacheIfNeeded()
    {
        if (s_naturalCodepointAdvanceCache.Count > NaturalCodepointAdvanceCacheLimit)
        {
            s_naturalCodepointAdvanceCache.Clear();
        }
    }

    private static bool IsSimpleCodepointAdvanceShapingText(IReadOnlyList<string> codepoints)
    {
        for (var i = 0; i < codepoints.Count; i++)
        {
            if (!IsSimpleCodepointAdvanceShapingCodepoint(codepoints[i]))
            {
                return false;
            }
        }

        return true;
    }

    private static bool IsSimpleCodepointAdvanceShapingCodepoint(string codepoint)
    {
        if (string.IsNullOrEmpty(codepoint))
        {
            return false;
        }

        var scalar = char.ConvertToUtf32(codepoint, 0);
        if (char.IsWhiteSpace(codepoint, 0))
        {
            return true;
        }

        if (scalar > 0x024F)
        {
            return false;
        }

        if (char.IsControl(codepoint, 0))
        {
            return false;
        }

        return CharUnicodeInfo.GetUnicodeCategory(codepoint, 0) is not UnicodeCategory.NonSpacingMark
            and not UnicodeCategory.SpacingCombiningMark
            and not UnicodeCategory.EnclosingMark
            and not UnicodeCategory.Format
            and not UnicodeCategory.Surrogate
            and not UnicodeCategory.OtherNotAssigned;
    }

    private static float MeasureContextualWhitespaceAdvance(
        SvgTextBase svgTextBase,
        string prefixText,
        string whitespaceCodepoint,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        const string sentinel = "x";
        var withWhitespace = prefixText + whitespaceCodepoint + sentinel;
        var withoutWhitespace = prefixText + sentinel;
        var withWhitespaceAdvance = MeasureNaturalTextAdvance(svgTextBase, withWhitespace, geometryBounds, assetLoader);
        var withoutWhitespaceAdvance = MeasureNaturalTextAdvance(svgTextBase, withoutWhitespace, geometryBounds, assetLoader);
        return withWhitespaceAdvance - withoutWhitespaceAdvance;
    }

    private static float GetPositionedDecorationsAdvance(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (placements.Length == 0)
        {
            return 0f;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0 || codepoints.Count != placements.Length)
        {
            return 0f;
        }

        var advances = MeasureNaturalCodepointAdvances(svgTextBase, text, codepoints, geometryBounds, assetLoader);
        var lastIndex = advances.Length - 1;
        var start = TransformDecorationPoint(placements[0], 0f, 0f);
        var end = TransformDecorationPoint(placements[lastIndex], advances[lastIndex], 0f);
        if (placements[0].RotationDegrees == 0f && placements[lastIndex].RotationDegrees == 0f)
        {
            return Math.Max(0f, end.X - start.X);
        }

        var totalAdvance = 0f;
        for (var i = 0; i < placements.Length - 1; i++)
        {
            totalAdvance += Math.Max(0f, placements[i + 1].Point.X - placements[i].Point.X);
        }

        return totalAdvance + Math.Max(0f, advances[lastIndex] * placements[lastIndex].ScaleX);
    }

    private static float EnsureWhitespaceAdvance(string text, SKPaint paint, ISvgAssetLoader assetLoader, float candidateAdvance)
    {
        if (!IsWhitespaceOnlyText(text))
        {
            return candidateAdvance;
        }

        var minimumReasonableAdvance = Math.Max(1f, paint.TextSize * 0.2f);
        if (candidateAdvance >= minimumReasonableAdvance)
        {
            return candidateAdvance;
        }

        var bounds = new SKRect();
        var sentinelAdvance = assetLoader.MeasureText("x" + text + "x", paint, ref bounds);
        bounds = new SKRect();
        var baselineAdvance = assetLoader.MeasureText("xx", paint, ref bounds);
        return Math.Max(candidateAdvance, sentinelAdvance - baselineAdvance);
    }

    private static bool TryCreateAlignedCodepointPlacements(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect geometryBounds,
        SKTextAlign textAlign,
        ISvgAssetLoader assetLoader,
        float[]? explicitRotations,
        out PositionedCodepointPlacement[] placements,
        out float totalAdvance)
    {
        return TryCreateAlignedCodepointPlacements(
            svgTextBase,
            text,
            anchorX,
            anchorY,
            geometryBounds,
            textAlign,
            assetLoader,
            explicitRotations,
            out placements,
            out totalAdvance,
            out _,
            out _);
    }
}

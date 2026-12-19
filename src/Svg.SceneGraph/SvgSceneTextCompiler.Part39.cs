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
        out float totalAdvance,
        out IReadOnlyList<string>? codepoints,
        out float[]? naturalAdvances)
    {
        placements = Array.Empty<PositionedCodepointPlacement>();
        totalAdvance = 0f;
        codepoints = null;
        naturalAdvances = null;
        var isVertical = IsVerticalWritingMode(svgTextBase);
        var hasExplicitRotationValues = explicitRotations is { Length: > 0 };

        if (string.IsNullOrEmpty(text) || (!hasExplicitRotationValues && !HasPerGlyphLayoutAdjustments(svgTextBase, text) && !isVertical))
        {
            return false;
        }

        var resolvedCodepoints = SplitCodepointsReadOnly(text);
        if (resolvedCodepoints.Count == 0)
        {
            return false;
        }

        codepoints = resolvedCodepoints;
        var hasEffectiveSpacingAdjustments = HasEffectiveSpacingAdjustments(svgTextBase, resolvedCodepoints);

        naturalAdvances = MeasureNaturalCodepointAdvances(svgTextBase, text, resolvedCodepoints, geometryBounds, assetLoader);
        var letterSpacingUnit = svgTextBase.LetterSpacing;
        var wordSpacingUnit = svgTextBase.WordSpacing;
        var hasLetterSpacingAdjustment = HasSpacingAdjustment(letterSpacingUnit) && !SuppressesLetterSpacingForRun(resolvedCodepoints);
        var hasWordSpacingAdjustment = HasSpacingAdjustment(wordSpacingUnit);
        var letterSpacingIsPercentage = hasLetterSpacingAdjustment && letterSpacingUnit.Type == SvgUnitType.Percentage;
        var wordSpacingIsPercentage = hasWordSpacingAdjustment && wordSpacingUnit.Type == SvgUnitType.Percentage;
        var fixedLetterSpacing = hasLetterSpacingAdjustment && !letterSpacingIsPercentage
            ? letterSpacingUnit.ToDeviceValue(UnitRenderingType.Horizontal, svgTextBase, geometryBounds)
            : 0f;
        var fixedWordSpacing = hasWordSpacingAdjustment && !wordSpacingIsPercentage
            ? wordSpacingUnit.ToDeviceValue(UnitRenderingType.Horizontal, svgTextBase, geometryBounds)
            : 0f;
        var naturalLength = 0f;
        for (var i = 0; i < resolvedCodepoints.Count; i++)
        {
            naturalLength += naturalAdvances[i];
            if (i < resolvedCodepoints.Count - 1)
            {
                if (hasLetterSpacingAdjustment && SupportsLetterSpacing(resolvedCodepoints[i]))
                {
                    naturalLength += letterSpacingIsPercentage
                        ? ResolveSpacingValue(svgTextBase, letterSpacingUnit, geometryBounds, naturalAdvances[i])
                        : fixedLetterSpacing;
                }

                if (hasWordSpacingAdjustment && IsWhitespaceCodepoint(resolvedCodepoints[i]))
                {
                    naturalLength += wordSpacingIsPercentage
                        ? ResolveSpacingValue(svgTextBase, wordSpacingUnit, geometryBounds, naturalAdvances[i])
                        : fixedWordSpacing;
                }
            }
        }

        var specifiedLength = TryGetOwnTextLength(svgTextBase, geometryBounds, isVertical, out var ownSpecifiedLength)
            ? ownSpecifiedLength
            : 0f;
        var hasActiveTextLengthAdjustment = specifiedLength > 0f &&
                                            Math.Abs(naturalLength - specifiedLength) > TextLengthTolerance;
        if (!hasExplicitRotationValues &&
            !hasEffectiveSpacingAdjustments &&
            !hasActiveTextLengthAdjustment &&
            !isVertical)
        {
            return false;
        }

        var glyphScaleX = 1f;
        var extraGapAdvance = 0f;
        var scaleRunFromStart = false;
        totalAdvance = naturalLength;

        if (hasActiveTextLengthAdjustment)
        {
            if (GetOwnLengthAdjust(svgTextBase) == SvgTextLengthAdjust.Spacing && resolvedCodepoints.Count > 1)
            {
                extraGapAdvance = (specifiedLength - totalAdvance) / (resolvedCodepoints.Count - 1);
                totalAdvance = specifiedLength;
            }
            else if (totalAdvance > 0f)
            {
                glyphScaleX = specifiedLength / totalAdvance;
                scaleRunFromStart = true;
                totalAdvance = specifiedLength;
            }
        }

        var rotations = explicitRotations is not null ? explicitRotations : GetPositionedRotations(svgTextBase, resolvedCodepoints.Count);
        var currentX = anchorX;
        var currentY = anchorY;
        if (isVertical)
        {
            currentY = GetVerticalInlineStartCoordinate(svgTextBase, anchorY, totalAdvance, textAlign);
        }
        else
        {
            currentX = GetAlignedStartCoordinate(anchorX, totalAdvance, textAlign);
        }

        var scaleOriginX = currentX;
        placements = new PositionedCodepointPlacement[resolvedCodepoints.Count];
        for (var i = 0; i < resolvedCodepoints.Count; i++)
        {
            placements[i] = new PositionedCodepointPlacement(
                new SKPoint(currentX, currentY),
                GetCodepointRotationDegrees(svgTextBase, resolvedCodepoints[i], rotations, i),
                glyphScaleX,
                scaleRunFromStart ? scaleOriginX : currentX);

            if (i >= resolvedCodepoints.Count - 1)
            {
                continue;
            }

            var clusterAdvance = naturalAdvances[i];
            if (hasLetterSpacingAdjustment && SupportsLetterSpacing(resolvedCodepoints[i]))
            {
                clusterAdvance += letterSpacingIsPercentage
                    ? ResolveSpacingValue(svgTextBase, letterSpacingUnit, geometryBounds, naturalAdvances[i])
                    : fixedLetterSpacing;
                if (!IsValidPositiveAdvance(clusterAdvance))
                {
                    clusterAdvance = 0f;
                }
            }

            if (hasWordSpacingAdjustment && IsWhitespaceCodepoint(resolvedCodepoints[i]))
            {
                clusterAdvance += wordSpacingIsPercentage
                    ? ResolveSpacingValue(svgTextBase, wordSpacingUnit, geometryBounds, naturalAdvances[i])
                    : fixedWordSpacing;
            }

            if (!scaleRunFromStart)
            {
                clusterAdvance += extraGapAdvance;
            }

            ApplyInlineAdvance(svgTextBase, ref currentX, ref currentY, clusterAdvance);
        }

        return true;
    }

    private static float GetVerticalInlineStartCoordinate(
        SvgTextBase svgTextBase,
        float anchorY,
        float totalAdvance,
        SKTextAlign textAlign)
    {
        if (GetInlineAdvanceDirection(svgTextBase) > 0)
        {
            return GetAlignedStartCoordinate(anchorY, totalAdvance, textAlign);
        }

        return textAlign switch
        {
            SKTextAlign.Center => anchorY + (totalAdvance * 0.5f),
            SKTextAlign.Left => anchorY + totalAdvance,
            _ => anchorY
        };
    }

    private static float MeasureSequentialTextRuns(
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (TryPrepareSequentialTextRuns(runs, geometryBounds, assetLoader, out var preparedText) &&
            preparedText is not null)
        {
            return preparedText.TotalAdvance;
        }

        var totalAdvance = 0f;
        for (var i = 0; i < runs.Count; i++)
        {
            totalAdvance += s_preparedTextEngine.MeasureAdvance(runs[i].StyleSource, runs[i].Text, geometryBounds, assetLoader);
        }

        return totalAdvance;
    }

    private static float MeasureTextAdvance(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        return s_preparedTextEngine.MeasureAdvance(svgTextBase, text, geometryBounds, assetLoader);
    }

    private static float MeasureTextAdvanceCached(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        IDictionary<TextRunAdvanceCacheKey, float>? cache)
    {
        if (string.IsNullOrEmpty(text))
        {
            return 0f;
        }

        if (cache is null)
        {
            return MeasureTextAdvance(svgTextBase, text, geometryBounds, assetLoader);
        }

        var cacheKey = new TextRunAdvanceCacheKey(svgTextBase, text);
        if (cache.TryGetValue(cacheKey, out var cachedAdvance))
        {
            return cachedAdvance;
        }

        var advance = MeasureTextAdvance(svgTextBase, text, geometryBounds, assetLoader);
        cache[cacheKey] = advance;
        return advance;
    }

    private static float MeasureNaturalTextAdvance(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        return s_preparedTextEngine.MeasureNaturalWidth(svgTextBase, text, geometryBounds, assetLoader);
    }

    private static float MeasureNaturalTextAdvanceHorizontal(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var isRightToLeft = IsRightToLeft(svgTextBase);
        var requiresSyntheticSmallCaps = RequiresSyntheticSmallCaps(svgTextBase, text);
        var usesBrowserCompatibleRunTypeface = ShouldUseBrowserCompatibleRunTypeface(svgTextBase, text);
        var hasSimpleCacheKey = TryCreateSimpleNaturalTextAdvanceCacheKey(
            svgTextBase,
            assetLoader,
            text,
            geometryBounds,
            isRightToLeft,
            requiresSyntheticSmallCaps,
            usesBrowserCompatibleRunTypeface,
            out var simpleCacheKey);
        if (hasSimpleCacheKey &&
            TryGetCachedSimpleNaturalTextAdvance(simpleCacheKey, out var cachedSimpleAdvance))
        {
            return cachedSimpleAdvance;
        }

        var paint = CreateTextMetricsPaint(svgTextBase, geometryBounds);
        var cacheKey = CreateNaturalTextAdvanceCacheKey(
            svgTextBase,
            assetLoader,
            text,
            paint,
            isRightToLeft,
            requiresSyntheticSmallCaps,
            usesBrowserCompatibleRunTypeface);
        if (TryGetCachedNaturalTextAdvance(cacheKey, out var cachedAdvance))
        {
            if (hasSimpleCacheKey)
            {
                CacheSimpleNaturalTextAdvance(simpleCacheKey, cachedAdvance);
            }

            return cachedAdvance;
        }

        var advance = MeasureNaturalTextAdvanceHorizontalUncached(svgTextBase, text, paint, assetLoader);
        CacheNaturalTextAdvance(cacheKey, advance);
        if (hasSimpleCacheKey)
        {
            CacheSimpleNaturalTextAdvance(simpleCacheKey, advance);
        }

        return advance;
    }

    private static bool TryGetCachedSimpleNaturalTextAdvance(
        SimpleNaturalTextAdvanceCacheKey cacheKey,
        out float advance)
    {
        return s_simpleNaturalTextAdvanceCache.TryGetValue(cacheKey, out advance);
    }

    private static void CacheSimpleNaturalTextAdvance(
        SimpleNaturalTextAdvanceCacheKey cacheKey,
        float advance)
    {
        s_simpleNaturalTextAdvanceCache.TryAdd(cacheKey, advance);
        TrimSimpleNaturalTextAdvanceCacheIfNeeded();
    }

    private static bool TryGetCachedSimpleNaturalCodepointAdvances(
        SimpleNaturalCodepointAdvanceCacheKey cacheKey,
        out float[] advances)
    {
        if (s_simpleNaturalCodepointAdvanceCache.TryGetValue(cacheKey, out var cachedAdvances))
        {
            advances = cachedAdvances;
            return true;
        }

        advances = Array.Empty<float>();
        return false;
    }

    private static void CacheSimpleNaturalCodepointAdvances(
        SimpleNaturalCodepointAdvanceCacheKey cacheKey,
        float[] advances)
    {
        s_simpleNaturalCodepointAdvanceCache.TryAdd(cacheKey, advances);
        TrimSimpleNaturalCodepointAdvanceCacheIfNeeded();
    }

    private static bool TryCreateSimpleNaturalCodepointAdvanceCacheKey(
        SvgTextBase svgTextBase,
        ISvgAssetLoader assetLoader,
        string text,
        SKRect geometryBounds,
        out SimpleNaturalCodepointAdvanceCacheKey cacheKey)
    {
        cacheKey = default;
        if (svgTextBase is SvgAltGlyph ||
            HasCustomTextOpenTypePaintProperty(svgTextBase) ||
            !TryResolveSimpleTextMetricsFontSize(svgTextBase, geometryBounds, out var textSize))
        {
            return false;
        }

        var ownerDocument = svgTextBase.OwnerDocument;
        var resolvedWeight = PaintingService.ResolveFontWeight(svgTextBase, svgTextBase.FontWeight);
        cacheKey = new SimpleNaturalCodepointAdvanceCacheKey(
            RuntimeHelpers.GetHashCode(assetLoader),
            ownerDocument is null ? 0 : RuntimeHelpers.GetHashCode(ownerDocument),
            text,
            svgTextBase.FontFamily,
            svgTextBase.FontStyle,
            svgTextBase.FontVariant,
            svgTextBase.FontWeight,
            SvgTextBidiResolver.ResolveDirection(svgTextBase),
            SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase),
            GetNaturalTextAdvanceLanguage(svgTextBase),
            assetLoader.EnableSvgFonts,
            textSize,
            PaintingService.ToFontStyleWeight(resolvedWeight),
            PaintingService.ToFontStyleWidth(svgTextBase.FontStretch),
            PaintingService.ToFontStyleSlant(svgTextBase.FontStyle));
        return true;
    }

    private static bool TryCreateSimpleNaturalTextAdvanceCacheKey(
        SvgTextBase svgTextBase,
        ISvgAssetLoader assetLoader,
        string text,
        SKRect geometryBounds,
        bool isRightToLeft,
        bool requiresSyntheticSmallCaps,
        bool usesBrowserCompatibleRunTypeface,
        out SimpleNaturalTextAdvanceCacheKey cacheKey)
    {
        cacheKey = default;
        if (svgTextBase is SvgAltGlyph ||
            HasCustomTextOpenTypePaintProperty(svgTextBase) ||
            !TryResolveSimpleTextMetricsFontSize(svgTextBase, geometryBounds, out var textSize))
        {
            return false;
        }

        var ownerDocument = svgTextBase.OwnerDocument;
        var resolvedWeight = PaintingService.ResolveFontWeight(svgTextBase, svgTextBase.FontWeight);
        cacheKey = new SimpleNaturalTextAdvanceCacheKey(
            RuntimeHelpers.GetHashCode(assetLoader),
            ownerDocument is null ? 0 : RuntimeHelpers.GetHashCode(ownerDocument),
            text,
            svgTextBase.FontFamily,
            svgTextBase.FontStyle,
            svgTextBase.FontVariant,
            svgTextBase.FontWeight,
            SvgTextBidiResolver.ResolveDirection(svgTextBase),
            SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase),
            GetNaturalTextAdvanceLanguage(svgTextBase),
            assetLoader.EnableSvgFonts,
            textSize,
            PaintingService.ToFontStyleWeight(resolvedWeight),
            PaintingService.ToFontStyleWidth(svgTextBase.FontStretch),
            PaintingService.ToFontStyleSlant(svgTextBase.FontStyle),
            isRightToLeft,
            requiresSyntheticSmallCaps,
            usesBrowserCompatibleRunTypeface);
        return true;
    }

    private static bool HasCustomTextOpenTypePaintProperty(SvgElement element)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        if (!element.MayHaveTextOpenTypeDeclarations())
        {
            return false;
        }

        for (SvgElement? current = element; current is not null; current = current.Parent)
        {
            if (HasCustomTextOpenTypePaintProperty(current, "font-feature-settings", "normal") ||
                HasCustomTextOpenTypePaintProperty(current, "font-kerning", "auto") ||
                HasCustomTextOpenTypePaintProperty(current, "font-variant-ligatures", "normal"))
            {
                return true;
            }
        }

        return false;
    }

    private static bool HasCustomTextOpenTypePaintProperty(
        SvgElement element,
        string propertyName,
        string defaultValue)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        if (!element.ComputedStyle.TryGetPropertyValue(propertyName, out var value) ||
            string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        var trimmed = value.AsSpan().Trim();
        return !trimmed.Equals("inherit".AsSpan(), StringComparison.OrdinalIgnoreCase) &&
               !trimmed.Equals("unset".AsSpan(), StringComparison.OrdinalIgnoreCase) &&
               !trimmed.Equals("initial".AsSpan(), StringComparison.OrdinalIgnoreCase) &&
               !trimmed.Equals(defaultValue.AsSpan(), StringComparison.OrdinalIgnoreCase);
    }

    private static bool TryResolveSimpleTextMetricsFontSize(
        SvgElement element,
        SKRect geometryBounds,
        out float textSize)
    {
        const int maxFontSizeInheritanceDepth = 256;
        var depth = 0;
        for (SvgElement? current = element; current is not null; current = current.Parent)
        {
            if (depth++ > maxFontSizeInheritanceDepth)
            {
                textSize = 12f;
                return true;
            }

            var status = TryResolveSimpleSpecifiedFontSize(current, geometryBounds, out textSize);
            if (status == SimpleFontSizeResolutionStatus.Resolved)
            {
                return true;
            }

            if (status == SimpleFontSizeResolutionStatus.Unsupported)
            {
                return false;
            }
        }

        textSize = 12f;
        return true;
    }

    private static SimpleFontSizeResolutionStatus TryResolveSimpleSpecifiedFontSize(
        SvgElement element,
        SKRect geometryBounds,
        out float textSize)
    {
        if (element is SvgTextBase textBase)
        {
            var fontSize = textBase.FontSize;
            if (fontSize != SvgUnit.None &&
                fontSize != SvgUnit.Empty)
            {
                return TryResolveSimpleFontSizeUnit(fontSize, element, geometryBounds, out textSize);
            }
        }

        if (element.ComputedStyle.TryGetPropertyValue("font-size", out var rawFontSize) &&
            !string.IsNullOrWhiteSpace(rawFontSize))
        {
            try
            {
                var fontSize = SvgUnitConverter.Parse(rawFontSize.AsSpan().Trim());
                if (fontSize != SvgUnit.None &&
                    fontSize != SvgUnit.Empty)
                {
                    return TryResolveSimpleFontSizeUnit(fontSize, element, geometryBounds, out textSize);
                }
            }
            catch (FormatException)
            {
                textSize = 0f;
                return SimpleFontSizeResolutionStatus.Unsupported;
            }
        }

        textSize = 0f;
        return SimpleFontSizeResolutionStatus.NotSpecified;
    }

    private static SimpleFontSizeResolutionStatus TryResolveSimpleFontSizeUnit(
        SvgUnit fontSize,
        SvgElement element,
        SKRect geometryBounds,
        out float textSize)
    {
        if (fontSize.Type is SvgUnitType.Percentage or SvgUnitType.Em or SvgUnitType.Ex)
        {
            textSize = 0f;
            return SimpleFontSizeResolutionStatus.Unsupported;
        }

        textSize = fontSize.ToDeviceValue(UnitRenderingType.Vertical, element, geometryBounds);
        return SimpleFontSizeResolutionStatus.Resolved;
    }

    private static void TrimSimpleNaturalTextAdvanceCacheIfNeeded()
    {
        if (s_simpleNaturalTextAdvanceCache.Count > SimpleNaturalTextAdvanceCacheLimit)
        {
            s_simpleNaturalTextAdvanceCache.Clear();
        }
    }

    private static void TrimSimpleNaturalCodepointAdvanceCacheIfNeeded()
    {
        if (s_simpleNaturalCodepointAdvanceCache.Count > SimpleNaturalCodepointAdvanceCacheLimit)
        {
            s_simpleNaturalCodepointAdvanceCache.Clear();
        }
    }

    private enum SimpleFontSizeResolutionStatus
    {
        NotSpecified,
        Resolved,
        Unsupported
    }
}

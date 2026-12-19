using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg.DataTypes;

namespace Svg.Model.Services;

internal static partial class PaintingService
{

    private static bool IsVerticalWritingModeValue(string writingMode)
    {
        var normalized = writingMode.AsSpan().Trim();
        return normalized.Equals("tb".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
               normalized.Equals("tb-rl".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
               normalized.Equals("vertical-rl".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
               normalized.Equals("vertical-lr".AsSpan(), StringComparison.OrdinalIgnoreCase);
    }

    internal static SKTextAlign ToTextAlign(SvgTextAnchor textAnchor, bool isRightToLeft)
    {
        return textAnchor switch
        {
            SvgTextAnchor.Middle => SKTextAlign.Center,
            SvgTextAnchor.End => isRightToLeft ? SKTextAlign.Left : SKTextAlign.Right,
            _ => isRightToLeft ? SKTextAlign.Right : SKTextAlign.Left,
        };
    }

    internal static SKFontStyleSlant ToFontStyleSlant(SvgFontStyle fontStyle)
    {
        return fontStyle switch
        {
            SvgFontStyle.Oblique => SKFontStyleSlant.Oblique,
            SvgFontStyle.Italic => SKFontStyleSlant.Italic,
            _ => SKFontStyleSlant.Upright,
        };
    }

    private static void SetTypeface(SvgTextBase svgText, SKPaint skPaint)
    {
        var fontFamily = svgText.FontFamily;
        var fontWeight = ToFontStyleWeight(ResolveFontWeight(svgText, svgText.FontWeight));
        var fontWidth = ToFontStyleWidth(svgText.FontStretch);
        var fontStyle = ToFontStyleSlant(svgText.FontStyle);
        skPaint.Typeface = SKTypeface.FromFamilyName(fontFamily, fontWeight, fontWidth, fontStyle);
    }

    internal static void SetPaintText(SvgTextBase svgText, SKRect skBounds, SKPaint skPaint)
    {
        SetPaintText(svgText, skBounds, skPaint, resolveTypeface: true, resolvedTypeface: null);
    }

    internal static void SetPaintText(SvgTextBase svgText, SKRect skBounds, SKPaint skPaint, SKTypeface? resolvedTypeface)
    {
        SetPaintText(svgText, skBounds, skPaint, resolveTypeface: false, resolvedTypeface);
    }

    private static void SetPaintText(
        SvgTextBase svgText,
        SKRect skBounds,
        SKPaint skPaint,
        bool resolveTypeface,
        SKTypeface? resolvedTypeface)
    {
        skPaint.LcdRenderText = true;
        skPaint.SubpixelText = true;
        skPaint.TextEncoding = SKTextEncoding.Utf16;
        skPaint.FontLanguage = ResolveInheritedTextLanguage(svgText);
        if (HasInheritedTextOpenTypePaintProperty(svgText))
        {
            skPaint.FontFeatureSettings = ResolveInheritedTextPaintProperty(svgText, "font-feature-settings", "normal");
            skPaint.FontKerning = ResolveInheritedTextPaintProperty(svgText, "font-kerning", "auto");
            skPaint.FontVariantLigatures = ResolveInheritedTextPaintProperty(svgText, "font-variant-ligatures", "normal");
        }
        else
        {
            skPaint.FontFeatureSettings = null;
            skPaint.FontKerning = null;
            skPaint.FontVariantLigatures = null;
        }

        // SVG 1.1 10.11 (text.SpacingProperties#1): kerning="auto" keeps auto-kerning; a <length>
        // disables it. An explicit CSS font-kerning value takes precedence.
        if (skPaint.FontKerning is null && ResolveSvgKerningDisablesAutoKerning(svgText))
        {
            skPaint.FontKerning = "none";
        }

        // SVG 1.1 11.7.6 (painting.TextRenderingProperty#2): optimizeSpeed favours speed over
        // legibility. Chrome renders it exactly like font-variant-ligatures:none (kerning stays
        // on); an explicit font-variant-ligatures value wins.
        if ((skPaint.FontVariantLigatures is null || skPaint.FontVariantLigatures == "normal") &&
            IsOptimizeSpeedTextRendering(svgText))
        {
            skPaint.FontVariantLigatures = "none";
        }

        var isVertical = IsVerticalWritingMode(svgText);
        skPaint.TextAlign = ToTextAlign(svgText.TextAnchor, isVertical ? false : IsRightToLeft(svgText));

        if (svgText.TextDecoration.HasFlag(SvgTextDecoration.Underline))
        {
            // TODO: Implement SvgTextDecoration.Underline
        }

        if (svgText.TextDecoration.HasFlag(SvgTextDecoration.Overline))
        {
            // TODO: Implement SvgTextDecoration.Overline
        }

        if (svgText.TextDecoration.HasFlag(SvgTextDecoration.LineThrough))
        {
            // TODO: Implement SvgTextDecoration.LineThrough
        }

        var fontSize = ResolveFontSize(svgText, skBounds);

        skPaint.TextSize = fontSize;

        if (resolveTypeface)
        {
            SetTypeface(svgText, skPaint);
        }
        else
        {
            skPaint.Typeface = resolvedTypeface;
        }
    }

    private static string? ResolveInheritedTextLanguage(SvgElement element)
    {
        for (SvgElement? current = element; current is not null; current = current.Parent)
        {
            if (TryGetTextLanguage(current, out var language))
            {
                return language.Trim().Replace('_', '-');
            }
        }

        return null;
    }

    private static bool TryGetTextLanguage(SvgElement element, out string language)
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

    /// <summary>
    /// Resolves the inherited SVG 1.1 <c>kerning</c> property: <c>true</c> when the computed value is
    /// a length (auto-kerning disabled), <c>false</c> for <c>auto</c>, an invalid value or no value.
    /// </summary>
    internal static bool ResolveSvgKerningDisablesAutoKerning(SvgElement element)
    {
        for (SvgElement? current = element; current is not null; current = current.Parent)
        {
            if (!current.TryGetAttribute("kerning", out var value) || string.IsNullOrWhiteSpace(value))
            {
                continue;
            }

            var trimmed = value.Trim();
            if (trimmed.Equals("inherit", StringComparison.OrdinalIgnoreCase))
            {
                continue;
            }

            return IsSvgKerningLength(trimmed);
        }

        return false;
    }

    private static readonly System.Text.RegularExpressions.Regex s_svgKerningLength = new(
        @"^[+-]?(\d+(\.\d*)?|\.\d+)([eE][+-]?\d+)?(px|em|ex|in|cm|mm|pt|pc|%)?$",
        System.Text.RegularExpressions.RegexOptions.CultureInvariant | System.Text.RegularExpressions.RegexOptions.IgnoreCase);

    internal static bool IsSvgKerningLength(string value)
        => s_svgKerningLength.IsMatch(value);

    private static bool HasInheritedTextOpenTypePaintProperty(SvgElement element)
    {
        if (!element.MayHaveTextOpenTypeDeclarations())
        {
            return false;
        }

        for (SvgElement? current = element; current is not null; current = current.Parent)
        {
            if ((current.GetOwnCascadedStyleFeatureFlags(SvgCascadedStyleFeatureFlags.TextOpenType) &
                 SvgCascadedStyleFeatureFlags.TextOpenType) != 0)
            {
                return true;
            }
        }

        return false;
    }

    internal static bool IsOptimizeSpeedTextRendering(SvgElement element)
    {
        var value = ResolveInheritedTextPaintProperty(element, "text-rendering", "auto");
        return value is not null && value.Trim().Equals("optimizeSpeed", StringComparison.OrdinalIgnoreCase);
    }

    private static string? ResolveInheritedTextPaintProperty(
        SvgElement element,
        string propertyName,
        string defaultValue)
    {
        for (SvgElement? current = element; current is not null; current = current.Parent)
        {
            if (!current.TryGetOwnCascadedStyleValue(propertyName, out var value) ||
                string.IsNullOrWhiteSpace(value))
            {
                continue;
            }

            var trimmed = value.AsSpan().Trim();
            if (trimmed.Equals("inherit".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
                trimmed.Equals("unset".AsSpan(), StringComparison.OrdinalIgnoreCase))
            {
                continue;
            }

            if (trimmed.Equals("initial".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
                trimmed.Equals(defaultValue.AsSpan(), StringComparison.OrdinalIgnoreCase))
            {
                return null;
            }

            return value;
        }

        return null;
    }

    private static float ResolveFontSize(SvgElement element, SKRect skBounds)
        => ResolveFontSize(element, skBounds, depth: 0);

    private static float ResolveFontSize(SvgElement element, SKRect skBounds, int depth)
    {
        const int maxFontSizeInheritanceDepth = 256;
        if (depth > maxFontSizeInheritanceDepth)
        {
            return 12f;
        }

        if (element is SvgTextBase textBase)
        {
            var inheritedFontSize = textBase.FontSize;
            if (inheritedFontSize != SvgUnit.None &&
                inheritedFontSize != SvgUnit.Empty &&
                inheritedFontSize.Type is not SvgUnitType.Percentage and not SvgUnitType.Em and not SvgUnitType.Ex)
            {
                return inheritedFontSize.ToDeviceValue(UnitRenderingType.Vertical, element, skBounds);
            }
        }

        if (!TryResolveSpecifiedFontSizeUnit(element, out var fontSizeUnit))
        {
            return ResolveParentFontSize(element, skBounds, depth);
        }

        if (fontSizeUnit == SvgUnit.None || fontSizeUnit == SvgUnit.Empty)
        {
            return ResolveParentFontSize(element, skBounds, depth);
        }

        return fontSizeUnit.Type switch
        {
            SvgUnitType.Percentage => ResolveParentFontSize(element, skBounds, depth) * fontSizeUnit.Value / 100f,
            SvgUnitType.Em => ResolveParentFontSize(element, skBounds, depth) * fontSizeUnit.Value,
            SvgUnitType.Ex => ResolveParentFontSize(element, skBounds, depth) * 0.5f * fontSizeUnit.Value,
            _ => fontSizeUnit.ToDeviceValue(UnitRenderingType.Vertical, element, skBounds)
        };
    }

    private static bool TryResolveSpecifiedFontSizeUnit(SvgElement element, out SvgUnit fontSizeUnit)
    {
        if (element.ComputedStyle.TryGetPropertyValue("font-size", out var rawFontSize) &&
            TryParseFontSizeUnit(rawFontSize, out fontSizeUnit))
        {
            return true;
        }

        fontSizeUnit = SvgUnit.Empty;
        return false;
    }

    private static bool TryParseFontSizeUnit(string? value, out SvgUnit fontSizeUnit)
    {
        if (!string.IsNullOrWhiteSpace(value))
        {
            var cacheKey = value!;
            if (s_fontSizeUnitCache.TryGetValue(cacheKey, out fontSizeUnit))
            {
                return true;
            }

            try
            {
                fontSizeUnit = SvgUnitConverter.Parse(cacheKey.AsSpan().Trim());
                s_fontSizeUnitCache.TryAdd(cacheKey, fontSizeUnit);
                if (s_fontSizeUnitCache.Count > FontSizeUnitCacheLimit)
                {
                    s_fontSizeUnitCache.Clear();
                }

                return true;
            }
            catch (FormatException)
            {
            }
        }

        fontSizeUnit = SvgUnit.Empty;
        return false;
    }

    private static float ResolveParentFontSize(SvgElement element, SKRect skBounds, int depth)
    {
        if (element.Parent is { } parent)
        {
            return ResolveFontSize(parent, skBounds, depth + 1);
        }

        return 12f;
    }

    private static bool IsFinite(float value)
        => !float.IsNaN(value) && !float.IsInfinity(value);
}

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

    private static bool TryGetAlignmentBaseline(SvgTextBase svgTextBase, out SvgDominantBaseline baseline)
    {
        baseline = SvgDominantBaseline.Auto;
        if ((!svgTextBase.ComputedStyle.TryGetPropertyValue("alignment-baseline", out var value) ||
             string.IsNullOrWhiteSpace(value)) &&
            (!svgTextBase.TryGetAttribute("alignment-baseline", out value) ||
             string.IsNullOrWhiteSpace(value)))
        {
            return false;
        }

        switch (value.Trim().ToLowerInvariant())
        {
            case "baseline":
            case "alphabetic":
                baseline = SvgDominantBaseline.Alphabetic;
                return true;

            case "auto":
                baseline = SvgDominantBaseline.Auto;
                return true;

            case "inherit":
                baseline = ResolveInheritedDominantBaseline(svgTextBase);
                return true;

            case "middle":
            case "center":
                baseline = SvgDominantBaseline.Middle;
                return true;

            case "central":
                baseline = SvgDominantBaseline.Central;
                return true;

            case "mathematical":
                baseline = SvgDominantBaseline.Mathematical;
                return true;

            case "ideographic":
                baseline = SvgDominantBaseline.Ideographic;
                return true;

            case "hanging":
                baseline = SvgDominantBaseline.Hanging;
                return true;

            case "text-before-edge":
            case "before-edge":
                baseline = SvgDominantBaseline.TextBeforeEdge;
                return true;

            case "text-after-edge":
            case "after-edge":
                baseline = SvgDominantBaseline.TextAfterEdge;
                return true;

            case "text-top":
                baseline = SvgDominantBaseline.TextTop;
                return true;

            case "text-bottom":
                baseline = SvgDominantBaseline.TextBottom;
                return true;

            default:
                return false;
        }
    }

    private static SvgDominantBaseline ResolveInheritedDominantBaseline(SvgTextBase svgTextBase)
    {
        for (SvgElement? current = svgTextBase.Parent; current is not null; current = current.Parent)
        {
            if (current is SvgTextBase parentText)
            {
                var baseline = parentText.DominantBaseline;
                if (baseline != SvgDominantBaseline.Inherit)
                {
                    return baseline == SvgDominantBaseline.Auto
                        ? GetDefaultDominantBaseline(parentText)
                        : baseline;
                }
            }
        }

        return GetDefaultDominantBaseline(svgTextBase);
    }

    private static SvgDominantBaseline ResolveScriptDominantBaseline(SvgTextBase svgTextBase)
    {
        var text = GetRawTextContent(svgTextBase);
        if (string.IsNullOrEmpty(text))
        {
            return GetDefaultDominantBaseline(svgTextBase);
        }

        var cjkCount = 0;
        var mathCount = 0;
        var hangingCount = 0;
        var latinCount = 0;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            if (string.IsNullOrEmpty(codepoint) || char.IsWhiteSpace(codepoint, 0))
            {
                continue;
            }

            var scalar = char.ConvertToUtf32(codepoint, 0);
            if (SvgTextBaselineResolver.IsCjkBaselineScript(scalar))
            {
                cjkCount++;
            }
            else if (SvgTextBaselineResolver.IsMathematicalBaselineScript(scalar))
            {
                mathCount++;
            }
            else if (SvgTextBaselineResolver.IsHangingBaselineScript(scalar))
            {
                hangingCount++;
            }
            else if (char.IsLetterOrDigit(codepoint, 0))
            {
                latinCount++;
            }
        }

        if (cjkCount > latinCount && cjkCount >= mathCount && cjkCount >= hangingCount)
        {
            return SvgDominantBaseline.Ideographic;
        }

        if (mathCount > latinCount && mathCount >= hangingCount)
        {
            return SvgDominantBaseline.Mathematical;
        }

        if (hangingCount > latinCount)
        {
            return SvgDominantBaseline.Hanging;
        }

        return SvgDominantBaseline.Alphabetic;
    }

    private static string GetRawTextContent(SvgElement element)
    {
        var builder = new StringBuilder();
        AppendRawTextContent(element, builder, new HashSet<SvgElement>());
        return builder.ToString();
    }

    private static void AppendRawTextContent(SvgElement element, StringBuilder builder, HashSet<SvgElement> visited)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        if (!visited.Add(element))
        {
            return;
        }

        foreach (var node in GetContentNodes(element))
        {
            if (node is SvgElement childElement)
            {
                AppendRawTextContent(childElement, builder, visited);
            }
            else if (!string.IsNullOrEmpty(node.Content))
            {
                builder.Append(node.Content);
            }
        }

        visited.Remove(element);
    }

    private static bool TryGetSvgFontFaceBaselineOffset(
        SvgTextBase svgTextBase,
        SvgDominantBaseline baseline,
        float textSize,
        out float offset)
    {
        offset = 0f;
        var fontFace = FindMatchingSvgFontFace(svgTextBase);
        if (fontFace is null ||
            fontFace.UnitsPerEm <= 0f ||
            textSize <= 0f)
        {
            return false;
        }

        var coordinate = baseline switch
        {
            SvgDominantBaseline.Alphabetic => fontFace.Alphabetic,
            SvgDominantBaseline.Ideographic when fontFace.Ideographic != float.MinValue => fontFace.Ideographic,
            SvgDominantBaseline.Hanging when fontFace.Hanging != float.MinValue => fontFace.Hanging,
            SvgDominantBaseline.Mathematical when fontFace.Mathematical != float.MinValue => fontFace.Mathematical,
            SvgDominantBaseline.TextBeforeEdge or SvgDominantBaseline.TextTop => fontFace.Ascent,
            SvgDominantBaseline.TextAfterEdge or SvgDominantBaseline.TextBottom => -fontFace.Descent,
            SvgDominantBaseline.Middle when fontFace.XHeight != float.MinValue => fontFace.XHeight * 0.5f,
            SvgDominantBaseline.Middle when fontFace.CapHeight != float.MinValue => fontFace.CapHeight * 0.5f,
            SvgDominantBaseline.Central => (fontFace.Ascent - fontFace.Descent) * 0.5f,
            _ => float.MinValue
        };

        if (coordinate == float.MinValue)
        {
            return false;
        }

        offset = coordinate * textSize / fontFace.UnitsPerEm;
        return true;
    }

    private static SvgFontFace? FindMatchingSvgFontFace(SvgTextBase svgTextBase)
    {
        var document = svgTextBase.OwnerDocument;
        if (document is null)
        {
            return null;
        }

        var family = NormalizeFontFamilyName(svgTextBase.FontFamily);
        if (string.IsNullOrWhiteSpace(family))
        {
            return null;
        }

        foreach (var fontFace in document.Descendants().OfType<SvgFontFace>())
        {
            if (string.Equals(NormalizeFontFamilyName(fontFace.FontFamily), family, StringComparison.OrdinalIgnoreCase))
            {
                return fontFace;
            }
        }

        return null;
    }

    private static string? NormalizeFontFamilyName(string? family)
    {
        if (string.IsNullOrWhiteSpace(family))
        {
            return null;
        }

        var first = family!.Split(',')[0].Trim();
        if (first.Length >= 2 &&
            ((first[0] == '\'' && first[first.Length - 1] == '\'') ||
             (first[0] == '"' && first[first.Length - 1] == '"')))
        {
            first = first.Substring(1, first.Length - 2);
        }

        return first.Trim();
    }

    private static void EnsureUsableFontMetrics(ref SKFontMetrics metrics, float textSize)
    {
        if (metrics.Ascent != 0f || metrics.Descent != 0f || metrics.Top != 0f || metrics.Bottom != 0f)
        {
            return;
        }

        metrics.Ascent = -textSize * 0.8f;
        metrics.Descent = textSize * 0.2f;
        metrics.Top = metrics.Ascent;
        metrics.Bottom = metrics.Descent;
    }

    private static float GetBaselineShift(SvgTextBase svgTextBase, SKRect viewport)
    {
        var baselineShiftText = svgTextBase.BaselineShift;
        if (string.IsNullOrWhiteSpace(baselineShiftText))
        {
            return 0f;
        }

        baselineShiftText = baselineShiftText.Trim().ToLowerInvariant();
        return baselineShiftText switch
        {
            "baseline" => 0f,
            "sub" => new SvgUnit(SvgUnitType.Ex, 1f).ToDeviceValue(UnitRenderingType.Vertical, svgTextBase, viewport),
            "super" => -new SvgUnit(SvgUnitType.Ex, 1f).ToDeviceValue(UnitRenderingType.Vertical, svgTextBase, viewport),
            _ => TryParseBaselineShift(svgTextBase, viewport, baselineShiftText, out var shift) ? -shift : 0f
        };
    }

    private static bool TryParseBaselineShift(SvgTextBase svgTextBase, SKRect viewport, string baselineShiftText, out float shift)
    {
        var converter = new SvgUnitConverter();
        SvgUnit unit;
        try
        {
            if (converter.ConvertFromInvariantString(baselineShiftText) is not SvgUnit parsedUnit)
            {
                shift = 0f;
                return false;
            }

            unit = parsedUnit;
        }
        catch (FormatException)
        {
            shift = 0f;
            return false;
        }

        if (unit.Type == SvgUnitType.Percentage)
        {
            var fontSize = svgTextBase.FontSize;
            var basis = (fontSize == SvgUnit.None || fontSize == SvgUnit.Empty)
                ? 12f
                : fontSize.ToDeviceValue(UnitRenderingType.Vertical, svgTextBase, viewport);
            shift = basis * unit.Value / 100f;
            return true;
        }

        shift = unit.ToDeviceValue(UnitRenderingType.Vertical, svgTextBase, viewport);
        return true;
    }

    private static bool HasFeatures(SvgElement element, DrawAttributes ignoreAttributes)
    {
        var hasRequiredFeatures = ignoreAttributes.Has(DrawAttributes.RequiredFeatures) || element.HasRequiredFeatures();
        var hasRequiredExtensions = ignoreAttributes.Has(DrawAttributes.RequiredExtensions) || element.HasRequiredExtensions();
        var hasSystemLanguage = ignoreAttributes.Has(DrawAttributes.SystemLanguage) || element.HasSystemLanguage();
        return hasRequiredFeatures && hasRequiredExtensions && hasSystemLanguage;
    }

    private static void AppendPathCommands(SKPath targetPath, SKPath? sourcePath)
    {
        if (targetPath.Commands is null || sourcePath?.Commands is not { Count: > 0 } commands)
        {
            return;
        }

        for (var i = 0; i < commands.Count; i++)
        {
            targetPath.Commands.Add(commands[i].DeepClone());
        }
    }

    private static SKRect CreateLocalCullRect(SKRect bounds)
    {
        if (bounds.IsEmpty || bounds.Width <= 0f || bounds.Height <= 0f)
        {
            return SKRect.Empty;
        }

        return new SKRect(
            (float)Math.Floor(bounds.Left),
            (float)Math.Floor(bounds.Top),
            (float)Math.Ceiling(bounds.Right),
            (float)Math.Ceiling(bounds.Bottom));
    }

    private static SKRect CreateTextLocalCullRect(SKRect bounds)
    {
        if (bounds.IsEmpty)
        {
            return SKRect.Empty;
        }

        // Text bounds come from font metrics and can be slightly tighter than the final
        // platform rasterization, especially around antialiased glyph edges.
        const float padding = 1f;
        var paddedBounds = new SKRect(
            bounds.Left - padding,
            bounds.Top - padding,
            bounds.Right + padding,
            bounds.Bottom + padding);
        return CreateLocalCullRect(paddedBounds);
    }
}

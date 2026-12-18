using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.CompilerServices;
using Svg.Pathing;

namespace Svg;

internal sealed partial class SvgComputedStyleMetadata
{

    private static List<string> SplitCssColorSpaceTokens(string value)
    {
        var tokens = new List<string>();
        var start = -1;
        var depth = 0;
        for (var i = 0; i < value.Length; i++)
        {
            var ch = value[i];
            if (ch == '(')
            {
                depth++;
            }
            else if (ch == ')' && depth > 0)
            {
                depth--;
            }

            if ((char.IsWhiteSpace(ch) || ch == '/') && depth == 0)
            {
                if (start >= 0)
                {
                    tokens.Add(value.Substring(start, i - start));
                    start = -1;
                }

                if (ch == '/')
                {
                    tokens.Add("/");
                }

                continue;
            }

            if (start < 0)
            {
                start = i;
            }
        }

        if (start >= 0)
        {
            tokens.Add(value.Substring(start));
        }

        return tokens;
    }

    private static bool IsValidCssRgbComponent(string value)
    {
        var componentText = value.Trim();
        if (componentText.EndsWith("%", StringComparison.Ordinal))
        {
            componentText = componentText.Substring(0, componentText.Length - 1).Trim();
        }

        return float.TryParse(componentText, NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed) &&
               IsFinite(parsed);
    }

    private static bool IsValidCssPercentage(string value)
    {
        value = value.Trim();
        if (!value.EndsWith("%", StringComparison.Ordinal))
        {
            return false;
        }

        value = value.Substring(0, value.Length - 1).Trim();
        return float.TryParse(value, NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed) &&
               IsFinite(parsed);
    }

    private static bool IsValidCssAlpha(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return true;
        }

        var alphaText = value!.Trim();
        if (alphaText.EndsWith("%", StringComparison.Ordinal))
        {
            alphaText = alphaText.Substring(0, alphaText.Length - 1).Trim();
        }

        return float.TryParse(alphaText, NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed) &&
               IsFinite(parsed);
    }

    private static List<string> SplitCssFilterArgs(string args)
    {
        var tokens = new List<string>();
        var start = -1;
        var depth = 0;

        for (var i = 0; i < args.Length; i++)
        {
            var ch = args[i];
            if (ch == '(')
            {
                depth++;
            }
            else if (ch == ')' && depth > 0)
            {
                depth--;
            }

            if (char.IsWhiteSpace(ch) && depth == 0)
            {
                if (start >= 0)
                {
                    tokens.Add(args.Substring(start, i - start));
                    start = -1;
                }

                continue;
            }

            if (start < 0)
            {
                start = i;
            }
        }

        if (start >= 0)
        {
            tokens.Add(args.Substring(start));
        }

        return tokens;
    }

    private static bool TryConsumeCssUrl(string value, ref int index)
    {
        if (value.Length - index < 4 ||
            !value.Substring(index, 4).Equals("url(", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var start = index + 4;
        var current = start;
        var quote = '\0';
        while (current < value.Length)
        {
            var ch = value[current];
            if (quote != '\0')
            {
                if (ch == quote)
                {
                    quote = '\0';
                }

                current++;
                continue;
            }

            if (ch == '"' || ch == '\'')
            {
                quote = ch;
                current++;
                continue;
            }

            if (ch == ')')
            {
                var inner = value.Substring(start, current - start).Trim();
                if (IsQuotedString(inner))
                {
                    inner = inner.Substring(1, inner.Length - 2).Trim();
                }

                if (inner.Length <= 0 || !Uri.TryCreate(inner, UriKind.RelativeOrAbsolute, out _))
                {
                    return false;
                }

                index = current + 1;
                return true;
            }

            current++;
        }

        return false;
    }

    private static bool IsValidPaintOrder(string value)
    {
        return TryParsePaintOrder(value, out _);
    }

    private static bool IsValidWhiteSpace(string value)
    {
        return TryParseWhiteSpaceShorthandLonghands(value, out _, out _, out _);
    }

    private static bool IsValidWhiteSpaceCollapse(string value)
    {
        return IsCssIdentifier(
            value,
            "collapse",
            "discard",
            "preserve",
            "preserve-breaks",
            "preserve-spaces",
            "break-spaces");
    }

    private static bool IsValidWhiteSpaceTrim(string value)
    {
        return TryParseWhiteSpaceTrim(value, out _);
    }

    private static bool IsValidMarkerReference(string value)
    {
        if (IsCssIdentifier(value, "none"))
        {
            return true;
        }

        if (IsValidUrlReference(value))
        {
            return true;
        }

        if (value.StartsWith("url(", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        return !ContainsCssWhitespace(value) &&
               Uri.TryCreate(value, UriKind.RelativeOrAbsolute, out _);
    }

    private static bool IsValidUrlReference(string value)
    {
        if (!value.StartsWith("url(", StringComparison.OrdinalIgnoreCase) ||
            !value.EndsWith(")", StringComparison.Ordinal))
        {
            return false;
        }

        var inner = value.Substring(4, value.Length - 5).Trim();
        if (IsQuotedString(inner))
        {
            inner = inner.Substring(1, inner.Length - 2).Trim();
        }

        return inner.Length > 0 && Uri.TryCreate(inner, UriKind.RelativeOrAbsolute, out _);
    }

    private static bool IsValidColorInterpolation(string value)
    {
        return IsCssIdentifier(value, "auto", "sRGB", "linearRGB");
    }

    private static bool IsValidMixBlendMode(string value)
    {
        return IsCssIdentifier(
            value,
            "normal",
            "multiply",
            "screen",
            "overlay",
            "darken",
            "lighten",
            "color-dodge",
            "color-burn",
            "hard-light",
            "soft-light",
            "difference",
            "exclusion",
            "hue",
            "saturation",
            "color",
            "luminosity");
    }

    private static bool IsCssIdentifier(string value, params string[] expected)
    {
        for (var i = 0; i < expected.Length; i++)
        {
            if (string.Equals(value, expected[i], StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }
        }

        return false;
    }

    private static bool IsFinite(float value)
        => !float.IsNaN(value) && !float.IsInfinity(value);

    private static bool ContainsVarFunction(string value)
    {
        return value.IndexOf("var(", StringComparison.OrdinalIgnoreCase) >= 0;
    }

    private static bool IsCssWideKeyword(string value)
    {
        var trimmed = value.Trim();
        return trimmed.Equals("initial", StringComparison.OrdinalIgnoreCase) ||
               trimmed.Equals("inherit", StringComparison.OrdinalIgnoreCase) ||
               trimmed.Equals("unset", StringComparison.OrdinalIgnoreCase) ||
               trimmed.Equals("revert", StringComparison.OrdinalIgnoreCase) ||
               trimmed.Equals("revert-layer", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsKnownLengthFunction(string value)
    {
        return value.StartsWith("calc(", StringComparison.OrdinalIgnoreCase) ||
               value.StartsWith("min(", StringComparison.OrdinalIgnoreCase) ||
               value.StartsWith("max(", StringComparison.OrdinalIgnoreCase) ||
               value.StartsWith("clamp(", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsQuotedString(string value)
    {
        return value.Length >= 2 &&
               ((value[0] == '\'' && value[value.Length - 1] == '\'') ||
                (value[0] == '"' && value[value.Length - 1] == '"'));
    }

    private static bool ContainsCssWhitespace(string value)
    {
        for (var i = 0; i < value.Length; i++)
        {
            if (char.IsWhiteSpace(value[i]))
            {
                return true;
            }
        }

        return false;
    }

    private static string NormalizeCssPathData(string value)
    {
        var trimmed = value.Trim();
        if (!trimmed.StartsWith("path(", StringComparison.OrdinalIgnoreCase) ||
            !trimmed.EndsWith(")", StringComparison.Ordinal))
        {
            return trimmed;
        }

        var inner = trimmed.Substring(5, trimmed.Length - 6).Trim();
        return IsQuotedString(inner)
            ? inner.Substring(1, inner.Length - 2)
            : inner;
    }

    internal static bool TryParsePaintOrder(string value, out SvgPaintOrder paintOrder)
    {
        paintOrder = SvgPaintOrder.Normal;
        var normalized = value.Trim();
        if (string.Equals(normalized, "normal", StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        if (normalized.Length == 0)
        {
            return false;
        }

        var tokens = normalized.Split([' ', '\t', '\r', '\n', '\f'], StringSplitOptions.RemoveEmptyEntries);
        if (tokens.Length == 0 || tokens.Length > 3)
        {
            return false;
        }

        var order = new List<string>(3);
        foreach (var token in tokens)
        {
            var phase = token.Trim().ToLowerInvariant();
            if (phase != "fill" && phase != "stroke" && phase != "markers")
            {
                return false;
            }

            if (order.Contains(phase))
            {
                return false;
            }

            order.Add(phase);
        }

        AddMissing(order, "fill");
        AddMissing(order, "stroke");
        AddMissing(order, "markers");

        switch (string.Join(" ", order.ToArray()))
        {
            case "fill stroke markers":
                paintOrder = SvgPaintOrder.FillStrokeMarkers;
                return true;
            case "fill markers stroke":
                paintOrder = SvgPaintOrder.FillMarkersStroke;
                return true;
            case "stroke fill markers":
                paintOrder = SvgPaintOrder.StrokeFillMarkers;
                return true;
            case "stroke markers fill":
                paintOrder = SvgPaintOrder.StrokeMarkersFill;
                return true;
            case "markers fill stroke":
                paintOrder = SvgPaintOrder.MarkersFillStroke;
                return true;
            case "markers stroke fill":
                paintOrder = SvgPaintOrder.MarkersStrokeFill;
                return true;
            default:
                return false;
        }
    }

    internal static bool TryParseWhiteSpace(string value, out SvgWhiteSpace whiteSpace)
    {
        if (!TryParseWhiteSpaceShorthandLonghands(value, out var collapse, out var wrap, out var trim))
        {
            whiteSpace = SvgWhiteSpace.Normal;
            return false;
        }

        return TryParseWhiteSpaceLonghands(collapse, wrap, trim, out whiteSpace);
    }

    internal static bool TryParseWhiteSpaceLonghands(string whiteSpaceCollapse, string textWrapMode, out SvgWhiteSpace whiteSpace)
    {
        return TryParseWhiteSpaceLonghands(whiteSpaceCollapse, textWrapMode, WhiteSpaceTrim.InitialValue!, out whiteSpace);
    }

    internal static bool TryParseWhiteSpaceLonghands(
        string whiteSpaceCollapse,
        string textWrapMode,
        string whiteSpaceTrim,
        out SvgWhiteSpace whiteSpace)
    {
        var collapse = whiteSpaceCollapse.Trim();
        var wrap = textWrapMode.Trim();
        var trim = whiteSpaceTrim.Trim();
        if (!IsValidWhiteSpaceCollapse(collapse) ||
            !IsCssIdentifier(wrap, "wrap", "nowrap") ||
            !IsValidWhiteSpaceTrim(trim) ||
            !IsCssIdentifier(trim, "none"))
        {
            whiteSpace = SvgWhiteSpace.Normal;
            return false;
        }

        if (IsCssIdentifier(collapse, "collapse"))
        {
            whiteSpace = IsCssIdentifier(wrap, "nowrap") ? SvgWhiteSpace.NoWrap : SvgWhiteSpace.Normal;
            return true;
        }

        if (IsCssIdentifier(collapse, "preserve"))
        {
            whiteSpace = IsCssIdentifier(wrap, "nowrap") ? SvgWhiteSpace.Pre : SvgWhiteSpace.PreWrap;
            return true;
        }

        if (IsCssIdentifier(collapse, "preserve-breaks") &&
            IsCssIdentifier(wrap, "wrap"))
        {
            whiteSpace = SvgWhiteSpace.PreLine;
            return true;
        }

        if (IsCssIdentifier(collapse, "break-spaces") &&
            IsCssIdentifier(wrap, "wrap"))
        {
            whiteSpace = SvgWhiteSpace.BreakSpaces;
            return true;
        }

        whiteSpace = SvgWhiteSpace.Normal;
        return false;
    }
}

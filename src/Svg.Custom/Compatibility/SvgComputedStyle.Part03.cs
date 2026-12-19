using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.CompilerServices;
using Svg.Pathing;

namespace Svg;

internal sealed partial class SvgComputedStyleMetadata
{

    internal static bool TryParseWhiteSpaceShorthandLonghands(
        string value,
        out string whiteSpaceCollapse,
        out string textWrapMode,
        out string whiteSpaceTrim)
    {
        var normalized = value.Trim();
        switch (normalized)
        {
            case var token when string.Equals(token, "normal", StringComparison.OrdinalIgnoreCase):
                whiteSpaceCollapse = "collapse";
                textWrapMode = "wrap";
                whiteSpaceTrim = "none";
                return true;
            case var token when string.Equals(token, "pre", StringComparison.OrdinalIgnoreCase):
                whiteSpaceCollapse = "preserve";
                textWrapMode = "nowrap";
                whiteSpaceTrim = "none";
                return true;
            case var token when string.Equals(token, "nowrap", StringComparison.OrdinalIgnoreCase) ||
                                string.Equals(token, "no-wrap", StringComparison.OrdinalIgnoreCase):
                whiteSpaceCollapse = "collapse";
                textWrapMode = "nowrap";
                whiteSpaceTrim = "none";
                return true;
            case var token when string.Equals(token, "pre-wrap", StringComparison.OrdinalIgnoreCase):
                whiteSpaceCollapse = "preserve";
                textWrapMode = "wrap";
                whiteSpaceTrim = "none";
                return true;
            case var token when string.Equals(token, "break-spaces", StringComparison.OrdinalIgnoreCase):
                whiteSpaceCollapse = "break-spaces";
                textWrapMode = "wrap";
                whiteSpaceTrim = "none";
                return true;
            case var token when string.Equals(token, "pre-line", StringComparison.OrdinalIgnoreCase):
                whiteSpaceCollapse = "preserve-breaks";
                textWrapMode = "wrap";
                whiteSpaceTrim = "none";
                return true;
        }

        whiteSpaceCollapse = WhiteSpaceCollapse.InitialValue!;
        textWrapMode = TextWrapMode.InitialValue!;
        whiteSpaceTrim = WhiteSpaceTrim.InitialValue!;
        var tokens = normalized.Split([' ', '\t', '\r', '\n', '\f'], StringSplitOptions.RemoveEmptyEntries);
        if (tokens.Length is 0 or > 5)
        {
            return false;
        }

        string? collapse = null;
        string? wrap = null;
        var trim = SvgWhiteSpaceTrim.None;
        var hasTrim = false;
        for (var i = 0; i < tokens.Length; i++)
        {
            var token = tokens[i];
            if (IsValidWhiteSpaceCollapse(token))
            {
                if (collapse is not null)
                {
                    return false;
                }

                collapse = token;
                continue;
            }

            if (IsCssIdentifier(token, "wrap", "nowrap"))
            {
                if (wrap is not null)
                {
                    return false;
                }

                wrap = token;
                continue;
            }

            if (TryParseWhiteSpaceTrimToken(token, ref trim, ref hasTrim))
            {
                continue;
            }

            return false;
        }

        whiteSpaceCollapse = collapse ?? WhiteSpaceCollapse.InitialValue!;
        textWrapMode = wrap ?? TextWrapMode.InitialValue!;
        whiteSpaceTrim = ToCssText(trim);
        return true;
    }

    private static bool TryParseWhiteSpaceTrim(string value, out SvgWhiteSpaceTrim trim)
    {
        trim = SvgWhiteSpaceTrim.None;
        var tokens = value.Split([' ', '\t', '\r', '\n', '\f'], StringSplitOptions.RemoveEmptyEntries);
        if (tokens.Length == 0)
        {
            return false;
        }

        var hasTrim = false;
        for (var i = 0; i < tokens.Length; i++)
        {
            if (!TryParseWhiteSpaceTrimToken(tokens[i], ref trim, ref hasTrim))
            {
                return false;
            }
        }

        return true;
    }

    private static bool TryParseWhiteSpaceTrimToken(string token, ref SvgWhiteSpaceTrim trim, ref bool hasTrim)
    {
        if (IsCssIdentifier(token, "none"))
        {
            if (hasTrim)
            {
                return false;
            }

            hasTrim = true;
            trim = SvgWhiteSpaceTrim.None;
            return true;
        }

        var flag = IsCssIdentifier(token, "discard-before")
            ? SvgWhiteSpaceTrim.DiscardBefore
            : IsCssIdentifier(token, "discard-after")
                ? SvgWhiteSpaceTrim.DiscardAfter
                : IsCssIdentifier(token, "discard-inner")
                    ? SvgWhiteSpaceTrim.DiscardInner
                    : SvgWhiteSpaceTrim.None;
        if (flag == SvgWhiteSpaceTrim.None ||
            trim.HasFlag(flag) ||
            (hasTrim && trim == SvgWhiteSpaceTrim.None))
        {
            return false;
        }

        hasTrim = true;
        trim |= flag;
        return true;
    }

    internal static bool TryParseIsolation(string value, out SvgIsolation isolation)
    {
        switch (value.Trim())
        {
            case var token when string.Equals(token, "auto", StringComparison.OrdinalIgnoreCase):
                isolation = SvgIsolation.Auto;
                return true;
            case var token when string.Equals(token, "isolate", StringComparison.OrdinalIgnoreCase):
                isolation = SvgIsolation.Isolate;
                return true;
            default:
                isolation = SvgIsolation.Auto;
                return false;
        }
    }

    internal static bool TryParseMixBlendMode(string value, out SvgMixBlendMode mixBlendMode)
    {
        switch (value.Trim())
        {
            case var token when string.Equals(token, "normal", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Normal;
                return true;
            case var token when string.Equals(token, "multiply", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Multiply;
                return true;
            case var token when string.Equals(token, "screen", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Screen;
                return true;
            case var token when string.Equals(token, "overlay", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Overlay;
                return true;
            case var token when string.Equals(token, "darken", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Darken;
                return true;
            case var token when string.Equals(token, "lighten", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Lighten;
                return true;
            case var token when string.Equals(token, "color-dodge", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.ColorDodge;
                return true;
            case var token when string.Equals(token, "color-burn", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.ColorBurn;
                return true;
            case var token when string.Equals(token, "hard-light", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.HardLight;
                return true;
            case var token when string.Equals(token, "soft-light", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.SoftLight;
                return true;
            case var token when string.Equals(token, "difference", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Difference;
                return true;
            case var token when string.Equals(token, "exclusion", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Exclusion;
                return true;
            case var token when string.Equals(token, "hue", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Hue;
                return true;
            case var token when string.Equals(token, "saturation", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Saturation;
                return true;
            case var token when string.Equals(token, "color", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Color;
                return true;
            case var token when string.Equals(token, "luminosity", StringComparison.OrdinalIgnoreCase):
                mixBlendMode = SvgMixBlendMode.Luminosity;
                return true;
            default:
                mixBlendMode = SvgMixBlendMode.Normal;
                return false;
        }
    }

    internal static string ToCssText(SvgPaintOrder paintOrder)
    {
        return paintOrder switch
        {
            SvgPaintOrder.Normal => "normal",
            SvgPaintOrder.FillStrokeMarkers => "fill stroke markers",
            SvgPaintOrder.FillMarkersStroke => "fill markers stroke",
            SvgPaintOrder.StrokeFillMarkers => "stroke fill markers",
            SvgPaintOrder.StrokeMarkersFill => "stroke markers fill",
            SvgPaintOrder.MarkersFillStroke => "markers fill stroke",
            SvgPaintOrder.MarkersStrokeFill => "markers stroke fill",
            _ => "normal"
        };
    }

    internal static string ToCssText(SvgWhiteSpace whiteSpace)
    {
        return whiteSpace switch
        {
            SvgWhiteSpace.Pre => "pre",
            SvgWhiteSpace.NoWrap => "nowrap",
            SvgWhiteSpace.PreWrap => "pre-wrap",
            SvgWhiteSpace.BreakSpaces => "break-spaces",
            SvgWhiteSpace.PreLine => "pre-line",
            _ => "normal"
        };
    }

    internal static string ToCssText(SvgWhiteSpaceTrim trim)
    {
        if (trim == SvgWhiteSpaceTrim.None)
        {
            return "none";
        }

        var parts = new List<string>(3);
        if (trim.HasFlag(SvgWhiteSpaceTrim.DiscardBefore))
        {
            parts.Add("discard-before");
        }

        if (trim.HasFlag(SvgWhiteSpaceTrim.DiscardAfter))
        {
            parts.Add("discard-after");
        }

        if (trim.HasFlag(SvgWhiteSpaceTrim.DiscardInner))
        {
            parts.Add("discard-inner");
        }

        return string.Join(" ", parts);
    }

    internal static string ToCssText(SvgIsolation isolation)
    {
        return isolation == SvgIsolation.Isolate ? "isolate" : "auto";
    }

    internal static string ToCssText(SvgMixBlendMode mixBlendMode)
    {
        return mixBlendMode switch
        {
            SvgMixBlendMode.Multiply => "multiply",
            SvgMixBlendMode.Screen => "screen",
            SvgMixBlendMode.Overlay => "overlay",
            SvgMixBlendMode.Darken => "darken",
            SvgMixBlendMode.Lighten => "lighten",
            SvgMixBlendMode.ColorDodge => "color-dodge",
            SvgMixBlendMode.ColorBurn => "color-burn",
            SvgMixBlendMode.HardLight => "hard-light",
            SvgMixBlendMode.SoftLight => "soft-light",
            SvgMixBlendMode.Difference => "difference",
            SvgMixBlendMode.Exclusion => "exclusion",
            SvgMixBlendMode.Hue => "hue",
            SvgMixBlendMode.Saturation => "saturation",
            SvgMixBlendMode.Color => "color",
            SvgMixBlendMode.Luminosity => "luminosity",
            _ => "normal"
        };
    }

    private static void AddMissing(List<string> order, string phase)
    {
        if (!order.Contains(phase))
        {
            order.Add(phase);
        }
    }
}

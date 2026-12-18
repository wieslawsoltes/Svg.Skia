using System;
using System.Collections.Generic;
using System.Globalization;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.DataTypes;
using Svg.FilterEffects;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal sealed partial class SvgSceneFilterContext
{

    private static bool TrySplitCssColorComponents(string value, out List<string> components, out string? alpha)
    {
        components = new List<string>(3);
        alpha = null;

        var commaParts = SplitTopLevelCssArguments(value, ',');
        if (commaParts.Count > 1)
        {
            if (commaParts.Count != 3 && commaParts.Count != 4)
            {
                return false;
            }

            AddFirstThree(components, commaParts);
            alpha = commaParts.Count == 4 ? commaParts[3] : null;
            return true;
        }

        var tokens = SplitCssColorSpaceTokens(value);
        var slashIndex = tokens.IndexOf("/");
        if (slashIndex >= 0)
        {
            if (slashIndex != 3 ||
                tokens.Count != 5 ||
                tokens.LastIndexOf("/") != slashIndex)
            {
                return false;
            }

            AddFirstThree(components, tokens);
            alpha = tokens[4];
            return true;
        }

        if (tokens.Count != 3)
        {
            return false;
        }

        components.AddRange(tokens);
        return true;
    }

    private static void AddFirstThree(List<string> target, List<string> source)
    {
        target.Add(source[0]);
        target.Add(source[1]);
        target.Add(source[2]);
    }

    private static List<string> SplitTopLevelCssArguments(string value, char separator)
    {
        var parts = new List<string>();
        var start = 0;
        var depth = 0;
        var quote = '\0';
        for (var i = 0; i < value.Length; i++)
        {
            var ch = value[i];
            if (quote != '\0')
            {
                if (ch == quote)
                {
                    quote = '\0';
                }

                continue;
            }

            if (ch == '"' || ch == '\'')
            {
                quote = ch;
                continue;
            }

            if (ch == '(')
            {
                depth++;
                continue;
            }

            if (ch == ')' && depth > 0)
            {
                depth--;
                continue;
            }

            if (ch == separator && depth == 0)
            {
                parts.Add(value.Substring(start, i - start).Trim());
                start = i + 1;
            }
        }

        parts.Add(value.Substring(start).Trim());
        return parts;
    }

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

    private static bool TryParseCssRgbComponent(string value, out byte component)
    {
        component = 0;
        var componentText = value.Trim();
        var isPercent = componentText.EndsWith("%", StringComparison.Ordinal);
        if (isPercent)
        {
            componentText = componentText.Substring(0, componentText.Length - 1).Trim();
        }

        if (!float.TryParse(componentText, NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed) ||
            !IsFinite(parsed))
        {
            return false;
        }

        var scaled = isPercent ? parsed * 255f / 100f : parsed;
        component = ToByte(scaled);
        return true;
    }

    private static bool TryParseCssAlpha(string? value, out byte alpha)
    {
        alpha = 255;
        if (string.IsNullOrWhiteSpace(value))
        {
            return true;
        }

        var alphaText = value!.Trim();
        var isPercent = alphaText.EndsWith("%", StringComparison.Ordinal);
        if (isPercent)
        {
            alphaText = alphaText.Substring(0, alphaText.Length - 1).Trim();
        }

        if (!float.TryParse(alphaText, NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed) ||
            !IsFinite(parsed))
        {
            return false;
        }

        var normalized = isPercent ? parsed / 100f : parsed;
        alpha = ToByte(Clamp01(normalized) * 255f);
        return true;
    }

    private static bool TryParseCssHue(string value, out float degrees)
    {
        degrees = default;
        if (!TryParseCssAngleToken(value, out var parsed))
        {
            return false;
        }

        degrees = parsed.Kind == CssCalcValueKind.Angle
            ? parsed.Value * 180f / (float)Math.PI
            : parsed.Value;
        return IsFinite(degrees);
    }

    private static bool TryParseCssPercentage01(string value, out float normalized)
    {
        normalized = default;
        value = value.Trim();
        if (!value.EndsWith("%", StringComparison.Ordinal))
        {
            return false;
        }

        value = value.Substring(0, value.Length - 1).Trim();
        if (!float.TryParse(value, NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed) ||
            !IsFinite(parsed))
        {
            return false;
        }

        normalized = Clamp01(parsed / 100f);
        return true;
    }

    private static SKColor CreateColorFromHsl(float hueDegrees, float saturation, float lightness, byte alpha)
    {
        var hue = hueDegrees % 360f;
        if (hue < 0f)
        {
            hue += 360f;
        }

        var h = hue / 360f;
        var s = Clamp01(saturation);
        var l = Clamp01(lightness);
        if (Math.Abs(s) <= float.Epsilon)
        {
            var gray = ToByte(l * 255f);
            return new SKColor(gray, gray, gray, alpha);
        }

        var q = l < 0.5f ? l * (1f + s) : l + s - (l * s);
        var p = (2f * l) - q;
        var r = HueToRgb(p, q, h + (1f / 3f));
        var g = HueToRgb(p, q, h);
        var b = HueToRgb(p, q, h - (1f / 3f));

        return new SKColor(ToByte(r * 255f), ToByte(g * 255f), ToByte(b * 255f), alpha);
    }

    private static float HueToRgb(float p, float q, float t)
    {
        if (t < 0f)
        {
            t += 1f;
        }

        if (t > 1f)
        {
            t -= 1f;
        }

        if (t < 1f / 6f)
        {
            return p + ((q - p) * 6f * t);
        }

        if (t < 1f / 2f)
        {
            return q;
        }

        if (t < 2f / 3f)
        {
            return p + ((q - p) * ((2f / 3f) - t) * 6f);
        }

        return p;
    }

    private static byte ToByte(float value)
    {
        return (byte)Math.Round(Clamp(value, 0f, 255f));
    }

    private static float Clamp01(float value)
        => Clamp(value, 0f, 1f);

    private static float Clamp(float value, float min, float max)
    {
        if (value < min)
        {
            return min;
        }

        return value > max ? max : value;
    }

    private static SKColor GetCurrentColor(SvgVisualElement? visualElement)
    {
        if (visualElement is { })
        {
            var colorServer = SvgDeferredPaintServer.TryGet<SvgColourServer>(visualElement.Color, visualElement);
            if (colorServer is { })
            {
                var color = colorServer.Colour;
                return new SKColor(color.R, color.G, color.B, color.A);
            }
        }

        return new SKColor(0, 0, 0, 255);
    }

    private static bool TryParseCssHexColorWithAlpha(string value, out SKColor color)
    {
        color = default;
        if (value.Length != 5 && value.Length != 9)
        {
            return false;
        }

        if (value[0] != '#')
        {
            return false;
        }

        if (value.Length == 5)
        {
            var red = FromHex(value[1]);
            var green = FromHex(value[2]);
            var blue = FromHex(value[3]);
            var alpha = FromHex(value[4]);
            if (red < 0 || green < 0 || blue < 0 || alpha < 0)
            {
                return false;
            }

            color = new SKColor(ExpandHex(red), ExpandHex(green), ExpandHex(blue), ExpandHex(alpha));
            return true;
        }

        if (!TryParseHexByte(value, 1, out var r) ||
            !TryParseHexByte(value, 3, out var g) ||
            !TryParseHexByte(value, 5, out var b) ||
            !TryParseHexByte(value, 7, out var a))
        {
            return false;
        }

        color = new SKColor(r, g, b, a);
        return true;
    }

    private static byte ExpandHex(int value)
        => (byte)((value << 4) | value);

    private static bool TryParseHexByte(string value, int index, out byte result)
    {
        var high = FromHex(value[index]);
        var low = FromHex(value[index + 1]);
        if (high < 0 || low < 0)
        {
            result = 0;
            return false;
        }

        result = (byte)((high << 4) | low);
        return true;
    }

    private static int FromHex(char ch)
    {
        if (ch >= '0' && ch <= '9')
        {
            return ch - '0';
        }

        if (ch >= 'a' && ch <= 'f')
        {
            return ch - 'a' + 10;
        }

        if (ch >= 'A' && ch <= 'F')
        {
            return ch - 'A' + 10;
        }

        return -1;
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

    private static void SkipCssWhitespace(string value, ref int index)
    {
        while (index < value.Length && char.IsWhiteSpace(value[index]))
        {
            index++;
        }
    }

    private static bool IsOnlyCssWhitespace(string value, int index)
    {
        while (index < value.Length)
        {
            if (!char.IsWhiteSpace(value[index]))
            {
                return false;
            }

            index++;
        }

        return true;
    }

    private static float[] CreateIdentityColorMatrix()
        =>
        [
            1f, 0f, 0f, 0f, 0f,
            0f, 1f, 0f, 0f, 0f,
            0f, 0f, 1f, 0f, 0f,
            0f, 0f, 0f, 1f, 0f
        ];

    private static float[] CreateBrightnessMatrix(float amount)
        =>
        [
            amount, 0f, 0f, 0f, 0f,
            0f, amount, 0f, 0f, 0f,
            0f, 0f, amount, 0f, 0f,
            0f, 0f, 0f, 1f, 0f
        ];

    private static float[] CreateContrastMatrix(float amount)
    {
        var intercept = 0.5f * (1f - amount);
        return
        [
            amount, 0f, 0f, 0f, intercept,
            0f, amount, 0f, 0f, intercept,
            0f, 0f, amount, 0f, intercept,
            0f, 0f, 0f, 1f, 0f
        ];
    }

    private static float[] CreateGrayscaleMatrix(float amount)
        => InterpolateColorMatrices(CreateIdentityColorMatrix(), CreateSaturateMatrix(0f), amount);

    private static float[] CreateHueRotateMatrix(float radians)
    {
        var cos = (float)Math.Cos(radians);
        var sin = (float)Math.Sin(radians);
        return
        [
            0.213f + (0.787f * cos) - (0.213f * sin),
            0.715f - (0.715f * cos) - (0.715f * sin),
            0.072f - (0.072f * cos) + (0.928f * sin),
            0f,
            0f,
            0.213f - (0.213f * cos) + (0.143f * sin),
            0.715f + (0.285f * cos) + (0.140f * sin),
            0.072f - (0.072f * cos) - (0.283f * sin),
            0f,
            0f,
            0.213f - (0.213f * cos) - (0.787f * sin),
            0.715f - (0.715f * cos) + (0.715f * sin),
            0.072f + (0.928f * cos) + (0.072f * sin),
            0f,
            0f,
            0f, 0f, 0f, 1f, 0f
        ];
    }

    private static float[] CreateInvertMatrix(float amount)
    {
        var slope = 1f - (2f * amount);
        var intercept = amount;
        return
        [
            slope, 0f, 0f, 0f, intercept,
            0f, slope, 0f, 0f, intercept,
            0f, 0f, slope, 0f, intercept,
            0f, 0f, 0f, 1f, 0f
        ];
    }

    private static float[] CreateOpacityMatrix(float amount)
        =>
        [
            1f, 0f, 0f, 0f, 0f,
            0f, 1f, 0f, 0f, 0f,
            0f, 0f, 1f, 0f, 0f,
            0f, 0f, 0f, amount, 0f
        ];

    private static float[] CreateSaturateMatrix(float amount)
        =>
        [
            0.213f + (0.787f * amount), 0.715f - (0.715f * amount), 0.072f - (0.072f * amount), 0f, 0f,
            0.213f - (0.213f * amount), 0.715f + (0.285f * amount), 0.072f - (0.072f * amount), 0f, 0f,
            0.213f - (0.213f * amount), 0.715f - (0.715f * amount), 0.072f + (0.928f * amount), 0f, 0f,
            0f, 0f, 0f, 1f, 0f
        ];

    private static float[] CreateSepiaMatrix(float amount)
    {
        var sepia = new float[]
        {
            0.393f, 0.769f, 0.189f, 0f, 0f,
            0.349f, 0.686f, 0.168f, 0f, 0f,
            0.272f, 0.534f, 0.131f, 0f, 0f,
            0f, 0f, 0f, 1f, 0f
        };
        return InterpolateColorMatrices(CreateIdentityColorMatrix(), sepia, amount);
    }
}

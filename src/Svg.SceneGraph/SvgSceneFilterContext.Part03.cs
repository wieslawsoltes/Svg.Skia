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

    private static bool TryParseCssFilterList(string value, SvgVisualElement? visualElement, SKRect bounds, bool allowUnitlessLengths, out IReadOnlyList<CssFilterStep> steps)
    {
        List<CssFilterStep>? parsedSteps = null;
        steps = s_emptyCssFilterSteps;
        var index = 0;

        while (index < value.Length)
        {
            SkipCssWhitespace(value, ref index);
            if (index >= value.Length)
            {
                break;
            }

            if (TryConsumeCssUrl(value, ref index, out var filterUri))
            {
                if (filterUri is null)
                {
                    return false;
                }

                parsedSteps ??= new List<CssFilterStep>();
                parsedSteps.Add(new CssFilterStep(filterUri));
                continue;
            }

            var nameStart = index;
            while (index < value.Length && (char.IsLetter(value[index]) || value[index] == '-'))
            {
                index++;
            }

            if (index == nameStart)
            {
                return false;
            }

            var name = value.Substring(nameStart, index - nameStart).ToLowerInvariant();
            SkipCssWhitespace(value, ref index);
            if (index >= value.Length || value[index] != '(')
            {
                return false;
            }

            var argsStart = ++index;
            var depth = 1;
            while (index < value.Length && depth > 0)
            {
                if (value[index] == '(')
                {
                    depth++;
                }
                else if (value[index] == ')')
                {
                    depth--;
                }

                index++;
            }

            if (depth != 0)
            {
                return false;
            }

            var args = value.Substring(argsStart, index - argsStart - 1).Trim();
            if (!TryParseCssFilterFunction(name, args, visualElement, bounds, allowUnitlessLengths, out var function))
            {
                return false;
            }

            parsedSteps ??= new List<CssFilterStep>();
            parsedSteps.Add(new CssFilterStep(function));
        }

        steps = parsedSteps ?? s_emptyCssFilterSteps;
        return true;
    }

    private static bool TryParseCssFilterFunction(string name, string args, SvgVisualElement? visualElement, SKRect bounds, bool allowUnitlessLengths, out CssFilterFunction function)
    {
        function = default;

        switch (name)
        {
            case "blur":
                return TryParseCssLengthOrDefault(args, 0f, visualElement, bounds, allowUnitlessLengths, out var blur) &&
                       blur >= 0f &&
                       TryCreateFunction(name, new[] { blur }, out function);
            case "brightness":
                return TryParseCssFactorOrDefault(args, 1f, allowNegative: false, clampUnit: false, out var brightness) &&
                       TryCreateFunction(name, new[] { brightness }, out function);
            case "contrast":
                return TryParseCssFactorOrDefault(args, 1f, allowNegative: false, clampUnit: false, out var contrast) &&
                       TryCreateFunction(name, new[] { contrast }, out function);
            case "grayscale":
                return TryParseCssFactorOrDefault(args, 1f, allowNegative: false, clampUnit: true, out var grayscale) &&
                       TryCreateFunction(name, new[] { grayscale }, out function);
            case "hue-rotate":
                return TryParseCssAngleOrDefault(args, 0f, out var radians) &&
                       TryCreateFunction(name, new[] { radians }, out function);
            case "invert":
                return TryParseCssFactorOrDefault(args, 1f, allowNegative: false, clampUnit: true, out var invert) &&
                       TryCreateFunction(name, new[] { invert }, out function);
            case "opacity":
                return TryParseCssFactorOrDefault(args, 1f, allowNegative: false, clampUnit: true, out var opacity) &&
                       TryCreateFunction(name, new[] { opacity }, out function);
            case "saturate":
                return TryParseCssFactorOrDefault(args, 1f, allowNegative: false, clampUnit: false, out var saturate) &&
                       TryCreateFunction(name, new[] { saturate }, out function);
            case "sepia":
                return TryParseCssFactorOrDefault(args, 1f, allowNegative: false, clampUnit: true, out var sepia) &&
                       TryCreateFunction(name, new[] { sepia }, out function);
            case "drop-shadow":
                return TryParseCssDropShadow(args, visualElement, bounds, allowUnitlessLengths, out function);
            default:
                return false;
        }
    }

    private static bool TryParseCssDropShadow(string args, SvgVisualElement? visualElement, SKRect bounds, bool allowUnitlessLengths, out CssFilterFunction function)
    {
        function = default;
        var tokens = SplitCssFilterArgs(args);
        if (tokens.Count < 2)
        {
            return false;
        }

        SKColor color = GetCurrentColor(visualElement);
        var lengths = new List<float>(3);
        foreach (var token in tokens)
        {
            if (lengths.Count < 3 && TryParseCssLength(token, visualElement, bounds, allowUnitlessLengths, out var length))
            {
                lengths.Add(length);
                continue;
            }

            if (!TryParseCssColor(token, visualElement, out color))
            {
                return false;
            }
        }

        if (lengths.Count < 2)
        {
            return false;
        }

        var blur = lengths.Count >= 3 ? lengths[2] : 0f;
        if (blur < 0f)
        {
            return false;
        }

        function = new CssFilterFunction("drop-shadow", new[] { lengths[0], lengths[1], blur }, color);
        return true;
    }

    private static bool TryCreateFunction(string name, float[] values, out CssFilterFunction function)
    {
        function = new CssFilterFunction(name, values, new SKColor(0, 0, 0, 255));
        return true;
    }

    private static bool TryParseCssLengthOrDefault(string value, float defaultValue, SvgVisualElement? visualElement, SKRect bounds, bool allowUnitlessLengths, out float length)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            length = defaultValue;
            return true;
        }

        return TryParseCssLength(value, visualElement, bounds, allowUnitlessLengths, out length);
    }

    private static bool TryParseCssLength(string value, SvgVisualElement? visualElement, SKRect bounds, bool allowUnitlessLengths, out float length)
    {
        value = value.Trim();
        if (TryEvaluateCssMath(value, (string token, out CssCalcValue parsed) => TryParseCssLengthToken(token, visualElement, bounds, out parsed), out var calcValue))
        {
            length = calcValue.Value;
            return (allowUnitlessLengths || IsCssLengthValue(calcValue)) && IsFinite(length);
        }

        if (StartsWithCssMathFunction(value))
        {
            length = default;
            return false;
        }

        if (TryParseCssLengthToken(value, visualElement, bounds, out var parsedLength))
        {
            length = parsedLength.Value;
            return allowUnitlessLengths || IsCssLengthValue(parsedLength);
        }

        length = default;
        return false;
    }

    private static bool IsCssLengthValue(CssCalcValue value)
    {
        return value.Kind == CssCalcValueKind.Length ||
               (value.Kind == CssCalcValueKind.Number && Math.Abs(value.Value) <= float.Epsilon);
    }

    private static bool TryParseCssLengthToken(string value, SvgVisualElement? visualElement, SKRect bounds, out CssCalcValue length)
    {
        length = default;
        value = value.Trim();
        if (float.TryParse(value, NumberStyles.Float, CultureInfo.InvariantCulture, out var amount) && IsFinite(amount))
        {
            length = new CssCalcValue(amount, CssCalcValueKind.Number);
            return true;
        }

        try
        {
            var unit = SvgUnitConverter.Parse(value.AsSpan());
            if (unit.Type == SvgUnitType.Percentage || unit.IsEmpty || unit.IsNone)
            {
                return false;
            }

            var deviceValue = unit.ToDeviceValue(UnitRenderingType.Other, visualElement, bounds);
            if (IsFinite(deviceValue))
            {
                length = new CssCalcValue(deviceValue, CssCalcValueKind.Length);
                return true;
            }
        }
        catch (FormatException)
        {
            // Invalid lengths make the whole CSS filter function invalid.
        }

        return false;
    }

    private static bool TryParseCssFactorOrDefault(string value, float defaultValue, bool allowNegative, bool clampUnit, out float factor)
    {
        value = value.Trim();
        if (value.Length == 0)
        {
            factor = defaultValue;
            return true;
        }

        if (TryEvaluateCssMath(value, TryParseCssFactorToken, out var calcValue))
        {
            factor = calcValue.Value;
            if (!allowNegative && factor < 0f)
            {
                return false;
            }

            if (clampUnit)
            {
                factor = Math.Min(Math.Max(factor, 0f), 1f);
            }

            return true;
        }

        if (StartsWithCssMathFunction(value))
        {
            factor = default;
            return false;
        }

        if (!TryParseCssFactorToken(value, out var parsedFactor))
        {
            factor = default;
            return false;
        }

        factor = parsedFactor.Value;
        if (!allowNegative && factor < 0f)
        {
            return false;
        }

        if (clampUnit)
        {
            factor = Math.Min(Math.Max(factor, 0f), 1f);
        }

        return true;
    }

    private static bool TryParseCssFactorToken(string value, out CssCalcValue factor)
    {
        value = value.Trim();
        var isPercent = value.EndsWith("%", StringComparison.Ordinal);
        if (isPercent)
        {
            value = value.Substring(0, value.Length - 1);
        }

        if (!float.TryParse(value, NumberStyles.Float, CultureInfo.InvariantCulture, out var amount) || !IsFinite(amount))
        {
            factor = default;
            return false;
        }

        if (isPercent)
        {
            amount /= 100f;
        }

        factor = new CssCalcValue(amount, CssCalcValueKind.Number);
        return true;
    }

    private static bool TryParseCssAngleOrDefault(string value, float defaultValue, out float radians)
    {
        value = value.Trim();
        if (value.Length == 0)
        {
            radians = defaultValue;
            return true;
        }

        if (TryEvaluateCssMath(value, TryParseCssAngleToken, out var calcValue))
        {
            radians = calcValue.Kind == CssCalcValueKind.Number
                ? calcValue.Value * ((float)Math.PI / 180f)
                : calcValue.Value;
            return IsFinite(radians);
        }

        if (StartsWithCssMathFunction(value))
        {
            radians = default;
            return false;
        }

        if (TryParseCssAngleToken(value, out var parsedAngle))
        {
            radians = parsedAngle.Kind == CssCalcValueKind.Number
                ? parsedAngle.Value * ((float)Math.PI / 180f)
                : parsedAngle.Value;
            return true;
        }

        radians = default;
        return false;
    }

    private static bool TryParseCssAngleToken(string value, out CssCalcValue radians)
    {
        value = value.Trim();
        var multiplier = (float)Math.PI / 180f;
        var hasAngleUnit = false;
        if (value.EndsWith("deg", StringComparison.OrdinalIgnoreCase))
        {
            value = value.Substring(0, value.Length - 3);
            hasAngleUnit = true;
        }
        else if (value.EndsWith("grad", StringComparison.OrdinalIgnoreCase))
        {
            value = value.Substring(0, value.Length - 4);
            multiplier = (float)Math.PI / 200f;
            hasAngleUnit = true;
        }
        else if (value.EndsWith("rad", StringComparison.OrdinalIgnoreCase))
        {
            value = value.Substring(0, value.Length - 3);
            multiplier = 1f;
            hasAngleUnit = true;
        }
        else if (value.EndsWith("turn", StringComparison.OrdinalIgnoreCase))
        {
            value = value.Substring(0, value.Length - 4);
            multiplier = (float)Math.PI * 2f;
            hasAngleUnit = true;
        }

        if (!float.TryParse(value, NumberStyles.Float, CultureInfo.InvariantCulture, out var amount) || !IsFinite(amount))
        {
            radians = default;
            return false;
        }

        radians = hasAngleUnit
            ? new CssCalcValue(amount * multiplier, CssCalcValueKind.Angle)
            : new CssCalcValue(amount, CssCalcValueKind.Number);
        return true;
    }

    private static bool TryEvaluateCssMath(string value, CssCalcTokenParser tokenParser, out CssCalcValue result)
    {
        result = default;
        value = value.Trim();
        if (!StartsWithCssMathFunction(value))
        {
            return false;
        }

        var parser = new CssCalcParser(value, tokenParser);
        return parser.TryParse(out result);
    }

    private static bool StartsWithCssMathFunction(string value)
    {
        value = value.TrimStart();
        return value.StartsWith("calc(", StringComparison.OrdinalIgnoreCase) ||
               value.StartsWith("min(", StringComparison.OrdinalIgnoreCase) ||
               value.StartsWith("max(", StringComparison.OrdinalIgnoreCase) ||
               value.StartsWith("clamp(", StringComparison.OrdinalIgnoreCase);
    }

    private static bool TryParseCssColor(string value, SvgVisualElement? visualElement, out SKColor color)
    {
        value = value.Trim();
        if (string.Equals(value, "currentColor", StringComparison.OrdinalIgnoreCase))
        {
            color = GetCurrentColor(visualElement);
            return true;
        }

        if (SvgPaintServerFactory.TryParseCssConcreteColor(value, out var parsed))
        {
            color = new SKColor(parsed.R, parsed.G, parsed.B, parsed.A);
            return true;
        }

        color = default;
        return false;
    }

    private static bool TryParseCssFunctionalColor(string value, out SKColor color)
    {
        return TryParseCssRgbColorFunction(value, out color) ||
               TryParseCssHslColorFunction(value, out color);
    }

    private static bool TryParseCssRgbColorFunction(string value, out SKColor color)
    {
        color = default;
        if (!TryGetCssFunctionContent(value, "rgb", "rgba", out var content) ||
            !TrySplitCssColorComponents(content, out var components, out var alphaToken) ||
            components.Count != 3)
        {
            return false;
        }

        if (!TryParseCssRgbComponent(components[0], out var red) ||
            !TryParseCssRgbComponent(components[1], out var green) ||
            !TryParseCssRgbComponent(components[2], out var blue) ||
            !TryParseCssAlpha(alphaToken, out var alpha))
        {
            return false;
        }

        color = new SKColor(red, green, blue, alpha);
        return true;
    }

    private static bool TryParseCssHslColorFunction(string value, out SKColor color)
    {
        color = default;
        if (!TryGetCssFunctionContent(value, "hsl", "hsla", out var content) ||
            !TrySplitCssColorComponents(content, out var components, out var alphaToken) ||
            components.Count != 3)
        {
            return false;
        }

        if (!TryParseCssHue(components[0], out var hue) ||
            !TryParseCssPercentage01(components[1], out var saturation) ||
            !TryParseCssPercentage01(components[2], out var lightness) ||
            !TryParseCssAlpha(alphaToken, out var alpha))
        {
            return false;
        }

        color = CreateColorFromHsl(hue, saturation, lightness, alpha);
        return true;
    }

    private static bool TryGetCssFunctionContent(string value, string name, string alias, out string content)
    {
        content = string.Empty;
        var openParenthesis = value.IndexOf('(');
        if (openParenthesis <= 0 ||
            !TryFindCssFunctionEnd(value, openParenthesis, out var closeParenthesis) ||
            closeParenthesis != value.Length - 1)
        {
            return false;
        }

        var functionName = value.Substring(0, openParenthesis).Trim();
        if (!functionName.Equals(name, StringComparison.OrdinalIgnoreCase) &&
            !functionName.Equals(alias, StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        content = value.Substring(openParenthesis + 1, closeParenthesis - openParenthesis - 1).Trim();
        return content.Length > 0;
    }

    private static bool TryFindCssFunctionEnd(string value, int openParenthesisIndex, out int closeParenthesisIndex)
    {
        closeParenthesisIndex = -1;
        var quote = '\0';
        var escape = false;
        var depth = 0;
        for (var i = openParenthesisIndex; i < value.Length; i++)
        {
            var ch = value[i];
            if (quote != '\0')
            {
                if (escape)
                {
                    escape = false;
                }
                else if (ch == '\\')
                {
                    escape = true;
                }
                else if (ch == quote)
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

            if (ch == ')')
            {
                depth--;
                if (depth == 0)
                {
                    closeParenthesisIndex = i;
                    return true;
                }

                if (depth < 0)
                {
                    return false;
                }
            }
        }

        return false;
    }
}

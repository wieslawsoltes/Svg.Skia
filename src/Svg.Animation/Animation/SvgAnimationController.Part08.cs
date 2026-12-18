using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Drawing;
using System.Globalization;
using System.Linq;
using System.Text;
using SkiaSharp;
using Svg.Transforms;

namespace Svg.Skia;

public sealed partial class SvgAnimationController
{

    private static bool IsPathNumberContinuation(ReadOnlySpan<char> span, int index)
    {
        var ch = span[index];
        if (char.IsWhiteSpace(ch) || ch == ',' || IsSvgPathCommand(ch))
        {
            return false;
        }

        if ((ch == '-' || ch == '+') && index > 0)
        {
            var previous = span[index - 1];
            return previous == 'e' || previous == 'E';
        }

        return true;
    }

    private static bool IsSvgPathCommand(char ch)
    {
        return ch is 'M' or 'm' or
            'Z' or 'z' or
            'L' or 'l' or
            'H' or 'h' or
            'V' or 'v' or
            'C' or 'c' or
            'S' or 's' or
            'Q' or 'q' or
            'T' or 't' or
            'A' or 'a';
    }

    private static void AppendPathToken(StringBuilder builder, string token)
    {
        if (builder.Length > 0)
        {
            builder.Append(' ');
        }

        builder.Append(token);
    }

    private static bool TryInterpolateTypedValue(object? fromObject, object? toObject, float progress, out string result)
    {
        result = string.Empty;

        switch (fromObject)
        {
            case float fromFloat when toObject is float toFloat:
                result = Lerp(fromFloat, toFloat, progress).ToSvgString();
                return true;
            case double fromDouble when toObject is double toDouble:
                result = Lerp((float)fromDouble, (float)toDouble, progress).ToSvgString();
                return true;
            case int fromInt when toObject is int toInt:
                result = Lerp(fromInt, toInt, progress).ToSvgString();
                return true;
            case SvgUnit fromUnit when toObject is SvgUnit toUnit:
                return TryInterpolateSvgUnit(fromUnit, toUnit, progress, out result);
            case SvgPaintServer fromPaint when toObject is SvgPaintServer toPaint:
                return TryInterpolatePaint(fromPaint, toPaint, progress, out result);
            case SvgColourServer fromColour when toObject is SvgColourServer toColour:
                return TryInterpolateColor(fromColour.Colour, toColour.Colour, progress, out result);
            default:
                return false;
        }
    }

    private static bool TryInterpolateNumeric(string fromValue, string toValue, float progress, out string result)
    {
        result = string.Empty;

        if (!SvgAnimationParser.TryParseInvariantFloat(fromValue, out var fromNumber) ||
            !SvgAnimationParser.TryParseInvariantFloat(toValue, out var toNumber))
        {
            return false;
        }

        result = Lerp(fromNumber, toNumber, progress).ToSvgString();
        return true;
    }

    private static bool TryInterpolateSvgUnit(string fromValue, string toValue, float progress, out string result)
    {
        result = string.Empty;

        if (!TryConvertStringToType(fromValue, typeof(SvgUnit), converter: null, context: null, out var fromObject) ||
            !TryConvertStringToType(toValue, typeof(SvgUnit), converter: null, context: null, out var toObject) ||
            fromObject is not SvgUnit fromUnit ||
            toObject is not SvgUnit toUnit)
        {
            return false;
        }

        return TryInterpolateSvgUnit(fromUnit, toUnit, progress, out result);
    }

    private static bool TryInterpolateSvgUnit(SvgUnit fromUnit, SvgUnit toUnit, float progress, out string result)
    {
        result = string.Empty;

        if (fromUnit.Type != toUnit.Type)
        {
            return false;
        }

        var unit = new SvgUnit(fromUnit.Type, Lerp(fromUnit.Value, toUnit.Value, progress));
        result = unit.ToString();
        return true;
    }

    private static bool TryInterpolatePaint(SvgPaintServer fromPaint, SvgPaintServer toPaint, float progress, out string result)
    {
        result = string.Empty;
        return TryGetColor(fromPaint, out var fromColor) &&
               TryGetColor(toPaint, out var toColor) &&
               TryInterpolateColor(fromColor, toColor, progress, out result);
    }

    private static bool TryInterpolateColor(string fromValue, string toValue, float progress, out string result)
    {
        result = string.Empty;

        if (!TryGetColor(fromValue, out var fromColor) || !TryGetColor(toValue, out var toColor))
        {
            return false;
        }

        return TryInterpolateColor(fromColor, toColor, progress, out result);
    }

    private static bool TryInterpolateColor(Color fromColor, Color toColor, float progress, out string result)
    {
        var color = Color.FromArgb(
            ClampToByte(Lerp(fromColor.A, toColor.A, progress)),
            ClampToByte(Lerp(fromColor.R, toColor.R, progress)),
            ClampToByte(Lerp(fromColor.G, toColor.G, progress)),
            ClampToByte(Lerp(fromColor.B, toColor.B, progress)));

        result = FormatColor(color);
        return true;
    }

    private static string FormatColor(Color color)
    {
        if (color.A == byte.MaxValue)
        {
            return new SvgColourServer(color).ToString();
        }

        return string.Format(
            CultureInfo.InvariantCulture,
            "#{0:x2}{1:x2}{2:x2}{3:x2}",
            color.R,
            color.G,
            color.B,
            color.A);
    }

    private static byte ClampToByte(float value)
    {
        if (value <= byte.MinValue)
        {
            return byte.MinValue;
        }

        if (value >= byte.MaxValue)
        {
            return byte.MaxValue;
        }

        return (byte)Math.Round(value, MidpointRounding.AwayFromZero);
    }

    private static bool TryGetColor(string value, out Color color)
    {
        color = default;

        if (!SvgAnimationParser.TryGetTrimmedString(value, out var trimmed))
        {
            return false;
        }

        try
        {
            var paint = s_paintServerConverter.ConvertFrom(null, CultureInfo.InvariantCulture, trimmed) as SvgPaintServer;
            return TryGetColor(paint, out color);
        }
        catch
        {
            return false;
        }
    }

    private static bool TryGetColor(SvgPaintServer? paintServer, out Color color)
    {
        return TryGetColor(paintServer, styleOwner: null, out color);
    }

    private static bool TryGetColor(object? value, SvgElement? styleOwner, out Color color)
    {
        switch (value)
        {
            case SvgPaintServer paintServer:
                return TryGetColor(paintServer, styleOwner, out color);
            case string stringValue:
                return TryGetColor(stringValue, out color);
            default:
                color = default;
                return false;
        }
    }

    private static bool TryGetColor(SvgPaintServer? paintServer, SvgElement? styleOwner, out Color color)
    {
        if (paintServer == SvgPaintServer.None ||
            paintServer == SvgPaintServer.Inherit ||
            paintServer == SvgPaintServer.NotSet)
        {
            color = default;
            return false;
        }

        if (paintServer is SvgDeferredPaintServer && styleOwner is not null)
        {
            var deferredColourServer = SvgDeferredPaintServer.TryGet<SvgColourServer>(paintServer, styleOwner);
            if (deferredColourServer is not null)
            {
                color = deferredColourServer.Colour;
                return true;
            }
        }

        if (paintServer is SvgColourServer colourServer)
        {
            color = colourServer.Colour;
            return true;
        }

        color = default;
        return false;
    }

    private static bool TryAddValue(AnimationBinding binding, string baseValue, string byValue, out string result)
    {
        result = string.Empty;

        if (binding.PropertyType is { } propertyType &&
            TryConvertStringToType(baseValue, propertyType, binding.ValueConverter, binding.ValueContext, out var baseObject) &&
            TryConvertStringToType(byValue, propertyType, binding.ValueConverter, binding.ValueContext, out var byObject) &&
            TryAddTypedValue(baseObject, byObject, out result))
        {
            return true;
        }

        if (TryConvertStringToType(baseValue, typeof(SvgUnit), converter: null, context: null, out var baseUnitObject) &&
            TryConvertStringToType(byValue, typeof(SvgUnit), converter: null, context: null, out var byUnitObject) &&
            baseUnitObject is SvgUnit baseUnit &&
            byUnitObject is SvgUnit byUnit &&
            baseUnit.Type == byUnit.Type)
        {
            result = new SvgUnit(baseUnit.Type, baseUnit.Value + byUnit.Value).ToString();
            return true;
        }

        if (TryAddNumberLists(baseValue, byValue, out result))
        {
            return true;
        }

        if (SvgAnimationParser.TryParseInvariantFloat(baseValue, out var baseNumber) &&
            SvgAnimationParser.TryParseInvariantFloat(byValue, out var byNumber))
        {
            result = (baseNumber + byNumber).ToSvgString();
            return true;
        }

        if (TryGetColor(baseValue, out var baseColor) &&
            TryGetColor(byValue, out var byColor))
        {
            result = FormatColor(Color.FromArgb(
                ClampToByte(baseColor.A + byColor.A),
                ClampToByte(baseColor.R + byColor.R),
                ClampToByte(baseColor.G + byColor.G),
                ClampToByte(baseColor.B + byColor.B)));
            return true;
        }

        return false;
    }

    private static bool TrySubtractValue(AnimationBinding binding, string endValue, string startValue, bool forceColorInterpolation, out string result)
    {
        result = string.Empty;

        if (binding.PropertyType is { } propertyType &&
            TryConvertStringToType(endValue, propertyType, binding.ValueConverter, binding.ValueContext, out var endObject) &&
            TryConvertStringToType(startValue, propertyType, binding.ValueConverter, binding.ValueContext, out var startObject) &&
            TrySubtractTypedValue(endObject, startObject, out result))
        {
            return true;
        }

        if (TryConvertStringToType(endValue, typeof(SvgUnit), converter: null, context: null, out var endUnitObject) &&
            TryConvertStringToType(startValue, typeof(SvgUnit), converter: null, context: null, out var startUnitObject) &&
            endUnitObject is SvgUnit endUnit &&
            startUnitObject is SvgUnit startUnit &&
            endUnit.Type == startUnit.Type)
        {
            result = new SvgUnit(endUnit.Type, endUnit.Value - startUnit.Value).ToString();
            return true;
        }

        if (TrySubtractNumberLists(endValue, startValue, out result))
        {
            return true;
        }

        if (SvgAnimationParser.TryParseInvariantFloat(endValue, out var endNumber) &&
            SvgAnimationParser.TryParseInvariantFloat(startValue, out var startNumber))
        {
            result = (endNumber - startNumber).ToSvgString();
            return true;
        }

        return false;
    }

    private static bool TryScaleValue(AnimationBinding binding, string value, int factor, bool forceColorInterpolation, out string result)
    {
        result = string.Empty;

        if (factor == 0)
        {
            result = "0";
            return true;
        }

        if (binding.PropertyType is { } propertyType &&
            TryConvertStringToType(value, propertyType, binding.ValueConverter, binding.ValueContext, out var valueObject) &&
            TryScaleTypedValue(valueObject, factor, out result))
        {
            return true;
        }

        if (TryConvertStringToType(value, typeof(SvgUnit), converter: null, context: null, out var unitObject) &&
            unitObject is SvgUnit unit)
        {
            result = new SvgUnit(unit.Type, unit.Value * factor).ToString();
            return true;
        }

        if (TryScaleNumberList(value, factor, out result))
        {
            return true;
        }

        if (SvgAnimationParser.TryParseInvariantFloat(value, out var numeric))
        {
            result = (numeric * factor).ToSvgString();
            return true;
        }

        return false;
    }

    private static bool TryAddNumberLists(string leftValue, string rightValue, out string result)
    {
        return TryCombineNumberLists(leftValue, rightValue, static (left, right) => left + right, out result);
    }

    private static bool TrySubtractNumberLists(string leftValue, string rightValue, out string result)
    {
        return TryCombineNumberLists(leftValue, rightValue, static (left, right) => left - right, out result);
    }

    private static bool TryCombineNumberLists(string leftValue, string rightValue, Func<float, float, float> combine, out string result)
    {
        result = string.Empty;

        var leftNumbers = SvgAnimationParser.ParseNumberList(leftValue);
        var rightNumbers = SvgAnimationParser.ParseNumberList(rightValue);
        if (leftNumbers.Length == 0 || leftNumbers.Length != rightNumbers.Length)
        {
            return false;
        }

        var values = new string[leftNumbers.Length];
        for (var index = 0; index < values.Length; index++)
        {
            values[index] = combine(leftNumbers[index], rightNumbers[index]).ToSvgString();
        }

        result = string.Join(" ", values);
        return true;
    }

    private static bool TryScaleNumberList(string value, int factor, out string result)
    {
        result = string.Empty;

        var numbers = SvgAnimationParser.ParseNumberList(value);
        if (numbers.Length == 0)
        {
            return false;
        }

        var values = new string[numbers.Length];
        for (var index = 0; index < values.Length; index++)
        {
            values[index] = (numbers[index] * factor).ToSvgString();
        }

        result = string.Join(" ", values);
        return true;
    }

    private static bool TryAddTypedValue(object? baseObject, object? byObject, out string result)
    {
        result = string.Empty;

        switch (baseObject)
        {
            case float baseFloat when byObject is float byFloat:
                result = (baseFloat + byFloat).ToSvgString();
                return true;
            case double baseDouble when byObject is double byDouble:
                result = ((float)(baseDouble + byDouble)).ToSvgString();
                return true;
            case int baseInt when byObject is int byInt:
                result = ((float)(baseInt + byInt)).ToSvgString();
                return true;
            case SvgUnit baseUnit when byObject is SvgUnit byUnit && baseUnit.Type == byUnit.Type:
                result = new SvgUnit(baseUnit.Type, baseUnit.Value + byUnit.Value).ToString();
                return true;
            case SvgPaintServer basePaint when byObject is SvgPaintServer byPaint:
                if (TryGetColor(basePaint, out var baseColor) && TryGetColor(byPaint, out var byColor))
                {
                    result = FormatColor(Color.FromArgb(
                        ClampToByte(baseColor.A + byColor.A),
                        ClampToByte(baseColor.R + byColor.R),
                        ClampToByte(baseColor.G + byColor.G),
                        ClampToByte(baseColor.B + byColor.B)));
                    return true;
                }

                return false;
            default:
                return false;
        }
    }

    private static bool TrySubtractTypedValue(object? endObject, object? startObject, out string result)
    {
        result = string.Empty;

        switch (endObject)
        {
            case float endFloat when startObject is float startFloat:
                result = (endFloat - startFloat).ToSvgString();
                return true;
            case double endDouble when startObject is double startDouble:
                result = ((float)(endDouble - startDouble)).ToSvgString();
                return true;
            case int endInt when startObject is int startInt:
                result = ((float)(endInt - startInt)).ToSvgString();
                return true;
            case SvgUnit endUnit when startObject is SvgUnit startUnit && endUnit.Type == startUnit.Type:
                result = new SvgUnit(endUnit.Type, endUnit.Value - startUnit.Value).ToString();
                return true;
            default:
                return false;
        }
    }

    private static bool TryScaleTypedValue(object? valueObject, int factor, out string result)
    {
        result = string.Empty;

        switch (valueObject)
        {
            case float floatValue:
                result = (floatValue * factor).ToSvgString();
                return true;
            case double doubleValue:
                result = ((float)doubleValue * factor).ToSvgString();
                return true;
            case int intValue:
                result = ((float)intValue * factor).ToSvgString();
                return true;
            case SvgUnit unitValue:
                result = new SvgUnit(unitValue.Type, unitValue.Value * factor).ToString();
                return true;
            default:
                return false;
        }
    }

    private static bool TryConvertStringToType(
        string value,
        Type targetType,
        TypeConverter? converter,
        ITypeDescriptorContext? context,
        out object? result)
    {
        result = null;

        if (targetType == typeof(string))
        {
            result = value;
            return true;
        }

        try
        {
            if (targetType == typeof(SvgUnit))
            {
                if (SvgAnimationParser.TryParseSvgUnit(value, out var unit))
                {
                    result = unit;
                    return true;
                }

                return false;
            }

            if (targetType == typeof(float))
            {
                if (SvgAnimationParser.TryParseInvariantFloat(value, out var floatValue))
                {
                    result = floatValue;
                    return true;
                }

                return false;
            }

            if (targetType == typeof(double))
            {
                if (SvgAnimationParser.TryParseInvariantDouble(value.AsSpan(), out var doubleValue))
                {
                    result = doubleValue;
                    return true;
                }

                return false;
            }

            if (targetType == typeof(int))
            {
                if (int.TryParse(value, NumberStyles.Integer, CultureInfo.InvariantCulture, out var intValue))
                {
                    result = intValue;
                    return true;
                }

                return false;
            }

            if (converter is { } && converter.CanConvertFrom(typeof(string)))
            {
                result = converter.ConvertFrom(context, CultureInfo.InvariantCulture, value);
                return result is not null;
            }
        }
        catch
        {
            return false;
        }

        return false;
    }
}

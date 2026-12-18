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

    private static bool TryResolvePacedSegment(
        int valueCount,
        IReadOnlyList<float>? segmentLengths,
        float progress,
        out int startIndex,
        out int endIndex,
        out float localProgress)
    {
        startIndex = 0;
        endIndex = 0;
        localProgress = 1f;

        if (valueCount <= 1 || segmentLengths is null || segmentLengths.Count != valueCount - 1)
        {
            return false;
        }

        double totalLength = 0d;
        for (var index = 0; index < segmentLengths.Count; index++)
        {
            totalLength += Math.Max(0f, segmentLengths[index]);
        }

        if (totalLength <= 0d)
        {
            return false;
        }

        var targetLength = Clamp01(progress) * (float)totalLength;
        var accumulatedLength = 0f;

        for (var index = 0; index < segmentLengths.Count; index++)
        {
            var segmentLength = Math.Max(0f, segmentLengths[index]);
            var segmentEndLength = accumulatedLength + segmentLength;
            if (targetLength <= segmentEndLength || index == segmentLengths.Count - 1)
            {
                startIndex = index;
                endIndex = index + 1;
                localProgress = segmentLength > 0f
                    ? Clamp01((targetLength - accumulatedLength) / segmentLength)
                    : 0f;
                return true;
            }

            accumulatedLength = segmentEndLength;
        }

        return false;
    }

    private static bool TryResolvePacedDistance(AnimationBinding binding, string fromValue, string toValue, bool forceColorInterpolation, out float distance)
    {
        distance = 0f;

        if ((forceColorInterpolation || IsPaintServerType(binding.PropertyType)) &&
            TryGetColor(fromValue, out var fromPaintColor) &&
            TryGetColor(toValue, out var toPaintColor))
        {
            distance = ResolveColorDistance(fromPaintColor, toPaintColor);
            return true;
        }

        if (binding.PropertyType is { } propertyType &&
            TryConvertStringToType(fromValue, propertyType, binding.ValueConverter, binding.ValueContext, out var fromObject) &&
            TryConvertStringToType(toValue, propertyType, binding.ValueConverter, binding.ValueContext, out var toObject) &&
            TryResolveTypedPacedDistance(fromObject, toObject, out distance))
        {
            return true;
        }

        if (TryResolveNumberListDistance(fromValue, toValue, out distance))
        {
            return true;
        }

        if (TryGetColor(fromValue, out var fromColor) &&
            TryGetColor(toValue, out var toColor))
        {
            distance = ResolveColorDistance(fromColor, toColor);
            return true;
        }

        if (SvgAnimationParser.TryParseSvgUnit(fromValue, out var fromUnit) &&
            SvgAnimationParser.TryParseSvgUnit(toValue, out var toUnit) &&
            fromUnit.Type == toUnit.Type)
        {
            distance = Math.Abs(toUnit.Value - fromUnit.Value);
            return true;
        }

        return false;
    }

    private static bool TryResolveTypedPacedDistance(object? fromObject, object? toObject, out float distance)
    {
        distance = 0f;

        switch (fromObject)
        {
            case float fromFloat when toObject is float toFloat:
                distance = Math.Abs(toFloat - fromFloat);
                return true;
            case double fromDouble when toObject is double toDouble:
                distance = (float)Math.Abs(toDouble - fromDouble);
                return true;
            case int fromInt when toObject is int toInt:
                distance = Math.Abs(toInt - fromInt);
                return true;
            case SvgUnit fromUnit when toObject is SvgUnit toUnit && fromUnit.Type == toUnit.Type:
                distance = Math.Abs(toUnit.Value - fromUnit.Value);
                return true;
            case SvgPaintServer fromPaint when toObject is SvgPaintServer toPaint:
                if (TryGetColor(fromPaint, out var fromPaintColor) &&
                    TryGetColor(toPaint, out var toPaintColor))
                {
                    distance = ResolveColorDistance(fromPaintColor, toPaintColor);
                    return true;
                }

                return false;
            case SvgColourServer fromColour when toObject is SvgColourServer toColour:
                distance = ResolveColorDistance(fromColour.Colour, toColour.Colour);
                return true;
            default:
                return false;
        }
    }

    private static bool TryResolveNumberListDistance(string fromValue, string toValue, out float distance)
    {
        distance = 0f;

        var fromValues = SvgAnimationParser.ParseNumberList(fromValue);
        var toValues = SvgAnimationParser.ParseNumberList(toValue);
        if (fromValues.Length == 0 || fromValues.Length != toValues.Length)
        {
            return false;
        }

        distance = ResolveEuclideanDistance(fromValues, toValues);
        return true;
    }

    private static float ResolveTransformDistance(SvgAnimateTransformType transformType, float[] fromValues, float[] toValues)
    {
        var length = GetExpectedTransformValueCount(transformType, fromValues, toValues);
        var normalizedFromValues = new float[length];
        var normalizedToValues = new float[length];

        for (var index = 0; index < length; index++)
        {
            normalizedFromValues[index] = index < fromValues.Length
                ? fromValues[index]
                : GetDefaultTransformValue(transformType, index, fromValues);
            normalizedToValues[index] = index < toValues.Length
                ? toValues[index]
                : GetDefaultTransformValue(transformType, index, toValues);
        }

        return ResolveEuclideanDistance(normalizedFromValues, normalizedToValues);
    }

    private static float ResolveEuclideanDistance(float[] fromValues, float[] toValues)
    {
        double sum = 0d;

        for (var index = 0; index < fromValues.Length; index++)
        {
            var delta = toValues[index] - fromValues[index];
            sum += delta * delta;
        }

        return (float)Math.Sqrt(sum);
    }

    private static float ResolveColorDistance(Color fromColor, Color toColor)
    {
        var deltaA = toColor.A - fromColor.A;
        var deltaR = toColor.R - fromColor.R;
        var deltaG = toColor.G - fromColor.G;
        var deltaB = toColor.B - fromColor.B;
        return (float)Math.Sqrt(
            (deltaA * deltaA) +
            (deltaR * deltaR) +
            (deltaG * deltaG) +
            (deltaB * deltaB));
    }

    private static float ResolvePointDistance(SKPoint fromPoint, SKPoint toPoint)
    {
        var deltaX = toPoint.X - fromPoint.X;
        var deltaY = toPoint.Y - fromPoint.Y;
        return (float)Math.Sqrt((deltaX * deltaX) + (deltaY * deltaY));
    }

    private static float ResolveSplineProgress(string? keySplines, int segmentIndex, float progress)
    {
        if (progress <= 0f || progress >= 1f)
        {
            return Clamp01(progress);
        }

        return TryGetSplineSegment(keySplines, segmentIndex, out var spline)
            ? EvaluateSplineProgress(spline, progress)
            : Clamp01(progress);
    }

    private static bool TryGetSplineSegment(string? keySplines, int segmentIndex, out CubicBezierSpline spline)
    {
        return SvgAnimationParser.TryParseSplineSegment(keySplines, segmentIndex, out spline);
    }

    private static float EvaluateSplineProgress(CubicBezierSpline spline, float progress)
    {
        var targetX = Clamp01(progress);
        var t = targetX;

        for (var iteration = 0; iteration < 8; iteration++)
        {
            var currentX = EvaluateCubicBezierComponent(spline.X1, spline.X2, t) - targetX;
            if (Math.Abs(currentX) < 1e-5f)
            {
                return Clamp01(EvaluateCubicBezierComponent(spline.Y1, spline.Y2, t));
            }

            var derivative = EvaluateCubicBezierDerivative(spline.X1, spline.X2, t);
            if (Math.Abs(derivative) < 1e-6f)
            {
                break;
            }

            t -= currentX / derivative;
            if (t <= 0f || t >= 1f)
            {
                break;
            }
        }

        var low = 0f;
        var high = 1f;
        t = targetX;

        for (var iteration = 0; iteration < 12; iteration++)
        {
            var currentX = EvaluateCubicBezierComponent(spline.X1, spline.X2, t);
            if (Math.Abs(currentX - targetX) < 1e-5f)
            {
                break;
            }

            if (currentX < targetX)
            {
                low = t;
            }
            else
            {
                high = t;
            }

            t = (low + high) * 0.5f;
        }

        return Clamp01(EvaluateCubicBezierComponent(spline.Y1, spline.Y2, t));
    }

    private static float EvaluateCubicBezierComponent(float control1, float control2, float t)
    {
        var inverse = 1f - t;
        return (3f * inverse * inverse * t * control1) +
               (3f * inverse * t * t * control2) +
               (t * t * t);
    }

    private static float EvaluateCubicBezierDerivative(float control1, float control2, float t)
    {
        var inverse = 1f - t;
        return (3f * inverse * inverse * control1) +
               (6f * inverse * t * (control2 - control1)) +
               (3f * t * t * (1f - control2));
    }

    private static bool TryInterpolateValue(
        AnimationBinding binding,
        string fromValue,
        string toValue,
        float progress,
        bool forceColorInterpolation,
        IReadOnlyDictionary<string, SvgAnimationFrameAttributeState>? frameAttributes,
        out string result)
    {
        result = string.Empty;

        if (forceColorInterpolation || IsPaintServerType(binding.PropertyType) || IsColorKeyword(fromValue) || IsColorKeyword(toValue))
        {
            fromValue = ResolveColorKeywordValue(binding, fromValue, frameAttributes);
            toValue = ResolveColorKeywordValue(binding, toValue, frameAttributes);
        }

        if ((forceColorInterpolation || IsPaintServerType(binding.PropertyType)) &&
            TryInterpolateColor(fromValue, toValue, progress, out result))
        {
            return true;
        }

        if (binding.PropertyType is { } propertyType &&
            TryConvertStringToType(fromValue, propertyType, binding.ValueConverter, binding.ValueContext, out var fromObject) &&
            TryConvertStringToType(toValue, propertyType, binding.ValueConverter, binding.ValueContext, out var toObject) &&
            TryInterpolateTypedValue(fromObject, toObject, progress, out result))
        {
            return true;
        }

        if (TryInterpolateColor(fromValue, toValue, progress, out result))
        {
            return true;
        }

        if (binding.AttributeName == "d" &&
            TryInterpolatePathData(fromValue, toValue, progress, out result))
        {
            return true;
        }

        if (TryInterpolateNumberList(fromValue, toValue, progress, out result))
        {
            return true;
        }

        if (TryInterpolateSvgUnit(fromValue, toValue, progress, out result))
        {
            return true;
        }

        if (TryInterpolateNumeric(fromValue, toValue, progress, out result))
        {
            return true;
        }

        return false;
    }

    private static string ResolveColorKeywordValue(
        AnimationBinding binding,
        string value,
        IReadOnlyDictionary<string, SvgAnimationFrameAttributeState>? frameAttributes)
    {
        if (!SvgAnimationParser.TryGetTrimmedString(value, out var trimmed))
        {
            return value;
        }

        if (SvgAnimationParser.EqualsKeywordIgnoreCase(trimmed.AsSpan(), "currentColor") &&
            (TryGetAnimatedFrameColor(binding.SourceTarget, "color", frameAttributes, out var currentColor) ||
             TryGetColor(binding.SourceTarget.Color, binding.SourceTarget, out currentColor)))
        {
            return FormatColor(currentColor);
        }

        if (SvgAnimationParser.EqualsKeywordIgnoreCase(trimmed.AsSpan(), "inherit") &&
            TryGetInheritedColor(binding.SourceTarget, binding.AttributeName, frameAttributes, out var inheritedColor))
        {
            return FormatColor(inheritedColor);
        }

        return value;
    }

    private static bool IsColorKeyword(string value)
    {
        return SvgAnimationParser.TryGetTrimmedString(value, out var trimmed) &&
               (SvgAnimationParser.EqualsKeywordIgnoreCase(trimmed.AsSpan(), "currentColor") ||
                SvgAnimationParser.EqualsKeywordIgnoreCase(trimmed.AsSpan(), "inherit"));
    }

    private static bool TryGetInheritedColor(
        SvgElement element,
        string attributeName,
        IReadOnlyDictionary<string, SvgAnimationFrameAttributeState>? frameAttributes,
        out Color color)
    {
        color = default;
        for (var parent = element.Parent as SvgElement; parent is not null; parent = parent.Parent as SvgElement)
        {
            if (TryGetAnimatedFrameColor(parent, attributeName, frameAttributes, out color))
            {
                return true;
            }

            if (TryGetPaintAttribute(parent, attributeName, out var paintServer) &&
                TryGetColor(paintServer, parent, out color))
            {
                return true;
            }

            if (parent.TryGetAttribute(attributeName, out var rawValue) &&
                TryGetColor(rawValue, out color))
            {
                return true;
            }

            var value = GetAttributeValue(parent, attributeName);
            if (TryGetColor(value, parent, out color))
            {
                return true;
            }
        }

        return false;
    }

    private static bool TryGetAnimatedFrameColor(
        SvgElement element,
        string attributeName,
        IReadOnlyDictionary<string, SvgAnimationFrameAttributeState>? frameAttributes,
        out Color color)
    {
        color = default;
        if (frameAttributes is null)
        {
            return false;
        }

        var key = string.Concat(SvgElementAddress.Create(element).Key, "|", attributeName);
        return frameAttributes.TryGetValue(key, out var attribute) &&
               TryGetColor(attribute.Value, out color);
    }

    private static bool TryGetPaintAttribute(SvgElement element, string attributeName, out SvgPaintServer? paintServer)
    {
        switch (attributeName)
        {
            case "color":
                paintServer = element.Color;
                return true;
            case "fill" when element is SvgVisualElement visualElement:
                paintServer = visualElement.Fill;
                return true;
            case "stroke" when element is SvgVisualElement visualElement:
                paintServer = visualElement.Stroke;
                return true;
            case "stop-color" when element is SvgGradientStop gradientStop:
                paintServer = gradientStop.StopColor;
                return true;
            case "stop-color" when element is SvgGradientServer gradientServer:
                paintServer = gradientServer.StopColor;
                return true;
            case "flood-color" when element is Svg.FilterEffects.SvgDropShadow dropShadow:
                paintServer = dropShadow.FloodColor;
                return true;
            default:
                paintServer = null;
                return false;
        }
    }

    private static bool TryInterpolateNumberList(string fromValue, string toValue, float progress, out string result)
    {
        result = string.Empty;

        var fromNumbers = SvgAnimationParser.ParseNumberList(fromValue);
        var toNumbers = SvgAnimationParser.ParseNumberList(toValue);
        if (fromNumbers.Length == 0 || fromNumbers.Length != toNumbers.Length)
        {
            return false;
        }

        var values = new string[fromNumbers.Length];
        for (var index = 0; index < values.Length; index++)
        {
            values[index] = Lerp(fromNumbers[index], toNumbers[index], progress).ToSvgString();
        }

        result = string.Join(" ", values);
        return true;
    }

    private static bool TryInterpolatePathData(string fromValue, string toValue, float progress, out string result)
    {
        result = string.Empty;

        if (!TryTokenizePathData(fromValue, out var fromTokens) ||
            !TryTokenizePathData(toValue, out var toTokens) ||
            fromTokens.Count == 0 ||
            fromTokens.Count != toTokens.Count)
        {
            return false;
        }

        var builder = new StringBuilder();
        for (var index = 0; index < fromTokens.Count; index++)
        {
            var fromToken = fromTokens[index];
            var toToken = toTokens[index];
            if (fromToken.IsCommand != toToken.IsCommand)
            {
                return false;
            }

            if (fromToken.IsCommand)
            {
                if (fromToken.Command != toToken.Command)
                {
                    return false;
                }

                AppendPathToken(builder, fromToken.Command.ToString());
                continue;
            }

            AppendPathToken(builder, Lerp(fromToken.Number, toToken.Number, progress).ToSvgString());
        }

        result = builder.ToString();
        return result.Length > 0;
    }

    private static bool TryTokenizePathData(string value, out List<PathDataToken> tokens)
    {
        tokens = new List<PathDataToken>();
        if (!SvgAnimationParser.TryGetTrimmedString(value, out var trimmed))
        {
            return false;
        }

        var span = trimmed.AsSpan();
        var index = 0;
        while (index < span.Length)
        {
            var ch = span[index];
            if (char.IsWhiteSpace(ch) || ch == ',')
            {
                index++;
                continue;
            }

            if (IsSvgPathCommand(ch))
            {
                tokens.Add(new PathDataToken(ch));
                index++;
                continue;
            }

            var start = index;
            index++;
            while (index < span.Length && IsPathNumberContinuation(span, index))
            {
                index++;
            }

            var token = span.Slice(start, index - start);
            if (!SvgAnimationParser.TryParseInvariantFloat(token, out var number))
            {
                return false;
            }

            tokens.Add(new PathDataToken(number));
        }

        return true;
    }
}

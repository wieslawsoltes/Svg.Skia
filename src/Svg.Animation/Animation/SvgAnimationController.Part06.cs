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

    private static int GetExpectedTransformValueCount(SvgAnimateTransformType transformType, float[] fromValues, float[] toValues)
    {
        return transformType switch
        {
            SvgAnimateTransformType.Rotate => Math.Max(1, Math.Max(fromValues.Length, toValues.Length)),
            SvgAnimateTransformType.Translate => Math.Max(1, Math.Max(fromValues.Length, toValues.Length)),
            SvgAnimateTransformType.Scale => Math.Max(1, Math.Max(fromValues.Length, toValues.Length)),
            _ => 1
        };
    }

    private static float GetDefaultTransformValue(SvgAnimateTransformType transformType, int index, float[] source)
    {
        if (transformType == SvgAnimateTransformType.Scale)
        {
            if (source.Length == 1 && index == 1)
            {
                return source[0];
            }

            return 1f;
        }

        if (transformType == SvgAnimateTransformType.Rotate)
        {
            return 0f;
        }

        if (transformType == SvgAnimateTransformType.Translate)
        {
            return 0f;
        }

        return 0f;
    }

    private static float[] ParseTransformNumbers(string value)
    {
        return ParseTransformNumbers(transformType: null, value);
    }

    private static float[] ParseTransformNumbers(SvgAnimateTransformType transformType, string value)
    {
        return ParseTransformNumbers((SvgAnimateTransformType?)transformType, value);
    }

    private static float[] ParseTransformNumbers(SvgAnimateTransformType? transformType, string value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return Array.Empty<float>();
        }

        if (value.IndexOf('(') >= 0)
        {
            if (transformType is { } concreteTransformType &&
                TryParseTransformFunctionNumbers(value, GetTransformFunctionName(concreteTransformType), out var matchingValues))
            {
                return matchingValues;
            }

            if (TryParseFirstTransformFunctionNumbers(value, out var functionValues))
            {
                return functionValues;
            }
        }

        return SvgAnimationParser.ParseNumberList(value);
    }

    private static string GetTransformFunctionName(SvgAnimateTransformType transformType)
    {
        return transformType switch
        {
            SvgAnimateTransformType.Translate => "translate",
            SvgAnimateTransformType.Scale => "scale",
            SvgAnimateTransformType.Rotate => "rotate",
            SvgAnimateTransformType.SkewX => "skewX",
            SvgAnimateTransformType.SkewY => "skewY",
            _ => string.Empty
        };
    }

    private static bool TryParseTransformFunctionNumbers(string value, string functionName, out float[] values)
    {
        values = Array.Empty<float>();
        if (string.IsNullOrWhiteSpace(functionName))
        {
            return false;
        }

        var searchIndex = 0;
        while (searchIndex < value.Length)
        {
            var functionIndex = value.IndexOf(functionName, searchIndex, StringComparison.Ordinal);
            if (functionIndex < 0)
            {
                return false;
            }

            searchIndex = functionIndex + functionName.Length;
            if (functionIndex > 0 && char.IsLetterOrDigit(value[functionIndex - 1]))
            {
                continue;
            }

            var openIndex = value.IndexOf('(', searchIndex);
            if (openIndex < 0 || !ContainsOnlyWhitespace(value, searchIndex, openIndex))
            {
                continue;
            }

            var closeIndex = value.IndexOf(')', openIndex + 1);
            if (closeIndex < 0)
            {
                return false;
            }

            var numberText = value.Substring(openIndex + 1, closeIndex - openIndex - 1);
            values = SvgAnimationParser.ParseNumberList(numberText);
            return values.Length > 0;
        }

        return false;
    }

    private static bool TryParseFirstTransformFunctionNumbers(string value, out float[] values)
    {
        values = Array.Empty<float>();

        var openIndex = value.IndexOf('(');
        if (openIndex < 0)
        {
            return false;
        }

        var closeIndex = value.IndexOf(')', openIndex + 1);
        if (closeIndex < 0)
        {
            return false;
        }

        var numberText = value.Substring(openIndex + 1, closeIndex - openIndex - 1);
        values = SvgAnimationParser.ParseNumberList(numberText);
        return values.Length > 0;
    }

    private static bool ContainsOnlyWhitespace(string value, int startIndex, int endIndex)
    {
        for (var index = startIndex; index < endIndex; index++)
        {
            if (!char.IsWhiteSpace(value[index]))
            {
                return false;
            }
        }

        return true;
    }

    private static List<string> ResolveAnimationValues(AnimationBinding binding, SvgAnimationValueElement animation)
    {
        return binding.GetResolvedAnimationValues(() =>
        {
            var values = SvgAnimationParser.SplitSemicolonList(animation.Values);
            if (values.Count > 0)
            {
                return values;
            }

            var resolved = new List<string>();

            if (SvgAnimationParser.TryGetTrimmedString(animation.From, out var fromValue))
            {
                resolved.Add(fromValue);
            }
            else if (!string.IsNullOrWhiteSpace(binding.BaseValueString))
            {
                resolved.Add(binding.BaseValueString!);
            }
            else if (animation is SvgAnimateTransform animateTransform &&
                     string.IsNullOrWhiteSpace(animation.To) &&
                     SvgAnimationParser.TryGetTrimmedString(animation.By, out var transformByValue))
            {
                resolved.Add(CreateZeroTransformValue(animateTransform.TransformType, transformByValue));
            }

            if (SvgAnimationParser.TryGetTrimmedString(animation.To, out var toValue))
            {
                resolved.Add(toValue);
                return resolved;
            }

            if (SvgAnimationParser.TryGetTrimmedString(animation.By, out var byValue))
            {
                var additiveBaseValue = resolved.Count > 0 ? resolved[resolved.Count - 1] : binding.BaseValueString;
                if (animation is SvgAnimateTransform byTransform &&
                    additiveBaseValue is { } &&
                    TryAddTransformValue(byTransform.TransformType, additiveBaseValue, byValue, out var transformSumValue))
                {
                    resolved.Add(transformSumValue);
                }
                else if (additiveBaseValue is { } && TryAddValue(binding, additiveBaseValue, byValue, out var sumValue))
                {
                    resolved.Add(sumValue);
                }
            }

            return resolved;
        });
    }

    private static bool TryAddTransformValue(SvgAnimateTransformType transformType, string baseValue, string byValue, out string result)
    {
        result = string.Empty;

        var baseValues = ParseTransformNumbers(transformType, baseValue);
        var byValues = ParseTransformNumbers(transformType, byValue);
        if (baseValues.Length == 0 || byValues.Length == 0)
        {
            return false;
        }

        var length = GetExpectedTransformValueCount(transformType, baseValues, byValues);
        var values = new float[length];
        for (var index = 0; index < values.Length; index++)
        {
            var currentBaseValue = index < baseValues.Length
                ? baseValues[index]
                : GetDefaultTransformValue(transformType, index, baseValues);
            var currentByValue = index < byValues.Length
                ? byValues[index]
                : GetImplicitTransformByValue(transformType, index, byValues);
            values[index] = currentBaseValue + currentByValue;
        }

        return TryCreateTransformString(transformType, values, out result);
    }

    private static float GetImplicitTransformByValue(SvgAnimateTransformType transformType, int index, float[] byValues)
    {
        if (transformType == SvgAnimateTransformType.Scale && byValues.Length == 1 && index == 1)
        {
            return byValues[0];
        }

        return 0f;
    }

    private static string CreateZeroTransformValue(SvgAnimateTransformType transformType, string byValue)
    {
        var byValues = ParseTransformNumbers(byValue);
        var length = Math.Max(1, byValues.Length);
        var values = new string[length];
        for (var index = 0; index < values.Length; index++)
        {
            values[index] = GetZeroTransformValue(transformType, index).ToSvgString();
        }

        return string.Join(" ", values);
    }

    private static float GetZeroTransformValue(SvgAnimateTransformType transformType, int index)
    {
        return transformType switch
        {
            SvgAnimateTransformType.Scale => 0f,
            _ => 0f
        };
    }

    private static bool UsesImplicitBaseValue(AnimationBinding binding, SvgAnimationValueElement animation)
    {
        return string.IsNullOrWhiteSpace(animation.Values) &&
               string.IsNullOrWhiteSpace(animation.From) &&
               !string.IsNullOrWhiteSpace(binding.BaseValueString);
    }

    private static bool TryApplyAccumulation(AnimationBinding binding, SvgAnimationValueElement animation, IReadOnlyList<string> values, AnimationSample sample, bool forceColorInterpolation, ref string value)
    {
        if (animation.Accumulate != SvgAnimationAccumulate.Sum || sample.IterationIndex <= 0 || values.Count == 0)
        {
            return true;
        }

        var startValue = values[0];
        var endValue = values[values.Count - 1];

        if (animation.CalcMode == SvgAnimationCalcMode.Discrete)
        {
            if (!TryScaleValue(binding, endValue, sample.IterationIndex, forceColorInterpolation, out var discreteAccumulationValue) ||
                !TryAddValue(binding, value, discreteAccumulationValue, out var discreteAccumulatedValue))
            {
                return false;
            }

            value = discreteAccumulatedValue;
            return true;
        }

        // SMIL accumulate="sum": each iteration builds on the value at the end of the previous one,
        // f(t) + i * f(end). For by-only animations f is the offset from the base value, so the
        // per-iteration increment is end - start; otherwise it is the end value (Chrome-verified).
        var buildsOnBaseValue = UsesImplicitBaseValue(binding, animation);

        if ((forceColorInterpolation || IsPaintServerType(binding.PropertyType) || TryGetColor(value, out _)) &&
            TryGetColor(startValue, out var startColor) &&
            TryGetColor(endValue, out var endColor) &&
            TryGetColor(value, out var currentColor))
        {
            var incrementA = buildsOnBaseValue ? endColor.A - startColor.A : endColor.A;
            var incrementR = buildsOnBaseValue ? endColor.R - startColor.R : endColor.R;
            var incrementG = buildsOnBaseValue ? endColor.G - startColor.G : endColor.G;
            var incrementB = buildsOnBaseValue ? endColor.B - startColor.B : endColor.B;
            value = FormatColor(Color.FromArgb(
                ClampToByte(currentColor.A + (incrementA * sample.IterationIndex)),
                ClampToByte(currentColor.R + (incrementR * sample.IterationIndex)),
                ClampToByte(currentColor.G + (incrementG * sample.IterationIndex)),
                ClampToByte(currentColor.B + (incrementB * sample.IterationIndex))));
            return true;
        }

        if (!buildsOnBaseValue)
        {
            if (!TryScaleValue(binding, endValue, sample.IterationIndex, forceColorInterpolation, out var endAccumulation) ||
                !TryAddValue(binding, value, endAccumulation, out var endSummedValue))
            {
                return false;
            }

            value = endSummedValue;
            return true;
        }

        if (!TrySubtractValue(binding, endValue, startValue, forceColorInterpolation, out var deltaValue) ||
            !TryScaleValue(binding, deltaValue, sample.IterationIndex, forceColorInterpolation, out var accumulatedDelta) ||
            !TryAddValue(binding, value, accumulatedDelta, out var summedValue))
        {
            return false;
        }

        value = summedValue;
        return true;
    }

    private static bool TryApplyTransformAccumulation(AnimationBinding binding, SvgAnimateTransform animation, IReadOnlyList<string> values, AnimationSample sample, ref float[] currentValues)
    {
        if (animation.Accumulate != SvgAnimationAccumulate.Sum || sample.IterationIndex <= 0 || values.Count == 0)
        {
            return true;
        }

        var startValues = ParseTransformNumbers(animation.TransformType, values[0]);
        var endValues = ParseTransformNumbers(animation.TransformType, values[values.Count - 1]);
        var deltaValues = InterpolateTransformNumbers(animation.TransformType, startValues, endValues, 1f);
        // As for scalar values: build on the end value, or on the by offset for by-only animations.
        if (UsesImplicitBaseValue(binding, animation) ||
            (string.IsNullOrWhiteSpace(animation.Values) && string.IsNullOrWhiteSpace(animation.From)))
        {
            for (var index = 0; index < deltaValues.Length; index++)
            {
                deltaValues[index] -= index < startValues.Length
                    ? startValues[index]
                    : GetDefaultTransformValue(animation.TransformType, index, startValues);
            }
        }

        var originalLength = currentValues.Length;
        var length = Math.Max(currentValues.Length, deltaValues.Length);
        if (currentValues.Length != length)
        {
            Array.Resize(ref currentValues, length);
        }

        for (var index = 0; index < length; index++)
        {
            var currentValue = index < originalLength
                ? currentValues[index]
                : GetDefaultTransformValue(animation.TransformType, index, currentValues);
            var deltaValue = index < deltaValues.Length ? deltaValues[index] : 0f;
            currentValues[index] = currentValue + (deltaValue * sample.IterationIndex);
        }

        return true;
    }

    private static string ResolveDiscreteValue(IReadOnlyList<string> values, SvgNumberCollection? keyTimes, float progress)
    {
        if (values.Count == 1)
        {
            return values[0];
        }

        if (keyTimes is { Count: > 1 } && keyTimes.Count == values.Count)
        {
            for (var index = keyTimes.Count - 1; index >= 0; index--)
            {
                if (progress >= keyTimes[index])
                {
                    return values[index];
                }
            }

            return values[0];
        }

        var scaled = progress * values.Count;
        var discreteIndex = (int)Math.Floor(scaled);
        if (discreteIndex >= values.Count)
        {
            discreteIndex = values.Count - 1;
        }

        return values[Math.Max(0, discreteIndex)];
    }

    private static void ResolveInterpolatedSegment(
        int valueCount,
        SvgNumberCollection? keyTimes,
        string? keySplines,
        SvgAnimationCalcMode calcMode,
        float progress,
        IReadOnlyList<float>? pacedSegmentLengths,
        out int startIndex,
        out int endIndex,
        out float localProgress)
    {
        if (valueCount <= 1)
        {
            startIndex = 0;
            endIndex = 0;
            localProgress = 1f;
            return;
        }

        if (calcMode == SvgAnimationCalcMode.Paced &&
            TryResolvePacedSegment(valueCount, pacedSegmentLengths, progress, out startIndex, out endIndex, out localProgress))
        {
            return;
        }

        if (keyTimes is { Count: > 1 } && keyTimes.Count == valueCount)
        {
            for (var index = 0; index < keyTimes.Count - 1; index++)
            {
                var rangeStart = keyTimes[index];
                var rangeEnd = keyTimes[index + 1];

                if (progress <= rangeEnd || index == keyTimes.Count - 2)
                {
                    startIndex = index;
                    endIndex = index + 1;
                    localProgress = rangeEnd > rangeStart
                        ? Clamp01((progress - rangeStart) / (rangeEnd - rangeStart))
                        : 0f;

                    if (calcMode == SvgAnimationCalcMode.Spline)
                    {
                        localProgress = ResolveSplineProgress(keySplines, startIndex, localProgress);
                    }

                    return;
                }
            }
        }

        var scaled = Clamp01(progress) * (valueCount - 1);
        startIndex = (int)Math.Floor(scaled);
        if (startIndex >= valueCount - 1)
        {
            startIndex = valueCount - 2;
            endIndex = valueCount - 1;
            localProgress = 1f;
            return;
        }

        endIndex = startIndex + 1;
        localProgress = Clamp01(scaled - startIndex);

        if (calcMode == SvgAnimationCalcMode.Spline)
        {
            localProgress = ResolveSplineProgress(keySplines, startIndex, localProgress);
        }
    }

    private static IReadOnlyList<float>? ResolvePacedSegmentLengths(AnimationBinding binding, IReadOnlyList<string> values, bool forceColorInterpolation)
    {
        if (values.Count <= 1)
        {
            return null;
        }

        var segmentLengths = new float[values.Count - 1];
        for (var index = 0; index < segmentLengths.Length; index++)
        {
            if (!TryResolvePacedDistance(binding, values[index], values[index + 1], forceColorInterpolation, out var distance))
            {
                return null;
            }

            segmentLengths[index] = distance;
        }

        return segmentLengths;
    }

    private static IReadOnlyList<float>? ResolveTransformPacedSegmentLengths(SvgAnimateTransformType transformType, IReadOnlyList<string> values)
    {
        if (values.Count <= 1)
        {
            return null;
        }

        var segmentLengths = new float[values.Count - 1];
        for (var index = 0; index < segmentLengths.Length; index++)
        {
            segmentLengths[index] = ResolveTransformDistance(
                transformType,
                ParseTransformNumbers(transformType, values[index]),
                ParseTransformNumbers(transformType, values[index + 1]));
        }

        return segmentLengths;
    }

    private static IReadOnlyList<float>? ResolvePointPacedSegmentLengths(IReadOnlyList<SKPoint> points)
    {
        if (points.Count <= 1)
        {
            return null;
        }

        var segmentLengths = new float[points.Count - 1];
        for (var index = 0; index < segmentLengths.Length; index++)
        {
            segmentLengths[index] = ResolvePointDistance(points[index], points[index + 1]);
        }

        return segmentLengths;
    }

    private static IReadOnlyList<float>? ResolveScalarPacedSegmentLengths(SvgNumberCollection values)
    {
        if (values.Count <= 1)
        {
            return null;
        }

        var segmentLengths = new float[values.Count - 1];
        for (var index = 0; index < segmentLengths.Length; index++)
        {
            segmentLengths[index] = Math.Abs(values[index + 1] - values[index]);
        }

        return segmentLengths;
    }
}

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

    private static TimeSpan? ComputeConstrainedTotalDuration(
        SvgAnimationElement animation,
        TimeSpan? totalDuration,
        TimeSpan? explicitEnd,
        TimeSpan begin)
    {
        if (explicitEnd.HasValue && explicitEnd.Value > begin)
        {
            totalDuration = MinDuration(totalDuration, explicitEnd.Value - begin);
        }

        var minimumMode = ParseRepeatDuration(animation.Minimum, out var minimumDuration);
        var maximumMode = ParseRepeatDuration(animation.Maximum, out var maximumDuration);
        if (minimumMode == RepeatDurationMode.Finite &&
            maximumMode == RepeatDurationMode.Finite &&
            minimumDuration > maximumDuration)
        {
            return totalDuration;
        }

        switch (minimumMode)
        {
            case RepeatDurationMode.Finite:
                totalDuration = MaxDuration(totalDuration, minimumDuration);
                break;
        }

        switch (maximumMode)
        {
            case RepeatDurationMode.Finite:
                totalDuration = MinDuration(totalDuration, maximumDuration);
                break;
        }

        return totalDuration;
    }

    private static bool TryParseClockValue(string? value, out TimeSpan result)
    {
        return SvgAnimationParser.TryParseClockValue(value, out result);
    }

    private static RepeatDurationMode ParseRepeatDuration(string? value, out TimeSpan repeatDuration)
    {
        repeatDuration = default;

        if (!SvgAnimationParser.TryGetTrimmedString(value, out var trimmed))
        {
            return RepeatDurationMode.None;
        }

        if (SvgAnimationParser.EqualsKeywordIgnoreCase(trimmed.AsSpan(), "indefinite"))
        {
            return RepeatDurationMode.Indefinite;
        }

        return TryParseClockValue(trimmed, out repeatDuration) && repeatDuration >= TimeSpan.Zero
            ? RepeatDurationMode.Finite
            : RepeatDurationMode.None;
    }

    private static bool TryResolveAnimatedValue(
        AnimationBinding binding,
        SvgAnimationValueElement animation,
        AnimationSample sample,
        bool forceColorInterpolation,
        IReadOnlyDictionary<string, SvgAnimationFrameAttributeState>? frameAttributes,
        out string value)
    {
        value = string.Empty;

        var values = ResolveAnimationValues(binding, animation);
        if (values.Count == 0)
        {
            return false;
        }

        if (!SvgAnimationValueValidation.AreKeyTimesAndSplinesValid(animation.CalcMode, values.Count, animation.KeyTimes, animation.KeySplines) ||
            !AreAuthoredValuesLegal(binding, animation))
        {
            return false;
        }

        if (values.Count == 1)
        {
            value = values[0];
            return TryApplyAccumulation(binding, animation, values, sample, forceColorInterpolation, ref value);
        }

        if (animation.CalcMode == SvgAnimationCalcMode.Discrete)
        {
            value = ResolveDiscreteValue(values, animation.KeyTimes, sample.Progress);
            return TryApplyAccumulation(binding, animation, values, sample, forceColorInterpolation, ref value);
        }

        ResolveInterpolatedSegment(
            values.Count,
            animation.KeyTimes,
            animation.KeySplines,
            animation.CalcMode,
            sample.Progress,
            animation.CalcMode == SvgAnimationCalcMode.Paced
                ? ResolvePacedSegmentLengths(binding, values, forceColorInterpolation)
                : null,
            out var startIndex,
            out var endIndex,
            out var localProgress);
        var fromValue = values[startIndex];
        var toValue = values[endIndex];

        if (TryInterpolateValue(binding, fromValue, toValue, localProgress, forceColorInterpolation, frameAttributes, out value))
        {
            return TryApplyAccumulation(binding, animation, values, sample, forceColorInterpolation, ref value);
        }

        value = IsToOnlyAnimation(animation)
            ? toValue
            : ResolveNonInterpolableFallbackValue(fromValue, toValue, localProgress);
        return TryApplyAccumulation(binding, animation, values, sample, forceColorInterpolation, ref value);
    }

    private static bool IsToOnlyAnimation(SvgAnimationValueElement animation)
    {
        return string.IsNullOrWhiteSpace(animation.Values) &&
               string.IsNullOrWhiteSpace(animation.From) &&
               string.IsNullOrWhiteSpace(animation.By) &&
               !string.IsNullOrWhiteSpace(animation.To);
    }

    private static string ResolveNonInterpolableFallbackValue(string fromValue, string toValue, float localProgress)
    {
        return localProgress >= 0.5f ? toValue : fromValue;
    }

    private static bool TryResolveTransformValue(AnimationBinding binding, SvgAnimateTransform animation, AnimationSample sample, out string transformValue)
    {
        transformValue = string.Empty;

        var values = ResolveAnimationValues(binding, animation);
        if (values.Count == 0)
        {
            return false;
        }

        if (!SvgAnimationValueValidation.AreKeyTimesAndSplinesValid(animation.CalcMode, values.Count, animation.KeyTimes, animation.KeySplines))
        {
            return false;
        }

        if (values.Count == 1 || animation.CalcMode == SvgAnimationCalcMode.Discrete)
        {
            var discrete = values.Count == 1
                ? values[0]
                : ResolveDiscreteValue(values, animation.KeyTimes, sample.Progress);

            var discreteValues = ParseTransformNumbers(animation.TransformType, discrete);
            if (!TryApplyTransformAccumulation(binding, animation, values, sample, ref discreteValues))
            {
                return false;
            }

            return TryCreateTransformString(animation.TransformType, discreteValues, out transformValue);
        }

        ResolveInterpolatedSegment(
            values.Count,
            animation.KeyTimes,
            animation.KeySplines,
            animation.CalcMode,
            sample.Progress,
            animation.CalcMode == SvgAnimationCalcMode.Paced
                ? ResolveTransformPacedSegmentLengths(animation.TransformType, values)
                : null,
            out var startIndex,
            out var endIndex,
            out var localProgress);
        var fromValues = ParseTransformNumbers(animation.TransformType, values[startIndex]);
        var toValues = ParseTransformNumbers(animation.TransformType, values[endIndex]);
        var interpolated = InterpolateTransformNumbers(animation.TransformType, fromValues, toValues, localProgress);
        if (!TryApplyTransformAccumulation(binding, animation, values, sample, ref interpolated))
        {
            return false;
        }

        return TryCreateTransformString(animation.TransformType, interpolated, out transformValue);
    }

    private static bool TryResolveMotionValue(AnimationBinding binding, SvgAnimateMotion animation, AnimationSample sample, out string transformValue)
    {
        transformValue = string.Empty;

        var motionSource = ResolveMotionSource(binding, animation);
        if (string.IsNullOrWhiteSpace(motionSource.PathData) &&
            motionSource.Points is not { Count: > 0 })
        {
            return false;
        }

        if (!SvgAnimationValueValidation.AreKeyPointsValid(animation.KeyPoints, animation.KeyTimes))
        {
            return false;
        }

        var motionPosition = TryResolveMotionPoint(animation, sample, motionSource, out var position, out var tangent);
        if (!motionPosition)
        {
            return false;
        }

        if (animation.Accumulate == SvgAnimationAccumulate.Sum &&
            sample.IterationIndex > 0 &&
            TryResolveMotionAccumulationOffset(animation, motionSource, out var accumulatedOffset))
        {
            position = new SKPoint(
                position.X + (accumulatedOffset.X * sample.IterationIndex),
                position.Y + (accumulatedOffset.Y * sample.IterationIndex));
        }

        var transforms = new List<SvgTransform>
        {
            new SvgTranslate(position.X, position.Y)
        };

        if (TryResolveMotionRotation(animation.Rotate, tangent, out var angle))
        {
            transforms.Add(new SvgRotate(angle));
        }

        transformValue = string.Join(" ", transforms.Select(static transform => transform.ToString()));
        return true;
    }

    private static MotionSource ResolveMotionSource(AnimationBinding binding, SvgAnimateMotion animation)
    {
        return binding.GetResolvedMotionSource(() =>
        {
            if (animation.Children.OfType<SvgMPath>().FirstOrDefault()?.TargetPath?.PathData is { Count: > 0 } mpathData)
            {
                return new MotionSource(mpathData.ToString(), points: null);
            }

            if (animation.PathData is { Count: > 0 })
            {
                return new MotionSource(animation.PathData.ToString(), points: null);
            }

            var points = ResolveMotionCoordinatePoints(binding, animation);
            if (points.Count == 0)
            {
                return default;
            }

            return new MotionSource(CreateMotionPathData(points), points);
        });
    }

    private static float ResolveMotionProgress(SvgAnimateMotion animation, float progress)
    {
        if (animation.KeyPoints is not { Count: > 0 })
        {
            return progress;
        }

        if (animation.KeyPoints.Count == 1)
        {
            return animation.KeyPoints[0];
        }

        if (animation.CalcMode == SvgAnimationCalcMode.Discrete)
        {
            return ParseMotionDiscreteProgress(animation.KeyPoints, animation.KeyTimes, progress);
        }

        ResolveInterpolatedSegment(
            animation.KeyPoints.Count,
            animation.KeyTimes,
            animation.KeySplines,
            animation.CalcMode,
            progress,
            animation.CalcMode == SvgAnimationCalcMode.Paced
                ? ResolveScalarPacedSegmentLengths(animation.KeyPoints)
                : null,
            out var startIndex,
            out var endIndex,
            out var localProgress);
        return Lerp(animation.KeyPoints[startIndex], animation.KeyPoints[endIndex], localProgress);
    }

    private static bool TryResolveMotionPoint(SvgAnimateMotion animation, AnimationSample sample, MotionSource motionSource, out SKPoint position, out SKPoint tangent)
    {
        position = default;
        tangent = new SKPoint(1f, 0f);

        if (animation.KeyPoints is { Count: > 0 } || animation.CalcMode == SvgAnimationCalcMode.Paced || motionSource.Points is not { Count: > 1 })
        {
            return TryResolveMotionPointOnPath(animation, sample.Progress, motionSource.PathData, out position, out tangent);
        }

        return TryResolveMotionPointFromValues(animation, sample.Progress, motionSource.Points, out position, out tangent);
    }

    private static bool TryResolveMotionPointOnPath(SvgAnimateMotion animation, float progress, string? pathData, out SKPoint position, out SKPoint tangent)
    {
        position = default;
        tangent = new SKPoint(1f, 0f);

        if (string.IsNullOrWhiteSpace(pathData))
        {
            return false;
        }

        using var path = SKPath.ParseSvgPathData(pathData);
        if (path is null)
        {
            return false;
        }

        using var measure = new SKPathMeasure(path, false);
        if (measure.Length <= 0f)
        {
            return false;
        }

        var distanceProgress = ResolveMotionProgress(animation, progress);
        var distance = measure.Length * Clamp01(distanceProgress);
        return measure.GetPositionAndTangent(distance, out position, out tangent);
    }

    private static bool TryResolveMotionPointFromValues(SvgAnimateMotion animation, float progress, IReadOnlyList<SKPoint> points, out SKPoint position, out SKPoint tangent)
    {
        position = default;
        tangent = new SKPoint(1f, 0f);

        if (points.Count == 0)
        {
            return false;
        }

        if (points.Count == 1)
        {
            position = points[0];
            return true;
        }

        if (animation.CalcMode == SvgAnimationCalcMode.Discrete)
        {
            var discretePoint = ResolveDiscreteMotionPoint(points, animation.KeyTimes, progress);
            position = discretePoint;
            tangent = ResolveMotionTangent(points, Math.Min(points.Count - 2, ResolveDiscreteMotionIndex(points.Count, animation.KeyTimes, progress)));
            return true;
        }

        ResolveInterpolatedSegment(
            points.Count,
            animation.KeyTimes,
            animation.KeySplines,
            animation.CalcMode,
            progress,
            animation.CalcMode == SvgAnimationCalcMode.Paced
                ? ResolvePointPacedSegmentLengths(points)
                : null,
            out var startIndex,
            out var endIndex,
            out var localProgress);
        var fromPoint = points[startIndex];
        var toPoint = points[endIndex];
        position = new SKPoint(
            Lerp(fromPoint.X, toPoint.X, localProgress),
            Lerp(fromPoint.Y, toPoint.Y, localProgress));
        tangent = ResolveMotionTangent(points, startIndex);
        return true;
    }

    private static bool TryResolveMotionAccumulationOffset(SvgAnimateMotion animation, MotionSource motionSource, out SKPoint offset)
    {
        offset = default;

        if (!TryResolveMotionPoint(animation, new AnimationSample(0f, 0), motionSource, out var startPoint, out _) ||
            !TryResolveMotionPoint(animation, new AnimationSample(1f, 0), motionSource, out var endPoint, out _))
        {
            return false;
        }

        offset = new SKPoint(endPoint.X - startPoint.X, endPoint.Y - startPoint.Y);
        return true;
    }

    private static SKPoint ResolveDiscreteMotionPoint(IReadOnlyList<SKPoint> points, SvgNumberCollection? keyTimes, float progress)
    {
        var index = ResolveDiscreteMotionIndex(points.Count, keyTimes, progress);
        return points[Math.Max(0, Math.Min(points.Count - 1, index))];
    }

    private static int ResolveDiscreteMotionIndex(int count, SvgNumberCollection? keyTimes, float progress)
    {
        if (count <= 1)
        {
            return 0;
        }

        if (keyTimes is { Count: > 1 } && keyTimes.Count == count)
        {
            for (var index = keyTimes.Count - 1; index >= 0; index--)
            {
                if (progress >= keyTimes[index])
                {
                    return index;
                }
            }

            return 0;
        }

        var scaled = progress * count;
        var discreteIndex = (int)Math.Floor(scaled);
        if (discreteIndex >= count)
        {
            discreteIndex = count - 1;
        }

        return Math.Max(0, discreteIndex);
    }

    private static SKPoint ResolveMotionTangent(IReadOnlyList<SKPoint> points, int startIndex)
    {
        if (points.Count <= 1)
        {
            return new SKPoint(1f, 0f);
        }

        var clampedStart = Math.Max(0, Math.Min(points.Count - 2, startIndex));
        var fromPoint = points[clampedStart];
        var toPoint = points[clampedStart + 1];
        var tangent = new SKPoint(toPoint.X - fromPoint.X, toPoint.Y - fromPoint.Y);
        if (tangent.X == 0f && tangent.Y == 0f)
        {
            return new SKPoint(1f, 0f);
        }

        return tangent;
    }

    private static List<SKPoint> ResolveMotionCoordinatePoints(AnimationBinding binding, SvgAnimateMotion animation)
    {
        // SVG 1.1 19.2.12 (animate.AnimateMotionElement#4): values is a list of x, y pairs. As in
        // Chrome, one malformed pair (or a malformed from/to/by) disables the whole animation.
        var values = SvgAnimationParser.SplitSemicolonList(animation.Values);
        if (values.Count > 0)
        {
            var valuePoints = new List<SKPoint>(values.Count);
            foreach (var value in values)
            {
                if (!TryParseMotionCoordinatePair(value, binding.SourceTarget, out var valuePoint))
                {
                    return new List<SKPoint>();
                }

                valuePoints.Add(valuePoint);
            }

            return valuePoints;
        }

        var points = new List<SKPoint>();

        if (SvgAnimationParser.TryGetTrimmedString(animation.From, out var fromValue))
        {
            if (!TryParseMotionCoordinatePair(fromValue, binding.SourceTarget, out var fromPoint))
            {
                return new List<SKPoint>();
            }

            points.Add(fromPoint);
        }
        else
        {
            points.Add(new SKPoint(0f, 0f));
        }

        if (SvgAnimationParser.TryGetTrimmedString(animation.To, out var toValue))
        {
            if (!TryParseMotionCoordinatePair(toValue, binding.SourceTarget, out var toPoint))
            {
                return new List<SKPoint>();
            }

            points.Add(toPoint);
            return points;
        }

        if (SvgAnimationParser.TryGetTrimmedString(animation.By, out var byValue))
        {
            if (!TryParseMotionCoordinatePair(byValue, binding.SourceTarget, out var byPoint))
            {
                return new List<SKPoint>();
            }

            var startPoint = points[0];
            points.Add(new SKPoint(startPoint.X + byPoint.X, startPoint.Y + byPoint.Y));
        }

        return points;
    }

    private static bool TryParseMotionCoordinatePair(string value, SvgElement owner, out SKPoint point)
    {
        return SvgAnimationParser.TryParseMotionCoordinatePair(value, owner, out point);
    }

    private static string CreateMotionPathData(IReadOnlyList<SKPoint> points)
    {
        if (points.Count == 0)
        {
            return string.Empty;
        }

        return string.Join(
            " ",
            points.Select((point, index) => index == 0
                ? $"M{point.X.ToSvgString()} {point.Y.ToSvgString()}"
                : $"L{point.X.ToSvgString()} {point.Y.ToSvgString()}"));
    }

    private static float ParseMotionDiscreteProgress(SvgNumberCollection keyPoints, SvgNumberCollection? keyTimes, float progress)
    {
        if (keyPoints.Count == 1)
        {
            return keyPoints[0];
        }

        if (keyTimes is { Count: > 1 } && keyTimes.Count == keyPoints.Count)
        {
            for (var index = keyTimes.Count - 1; index >= 0; index--)
            {
                if (progress >= keyTimes[index])
                {
                    return keyPoints[index];
                }
            }

            return keyPoints[0];
        }

        var scaled = progress * keyPoints.Count;
        var discreteIndex = (int)Math.Floor(scaled);
        if (discreteIndex >= keyPoints.Count)
        {
            discreteIndex = keyPoints.Count - 1;
        }

        return keyPoints[Math.Max(0, discreteIndex)];
    }

    private static bool TryResolveMotionRotation(string? rotateValue, SKPoint tangent, out float angle)
    {
        return SvgAnimationParser.TryResolveMotionRotation(rotateValue, tangent, out angle);
    }

    private static bool TryCreateTransformString(SvgAnimateTransformType transformType, float[] values, out string transformValue)
    {
        transformValue = string.Empty;

        if (values.Length == 0)
        {
            return false;
        }

        SvgTransform transform = transformType switch
        {
            SvgAnimateTransformType.Translate => values.Length > 1 ? new SvgTranslate(values[0], values[1]) : new SvgTranslate(values[0]),
            SvgAnimateTransformType.Scale => values.Length > 1 ? new SvgScale(values[0], values[1]) : new SvgScale(values[0]),
            SvgAnimateTransformType.Rotate => values.Length > 2 ? new SvgRotate(values[0], values[1], values[2]) : new SvgRotate(values[0]),
            SvgAnimateTransformType.SkewX => new SvgSkew(values[0], 0f),
            SvgAnimateTransformType.SkewY => new SvgSkew(0f, values[0]),
            _ => new SvgTranslate(values[0])
        };

        transformValue = transform.ToString();
        return !string.IsNullOrWhiteSpace(transformValue);
    }

    private static float[] InterpolateTransformNumbers(SvgAnimateTransformType transformType, float[] fromValues, float[] toValues, float progress)
    {
        var length = GetExpectedTransformValueCount(transformType, fromValues, toValues);
        var result = new float[length];

        for (var index = 0; index < length; index++)
        {
            var fromValue = index < fromValues.Length ? fromValues[index] : GetDefaultTransformValue(transformType, index, fromValues);
            var toValue = index < toValues.Length ? toValues[index] : GetDefaultTransformValue(transformType, index, toValues);
            result[index] = Lerp(fromValue, toValue, progress);
        }

        return result;
    }
}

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

    private static bool TryResolveAnimatedAttributeValue(
        SvgAnimationController controller,
        AnimationBinding binding,
        TimeSpan time,
        string? currentComposedValue,
        IReadOnlyDictionary<string, SvgAnimationFrameAttributeState>? frameAttributes,
        out string value)
    {
        value = string.Empty;

        switch (binding.Animation)
        {
            case SvgSet svgSet:
                if (!TryGetSetSample(controller, binding, svgSet, time) ||
                    !SvgAnimationParser.TryGetTrimmedString(svgSet.To, out var setValue) ||
                    !AreAuthoredValuesLegal(binding, svgSet))
                {
                    return false;
                }

                value = setValue;
                return true;
            case SvgAnimateMotion animateMotion:
                if (!TryGetAnimationSample(controller, binding, animateMotion, time, allowIndefiniteDiscrete: false, out var motionSample) ||
                    !TryResolveMotionValue(binding, animateMotion, motionSample, out value))
                {
                    return false;
                }

                if (animateMotion.Additive == SvgAnimationAdditive.Sum)
                {
                    value = CombineTransformValue(ResolveCurrentComposedBaseValue(currentComposedValue, binding.BaseValueString), value);
                }

                return true;
            case SvgAnimateTransform animateTransform:
                if (!TryGetAnimationSample(controller, binding, animateTransform, time, allowIndefiniteDiscrete: false, out var transformSample) ||
                    !TryResolveTransformValue(binding, animateTransform, transformSample, out value))
                {
                    return false;
                }

                if (animateTransform.Additive == SvgAnimationAdditive.Sum)
                {
                    value = CombineTransformValue(ResolveCurrentComposedBaseValue(currentComposedValue, binding.BaseValueString), value);
                }

                return true;
            case SvgAnimateColor animateColor:
                if (!TryGetAnimationSample(controller, binding, animateColor, time, allowIndefiniteDiscrete: false, out var colorSample) ||
                    !TryResolveAnimatedValue(binding, animateColor, colorSample, forceColorInterpolation: true, frameAttributes, out value))
                {
                    return false;
                }

                if (animateColor.Additive == SvgAnimationAdditive.Sum &&
                    TryResolveAdditiveBaseValue(binding, animateColor, currentComposedValue, out var additiveColorBase) &&
                    TryAddValue(binding, additiveColorBase, value, out var additiveColorValue))
                {
                    value = additiveColorValue;
                }

                return true;
            case SvgAnimate animate:
                if (!TryGetAnimationSample(controller, binding, animate, time, allowIndefiniteDiscrete: false, out var valueSample) ||
                    !TryResolveAnimatedValue(binding, animate, valueSample, forceColorInterpolation: false, frameAttributes, out value))
                {
                    return false;
                }

                if (animate.Additive == SvgAnimationAdditive.Sum &&
                    TryResolveAdditiveBaseValue(binding, animate, currentComposedValue, out var additiveValueBase) &&
                    TryAddValue(binding, additiveValueBase, value, out var additiveValue))
                {
                    value = additiveValue;
                }

                return true;
            default:
                return false;
        }
    }

    private static void ApplyAnimation(SvgAnimationController controller, AnimationBinding binding, SvgDocument document, TimeSpan time)
    {
        var target = binding.TargetAddress.Resolve(document);
        if (target is null)
        {
            return;
        }

        switch (binding.Animation)
        {
            case SvgSet svgSet:
                ApplySet(controller, binding, target, svgSet, time);
                break;
            case SvgAnimateMotion animateMotion:
                ApplyAnimateMotion(controller, binding, target, animateMotion, time);
                break;
            case SvgAnimateTransform animateTransform:
                ApplyAnimateTransform(controller, binding, target, animateTransform, time);
                break;
            case SvgAnimateColor animateColor:
                ApplyAnimateValue(controller, binding, target, animateColor, time, forceColorInterpolation: true);
                break;
            case SvgAnimate animate:
                ApplyAnimateValue(controller, binding, target, animate, time, forceColorInterpolation: false);
                break;
        }
    }

    private static void ApplySet(SvgAnimationController controller, AnimationBinding binding, SvgElement target, SvgSet animation, TimeSpan time)
    {
        if (!TryGetSetSample(controller, binding, animation, time))
        {
            return;
        }

        if (!SvgAnimationParser.TryGetTrimmedString(animation.To, out var setValue) ||
            !AreAuthoredValuesLegal(binding, animation))
        {
            return;
        }

        _ = SetAttributeValue(target, binding.AttributeName, setValue);
    }

    private static void ApplyAnimateValue(SvgAnimationController controller, AnimationBinding binding, SvgElement target, SvgAnimationValueElement animation, TimeSpan time, bool forceColorInterpolation)
    {
        if (!TryGetAnimationSample(controller, binding, animation, time, allowIndefiniteDiscrete: false, out var sample))
        {
            return;
        }

        if (!TryResolveAnimatedValue(binding, animation, sample, forceColorInterpolation, frameAttributes: null, out var value))
        {
            return;
        }

        if (animation.Additive == SvgAnimationAdditive.Sum &&
            TryResolveAdditiveBaseValue(
                binding,
                animation,
                ConvertAttributeValueToString(GetAttributeValue(target, binding.AttributeName)),
                out var baseValue) &&
            TryAddValue(binding, baseValue, value, out var additiveValue))
        {
            value = additiveValue;
        }

        _ = SetAttributeValue(target, binding.AttributeName, value);
    }

    private static void ApplyAnimateTransform(SvgAnimationController controller, AnimationBinding binding, SvgElement target, SvgAnimateTransform animation, TimeSpan time)
    {
        if (!TryGetAnimationSample(controller, binding, animation, time, allowIndefiniteDiscrete: false, out var sample))
        {
            return;
        }

        if (!TryResolveTransformValue(binding, animation, sample, out var transformValue))
        {
            return;
        }

        if (animation.Additive == SvgAnimationAdditive.Sum)
        {
            transformValue = CombineTransformValue(
                ResolveCurrentComposedBaseValue(
                    ConvertAttributeValueToString(GetAttributeValue(target, binding.AttributeName)),
                    binding.BaseValueString),
                transformValue);
        }

        _ = SetAttributeValue(target, binding.AttributeName, transformValue);
    }

    private static void ApplyAnimateMotion(SvgAnimationController controller, AnimationBinding binding, SvgElement target, SvgAnimateMotion animation, TimeSpan time)
    {
        if (!TryGetAnimationSample(controller, binding, animation, time, allowIndefiniteDiscrete: false, out var sample))
        {
            return;
        }

        if (!TryResolveMotionValue(binding, animation, sample, out var transformValue))
        {
            return;
        }

        if (animation.Additive == SvgAnimationAdditive.Sum)
        {
            transformValue = CombineTransformValue(
                ResolveCurrentComposedBaseValue(
                    ConvertAttributeValueToString(GetAttributeValue(target, binding.AttributeName)),
                    binding.BaseValueString),
                transformValue);
        }

        _ = SetAttributeValue(target, binding.AttributeName, transformValue);
    }

    private static bool TryGetSetSample(SvgAnimationController controller, AnimationBinding binding, SvgAnimationElement animation, TimeSpan time)
    {
        if (!TryResolveCurrentInterval(controller, binding, animation, time, allowIndefiniteDiscrete: true, out var interval))
        {
            return false;
        }

        return interval.IsActive || (interval.IsFrozen && animation.AnimationFill == SvgAnimationFill.Freeze);
    }

    private readonly struct AnimationInterval
    {
        public AnimationInterval(TimeSpan begin, TimeSpan? activeEnd)
        {
            Begin = begin;
            ActiveEnd = activeEnd;
        }

        public TimeSpan Begin { get; }

        public TimeSpan? ActiveEnd { get; }

        public bool IsActive(TimeSpan time) => IsTimeInActiveInterval(Begin, ActiveEnd, time);
    }

    private readonly struct ResolvedAnimationInterval
    {
        public ResolvedAnimationInterval(ResolvedTimingInstance beginInstance, TimeSpan? activeEnd, ResolvedTimingInstance? endInstance)
        {
            BeginInstance = beginInstance;
            ActiveEnd = activeEnd;
            EndInstance = endInstance;
        }

        public ResolvedTimingInstance BeginInstance { get; }

        public TimeSpan? ActiveEnd { get; }

        public ResolvedTimingInstance? EndInstance { get; }

        public bool IsActive(TimeSpan time) => IsTimeInActiveInterval(BeginInstance.Time, ActiveEnd, time);
    }

    private static bool IsTimeInActiveInterval(TimeSpan begin, TimeSpan? activeEnd, TimeSpan time)
    {
        if (!activeEnd.HasValue)
        {
            return true;
        }

        return activeEnd.Value == begin
            ? time == begin
            : time < activeEnd.Value;
    }

    private static bool TryGetAnimationSample(SvgAnimationController controller, AnimationBinding binding, SvgAnimationElement animation, TimeSpan time, bool allowIndefiniteDiscrete, out AnimationSample sample)
    {
        sample = default;

        if (!TryResolveCurrentInterval(controller, binding, animation, time, allowIndefiniteDiscrete, out var interval))
        {
            return false;
        }

        var hasDuration = TryGetSimpleDuration(animation, out var duration);
        if (!hasDuration)
        {
            if (!allowIndefiniteDiscrete)
            {
                return false;
            }

            sample = new AnimationSample(1f, 0);
            return true;
        }

        var elapsed = interval.IsFrozen && interval.ActiveEnd.HasValue
            ? interval.ActiveEnd.Value - interval.Begin
            : time - interval.Begin;

        sample = CreateSampleAtElapsed(duration, elapsed);
        return true;
    }

    /// <summary>
    /// SMIL / SVG 1.1 19.2.8 (animate.TimingAttributes#2): the simple duration must be greater than 0.
    /// A zero or negative <c>dur</c> is an error and is ignored, exactly as if <c>dur</c> were not
    /// specified (indefinite simple duration), as in browsers.
    /// </summary>
    private static bool TryGetSimpleDuration(SvgAnimationElement animation, out TimeSpan duration)
        => TryParseClockValue(animation.Duration, out duration) && duration > TimeSpan.Zero;

    private static RepeatCountMode ParseRepeatCount(string? value, out double repeatCount)
    {
        repeatCount = 1d;

        if (!SvgAnimationParser.TryGetFirstSemicolonSegment(value, out var trimmed))
        {
            return RepeatCountMode.DefaultOne;
        }

        if (SvgAnimationParser.EqualsKeywordIgnoreCase(trimmed.AsSpan(), "indefinite"))
        {
            return RepeatCountMode.Indefinite;
        }

        // SMIL / SVG 1.1 19.2.8 (animate.TimingAttributes#3): repeatCount must be greater than 0; any
        // other value is an error and is ignored (the default single repetition applies), as in browsers.
        if (SvgAnimationParser.TryParseInvariantDouble(trimmed.AsSpan(), out repeatCount) && repeatCount > 0d)
        {
            return RepeatCountMode.Finite;
        }

        repeatCount = 1d;
        return RepeatCountMode.DefaultOne;
    }

    private static AnimationSample CreateSampleAtElapsed(TimeSpan simpleDuration, TimeSpan elapsed)
    {
        if (simpleDuration <= TimeSpan.Zero)
        {
            return new AnimationSample(1f, 0);
        }

        if (elapsed <= TimeSpan.Zero)
        {
            return new AnimationSample(0f, 0);
        }

        var elapsedTicks = elapsed.Ticks;
        var durationTicks = simpleDuration.Ticks;
        if (durationTicks <= 0)
        {
            return new AnimationSample(1f, 0);
        }

        var iterationIndex = ClampIterationIndex(elapsedTicks / durationTicks);
        var localTicks = elapsedTicks % durationTicks;
        if (localTicks == 0 && elapsedTicks > 0)
        {
            return new AnimationSample(1f, Math.Max(0, iterationIndex - 1));
        }

        var progress = (float)localTicks / durationTicks;
        return new AnimationSample(Clamp01(progress), iterationIndex);
    }

    private static bool TryResolveCurrentInterval(SvgAnimationController controller, AnimationBinding binding, SvgAnimationElement animation, TimeSpan time, bool allowIndefiniteDiscrete, out (bool IsActive, bool IsFrozen, TimeSpan Begin, TimeSpan? ActiveEnd) interval)
    {
        interval = default;

        var intervals = controller.ResolveAnimationIntervals(binding, recursionGuard: null, horizon: time);
        if (!TrySelectCurrentInterval(animation, time, intervals, requireActive: false, out var resolved))
        {
            return false;
        }

        if (resolved.IsActive(time))
        {
            interval = (true, false, resolved.BeginInstance.Time, resolved.ActiveEnd);
            return true;
        }

        if (animation.AnimationFill == SvgAnimationFill.Freeze)
        {
            interval = (false, true, resolved.BeginInstance.Time, resolved.ActiveEnd);
            return true;
        }

        return false;
    }

    private List<ResolvedTimingInstance> ResolveTimingInstancesDetailed(IReadOnlyList<TimingSpec> specs, HashSet<string>? recursionGuard, TimeSpan? horizon = null)
    {
        var instances = new List<ResolvedTimingInstance>();

        foreach (var spec in specs)
        {
            if (TryGetAccessKeyEventInstanceKey(spec, out var accessKeyEventKey))
            {
                if (!_accessKeyEventInstances.TryGetValue(accessKeyEventKey, out var eventTimes))
                {
                    continue;
                }

                for (var index = 0; index < eventTimes.Count; index++)
                {
                    var eventTime = eventTimes[index];
                    instances.Add(new ResolvedTimingInstance(
                        eventTime + spec.Offset,
                        accessKeyEventKey,
                        eventTime));
                }

                continue;
            }

            if (!spec.IsEvent)
            {
                instances.Add(new ResolvedTimingInstance(spec.Offset, eventInstanceKey: null, sourceEventTime: null));
                continue;
            }

            if (TryGetPointerEventInstanceKey(spec, out var pointerEventKey))
            {
                if (!_pointerEventInstances.TryGetValue(pointerEventKey, out var eventTimes))
                {
                    continue;
                }

                for (var index = 0; index < eventTimes.Count; index++)
                {
                    var eventTime = eventTimes[index];
                    instances.Add(new ResolvedTimingInstance(
                        eventTime + spec.Offset,
                        pointerEventKey,
                        eventTime));
                }

                continue;
            }

            var dependencyInstances = ResolveAnimationEventInstances(spec, recursionGuard, horizon);
            if (dependencyInstances.Count == 0)
            {
                continue;
            }

            var eventInstanceKey = CreateEventInstanceKey(spec.EventAddress!, spec.EventType);
            for (var index = 0; index < dependencyInstances.Count; index++)
            {
                var dependencyTime = dependencyInstances[index];
                instances.Add(new ResolvedTimingInstance(
                    dependencyTime + spec.Offset,
                    eventInstanceKey,
                    dependencyTime));
            }
        }

        SortAndDeduplicateTimingInstances(instances);
        return instances;
    }

    private List<TimeSpan> ResolveAnimationEventInstances(TimingSpec spec, HashSet<string>? recursionGuard, TimeSpan? horizon = null)
    {
        if (spec.EventAddress is null ||
            !_bindingsByAnimationAddressKey.TryGetValue(spec.EventAddress.Key, out var dependencyBinding))
        {
            return new List<TimeSpan>();
        }

        var dependencyIntervals = ResolveAnimationIntervals(dependencyBinding, recursionGuard, horizon);
        if (dependencyIntervals.Count == 0)
        {
            return new List<TimeSpan>();
        }

        var instances = new List<TimeSpan>(dependencyIntervals.Count);
        for (var index = 0; index < dependencyIntervals.Count; index++)
        {
            var interval = dependencyIntervals[index];
            switch (spec.EventType)
            {
                case SvgAnimationTimingEventType.Begin:
                    instances.Add(interval.BeginInstance.Time);
                    break;
                case SvgAnimationTimingEventType.End:
                    if (interval.ActiveEnd.HasValue)
                    {
                        instances.Add(interval.ActiveEnd.Value);
                    }

                    break;
                case SvgAnimationTimingEventType.Repeat:
                    AddRepeatEventInstances(dependencyBinding.Animation, interval, spec.RepeatIteration, instances);
                    break;
            }
        }

        if (instances.Count > 1)
        {
            instances.Sort();
        }

        return instances;
    }

    private static void AddRepeatEventInstances(
        SvgAnimationElement animation,
        ResolvedAnimationInterval interval,
        int? requestedIteration,
        List<TimeSpan> instances)
    {
        if (!TryParseClockValue(animation.Duration, out var simpleDuration) || simpleDuration <= TimeSpan.Zero)
        {
            return;
        }

        var activeEnd = interval.ActiveEnd;
        if (requestedIteration.HasValue)
        {
            AddRepeatEventInstance(interval.BeginInstance.Time, simpleDuration, activeEnd, requestedIteration.Value, instances);
            return;
        }

        var repeatLimit = ResolveRepeatEventLimit(animation, simpleDuration, interval);
        for (var iteration = 1; iteration <= repeatLimit; iteration++)
        {
            AddRepeatEventInstance(interval.BeginInstance.Time, simpleDuration, activeEnd, iteration, instances);
        }
    }

    private static int ResolveRepeatEventLimit(SvgAnimationElement animation, TimeSpan simpleDuration, ResolvedAnimationInterval interval)
    {
        const int maxUnboundedRepeatEvents = 4096;
        var repeatCountMode = ParseRepeatCount(animation.RepeatCount, out var repeatCount);
        if (repeatCountMode == RepeatCountMode.Finite)
        {
            return Math.Max(0, (int)Math.Ceiling(repeatCount) - 1);
        }

        if (interval.ActiveEnd.HasValue)
        {
            var elapsed = interval.ActiveEnd.Value - interval.BeginInstance.Time;
            if (elapsed <= TimeSpan.Zero)
            {
                return 0;
            }

            return Math.Max(0, (int)(elapsed.Ticks / simpleDuration.Ticks));
        }

        return maxUnboundedRepeatEvents;
    }

    private static void AddRepeatEventInstance(
        TimeSpan begin,
        TimeSpan simpleDuration,
        TimeSpan? activeEnd,
        int iteration,
        List<TimeSpan> instances)
    {
        if (iteration <= 0)
        {
            return;
        }

        var time = begin + Multiply(simpleDuration, iteration);
        if (time <= begin)
        {
            return;
        }

        if (activeEnd.HasValue && time >= activeEnd.Value)
        {
            return;
        }

        instances.Add(time);
    }

    private List<ResolvedAnimationInterval> ResolveAnimationIntervals(AnimationBinding binding, HashSet<string>? recursionGuard, TimeSpan? horizon = null)
    {
        var beginInstances = ResolveBeginInstances(binding, recursionGuard, horizon);
        if (beginInstances.Count == 0)
        {
            return new List<ResolvedAnimationInterval>();
        }

        var endInstances = ResolveEndTimingInstances(binding, recursionGuard, horizon);
        var allowIndefiniteDiscrete = binding.Animation is SvgSet;
        if (HasSelfEventTiming(binding.BeginSpecs, binding.AnimationAddress) ||
            HasSelfEventTiming(binding.EndSpecs, binding.AnimationAddress))
        {
            return ResolveAnimationIntervalsWithSelfSync(binding, beginInstances, endInstances, allowIndefiniteDiscrete, horizon);
        }

        return ResolveAnimationIntervalsCore(binding, beginInstances, endInstances, allowIndefiniteDiscrete, horizon);
    }
}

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

    internal SvgAnimationFrameState EvaluateFrameState(TimeSpan time)
    {
        ThrowIfDisposed();

        if (time < TimeSpan.Zero)
        {
            time = TimeSpan.Zero;
        }

        if (_cachedFrameState is { } cachedFrameState &&
            cachedFrameState.Time == time &&
            cachedFrameState.Version == _frameStateVersion)
        {
            return cachedFrameState;
        }

        var attributes = new Dictionary<string, SvgAnimationFrameAttributeState>(StringComparer.Ordinal);
        var motionTransformPrefixes = new Dictionary<string, string>(StringComparer.Ordinal);
        var transformAnimationValues = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (var binding in _frameEvaluationBindings)
        {
            attributes.TryGetValue(binding.TargetAttributeKey, out var currentAttributeState);
            if (!TryResolveAnimatedAttributeValue(this, binding, time, currentAttributeState?.Value, attributes, out var value))
            {
                continue;
            }

            if (binding.Animation is SvgAnimateMotion { Additive: not SvgAnimationAdditive.Sum })
            {
                motionTransformPrefixes[binding.TargetAttributeKey] = value;
                if (transformAnimationValues.TryGetValue(binding.TargetAttributeKey, out var transformAnimationValue))
                {
                    value = CombineTransformValue(value, transformAnimationValue);
                }
            }
            else if (binding.Animation is SvgAnimateTransform animateTransform)
            {
                transformAnimationValues[binding.TargetAttributeKey] = value;
                if (animateTransform.Additive != SvgAnimationAdditive.Sum &&
                    motionTransformPrefixes.TryGetValue(binding.TargetAttributeKey, out var motionTransformPrefix))
                {
                    value = CombineTransformValue(motionTransformPrefix, value);
                }
            }

            attributes[binding.TargetAttributeKey] = new SvgAnimationFrameAttributeState(
                binding.TargetAttributeKey,
                binding.TargetAddress,
                binding.AttributeName,
                value);
        }

        var frameState = new SvgAnimationFrameState(time, _frameStateVersion, attributes);
        _cachedFrameState = frameState;
        return frameState;
    }

    internal void ApplyFrameState(SvgDocument document, SvgAnimationFrameState frameState, SvgAnimationFrameState? previousState)
    {
        ThrowIfDisposed();

        List<AnimationBinding>? deferredSelectorRemovals = null;
        foreach (var removedKey in frameState.EnumerateRemovedKeys(previousState))
        {
            if (!_bindingsByTargetAttributeKey.TryGetValue(removedKey, out var binding))
            {
                continue;
            }

            if (RequiresSelectorStyleReapplication(binding.AttributeName))
            {
                (deferredSelectorRemovals ??= new List<AnimationBinding>()).Add(binding);
                continue;
            }

            ApplyRemovedFrameAttribute(document, binding);
        }

        List<SvgAnimationFrameAttributeState>? deferredAttributes = null;
        foreach (var attribute in frameState.EnumerateDirtyAttributes(previousState))
        {
            if (!RequiresSelectorStyleReapplication(attribute.AttributeName))
            {
                (deferredAttributes ??= new List<SvgAnimationFrameAttributeState>()).Add(attribute);
                continue;
            }

            ApplyDirtyFrameAttribute(document, attribute);
        }

        if (deferredSelectorRemovals is not null)
        {
            foreach (var binding in deferredSelectorRemovals)
            {
                ApplyRemovedFrameAttribute(document, binding);
            }
        }

        if (deferredAttributes is not null)
        {
            foreach (var attribute in deferredAttributes)
            {
                ApplyDirtyFrameAttribute(document, attribute);
            }
        }
    }

    private static void ApplyDirtyFrameAttribute(SvgDocument document, SvgAnimationFrameAttributeState attribute)
    {
        var target = attribute.TargetAddress.Resolve(document);
        if (target is null)
        {
            return;
        }

        _ = SetAttributeValue(target, attribute.AttributeName, attribute.Value);
    }

    private static void ApplyRemovedFrameAttribute(SvgDocument document, AnimationBinding binding)
    {
        var target = binding.TargetAddress.Resolve(document);
        if (target is null)
        {
            return;
        }

        if (binding.BaseValueString is not null)
        {
            _ = SetAttributeValue(target, binding.AttributeName, binding.BaseValueString);

            if (!binding.HasExplicitBaseAttribute)
            {
                _ = ClearAttributeValue(target, binding.AttributeName);
            }

            return;
        }

        _ = ClearAttributeValue(target, binding.AttributeName);
    }

    private static bool RequiresSelectorStyleReapplication(string attributeName)
    {
        return string.Equals(attributeName, "class", StringComparison.Ordinal) ||
               string.Equals(attributeName, "style", StringComparison.Ordinal);
    }

    public bool RecordPointerEvent(SvgElement? element, SvgPointerEventType eventType)
    {
        return RecordPointerEvent(element, eventType, Clock.CurrentTime);
    }

    public bool RecordPointerEvent(SvgElement? element, SvgPointerEventType eventType, TimeSpan eventTime)
    {
        ThrowIfDisposed();

        if (!HasAnimations || element is null)
        {
            return false;
        }

        var key = CreateEventInstanceKey(SvgElementAddress.Create(element), ToTimingEventType(eventType));
        if (!_pointerEventDependencies.Contains(key))
        {
            return false;
        }

        RecordUserEventInstance(_pointerEventInstances, key, eventTime);
        PrunePointerEventInstances(key);
        InvalidateFrameStateCache();
        return true;
    }

    public bool RecordAccessKey(string? accessKey)
    {
        return RecordAccessKey(accessKey, Clock.CurrentTime);
    }

    public bool RecordAccessKey(string? accessKey, TimeSpan eventTime)
    {
        ThrowIfDisposed();

        if (!HasAnimations || !TryNormalizeAccessKey(accessKey, out var normalizedAccessKey))
        {
            return false;
        }

        var key = CreateAccessKeyEventInstanceKey(normalizedAccessKey);
        if (!_accessKeyEventDependencies.Contains(key))
        {
            return false;
        }

        RecordUserEventInstance(_accessKeyEventInstances, key, eventTime);
        PruneAccessKeyEventInstances(key);
        InvalidateFrameStateCache();
        return true;
    }

    private static void RecordUserEventInstance(Dictionary<string, List<TimeSpan>> eventInstances, string key, TimeSpan eventTime)
    {
        if (eventTime < TimeSpan.Zero)
        {
            eventTime = TimeSpan.Zero;
        }

        if (!eventInstances.TryGetValue(key, out var eventTimes))
        {
            eventTimes = new List<TimeSpan>();
            eventInstances[key] = eventTimes;
        }

        eventTimes.Add(eventTime);
        eventTimes.Sort();
    }

    public void Reset()
    {
        ThrowIfDisposed();
        _pointerEventInstances.Clear();
        _accessKeyEventInstances.Clear();
        _scheduledBeginInstances.Clear();
        _scheduledEndInstances.Clear();
        InvalidateFrameStateCache();
        var currentTime = Clock.CurrentTime;
        Clock.Reset();

        if (currentTime == TimeSpan.Zero && HasAnimations)
        {
            FrameChanged?.Invoke(this, new SvgAnimationFrameChangedEventArgs(TimeSpan.Zero));
        }
    }

    private bool TryScheduleElementInstance(
        SvgAnimationElement animation,
        TimeSpan offset,
        Dictionary<string, List<TimeSpan>> scheduledInstances)
    {
        if (!TryGetBinding(animation, out var binding))
        {
            return false;
        }

        var scheduledTime = Clock.CurrentTime + offset;
        if (scheduledTime < TimeSpan.Zero)
        {
            scheduledTime = TimeSpan.Zero;
        }

        if (!scheduledInstances.TryGetValue(binding.AnimationAddress.Key, out var times))
        {
            times = new List<TimeSpan>();
            scheduledInstances[binding.AnimationAddress.Key] = times;
        }

        times.Add(scheduledTime);
        times.Sort();
        InvalidateFrameStateCache();
        return true;
    }

    private bool TryGetBinding(SvgAnimationElement animation, out AnimationBinding binding)
    {
        return _bindingsByAnimationAddressKey.TryGetValue(SvgElementAddress.Create(animation).Key, out binding!);
    }

    private IReadOnlyList<ResolvedTimingInstance> ResolveBeginInstances(AnimationBinding binding, HashSet<string>? recursionGuard, TimeSpan? horizon = null)
    {
        if (!binding.HasDynamicBeginTiming &&
            (!_scheduledBeginInstances.TryGetValue(binding.AnimationAddress.Key, out var scheduledTimes) || scheduledTimes.Count == 0))
        {
            return binding.StaticBeginInstances;
        }

        recursionGuard ??= new HashSet<string>(StringComparer.Ordinal);
        if (!recursionGuard.Add(binding.AnimationAddress.Key))
        {
            return s_emptyResolvedTimingInstances;
        }

        try
        {
            var instances = ResolveTimingInstancesDetailed(binding.BeginSpecs, recursionGuard, horizon);
            AppendScheduledInstances(binding.AnimationAddress, SvgAnimationTimingEventType.Begin, _scheduledBeginInstances, instances);
            SortAndDeduplicateTimingInstances(instances);
            return instances.Count == 0 ? s_emptyResolvedTimingInstances : instances;
        }
        finally
        {
            recursionGuard.Remove(binding.AnimationAddress.Key);
        }
    }

    private IReadOnlyList<ResolvedTimingInstance> ResolveEndTimingInstances(AnimationBinding binding, HashSet<string>? recursionGuard, TimeSpan? horizon = null)
    {
        if (!binding.HasDynamicEndTiming &&
            (!_scheduledEndInstances.TryGetValue(binding.AnimationAddress.Key, out var scheduledTimes) || scheduledTimes.Count == 0))
        {
            return binding.StaticEndInstances;
        }

        recursionGuard ??= new HashSet<string>(StringComparer.Ordinal);
        if (!recursionGuard.Add(binding.AnimationAddress.Key))
        {
            return s_emptyResolvedTimingInstances;
        }

        try
        {
            var instances = ResolveTimingInstancesDetailed(binding.EndSpecs, recursionGuard, horizon);
            AppendScheduledInstances(binding.AnimationAddress, SvgAnimationTimingEventType.End, _scheduledEndInstances, instances);
            SortAndDeduplicateTimingInstances(instances);
            return instances.Count == 0 ? s_emptyResolvedTimingInstances : instances;
        }
        finally
        {
            recursionGuard.Remove(binding.AnimationAddress.Key);
        }
    }

    private static void AppendScheduledInstances(
        SvgElementAddress animationAddress,
        SvgAnimationTimingEventType eventType,
        IReadOnlyDictionary<string, List<TimeSpan>> scheduledInstances,
        List<ResolvedTimingInstance> target)
    {
        if (!scheduledInstances.TryGetValue(animationAddress.Key, out var times) || times.Count == 0)
        {
            return;
        }

        var eventInstanceKey = CreateEventInstanceKey(animationAddress, eventType);
        for (var index = 0; index < times.Count; index++)
        {
            var time = times[index];
            target.Add(new ResolvedTimingInstance(time, eventInstanceKey, time));
        }
    }

    private static void SortAndDeduplicateTimingInstances(List<ResolvedTimingInstance> instances)
    {
        if (instances.Count <= 1)
        {
            return;
        }

        instances.Sort(static (left, right) =>
        {
            var comparison = left.Time.CompareTo(right.Time);
            if (comparison != 0)
            {
                return comparison;
            }

            comparison = string.CompareOrdinal(left.EventInstanceKey, right.EventInstanceKey);
            if (comparison != 0)
            {
                return comparison;
            }

            return Nullable.Compare(left.SourceEventTime, right.SourceEventTime);
        });

        var writeIndex = 1;
        for (var readIndex = 1; readIndex < instances.Count; readIndex++)
        {
            var previous = instances[writeIndex - 1];
            var current = instances[readIndex];
            if (previous.Time == current.Time &&
                string.Equals(previous.EventInstanceKey, current.EventInstanceKey, StringComparison.Ordinal) &&
                previous.SourceEventTime == current.SourceEventTime)
            {
                continue;
            }

            instances[writeIndex++] = current;
        }

        if (writeIndex < instances.Count)
        {
            instances.RemoveRange(writeIndex, instances.Count - writeIndex);
        }
    }

    private static bool TryResolveCurrentActiveIntervalDetailed(
        SvgAnimationElement animation,
        TimeSpan time,
        bool allowIndefiniteDiscrete,
        IReadOnlyList<ResolvedTimingInstance> beginInstances,
        IReadOnlyList<ResolvedTimingInstance> endInstances,
        out ResolvedAnimationInterval interval)
    {
        if (!TryResolveCurrentIntervalDetailed(animation, time, allowIndefiniteDiscrete, beginInstances, endInstances, out interval))
        {
            return false;
        }

        return interval.IsActive(time);
    }

    private void CollectTimelineCallbacks(
        AnimationBinding binding,
        TimeSpan? previousTime,
        TimeSpan currentTime,
        List<SvgAnimationTimelineCallback> callbacks)
    {
        var intervals = ResolveAnimationIntervals(binding, recursionGuard: null);
        if (intervals.Count == 0)
        {
            return;
        }

        for (var index = 0; index < intervals.Count; index++)
        {
            var beginTime = intervals[index].BeginInstance.Time;
            if (ShouldDispatchTimelineEvent(beginTime, previousTime, currentTime))
            {
                callbacks.Add(new SvgAnimationTimelineCallback(
                    binding.AnimationAddress,
                    "beginEvent",
                    "onbegin",
                    beginTime));
            }
        }

        for (var index = 0; index < intervals.Count; index++)
        {
            if (intervals[index].ActiveEnd is not { } endTime ||
                !ShouldDispatchTimelineEvent(endTime, previousTime, currentTime))
            {
                continue;
            }

            callbacks.Add(new SvgAnimationTimelineCallback(
                binding.AnimationAddress,
                "endEvent",
                "onend",
                endTime));
        }

        for (var index = 0; index < intervals.Count; index++)
        {
            var repeatTimes = new List<TimeSpan>();
            AddRepeatEventInstances(binding.Animation, intervals[index], requestedIteration: null, repeatTimes);
            for (var repeatIndex = 0; repeatIndex < repeatTimes.Count; repeatIndex++)
            {
                var repeatTime = repeatTimes[repeatIndex];
                if (!ShouldDispatchTimelineEvent(repeatTime, previousTime, currentTime))
                {
                    continue;
                }

                callbacks.Add(new SvgAnimationTimelineCallback(
                    binding.AnimationAddress,
                    "repeatEvent",
                    "onrepeat",
                    repeatTime));
            }
        }
    }

    private static bool ShouldDispatchTimelineEvent(TimeSpan eventTime, TimeSpan? previousTime, TimeSpan currentTime)
    {
        if (eventTime > currentTime)
        {
            return false;
        }

        return previousTime.HasValue
            ? eventTime > previousTime.Value
            : eventTime == currentTime;
    }

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }

        Clock.TimeChanged -= OnClockTimeChanged;
        _disposed = true;
    }

    private void OnClockTimeChanged(object? sender, SvgAnimationClockChangedEventArgs e)
    {
        if (_disposed || !HasAnimations)
        {
            return;
        }

        FrameChanged?.Invoke(this, new SvgAnimationFrameChangedEventArgs(e.Time));
    }

    private static HashSet<string> BuildPointerEventDependencies(IEnumerable<AnimationBinding> bindings)
    {
        var dependencies = new HashSet<string>(StringComparer.Ordinal);

        foreach (var binding in bindings)
        {
            AddEventDependencies(binding.BeginSpecs, dependencies);
            AddEventDependencies(binding.EndSpecs, dependencies);
        }

        return dependencies;
    }

    private static HashSet<string> BuildAccessKeyEventDependencies(IEnumerable<AnimationBinding> bindings)
    {
        var dependencies = new HashSet<string>(StringComparer.Ordinal);

        foreach (var binding in bindings)
        {
            AddAccessKeyEventDependencies(binding.BeginSpecs, dependencies);
            AddAccessKeyEventDependencies(binding.EndSpecs, dependencies);
        }

        return dependencies;
    }

    private static Dictionary<string, List<PointerEventDependency>> BuildPointerEventDependents(IEnumerable<AnimationBinding> bindings)
    {
        var dependents = new Dictionary<string, List<PointerEventDependency>>(StringComparer.Ordinal);

        foreach (var binding in bindings)
        {
            AddPointerEventDependents(binding, binding.BeginSpecs, dependents);
            AddPointerEventDependents(binding, binding.EndSpecs, dependents);
        }

        return dependents;
    }

    private static Dictionary<string, List<PointerEventDependency>> BuildAccessKeyEventDependents(IEnumerable<AnimationBinding> bindings)
    {
        var dependents = new Dictionary<string, List<PointerEventDependency>>(StringComparer.Ordinal);

        foreach (var binding in bindings)
        {
            AddAccessKeyEventDependents(binding, binding.BeginSpecs, dependents);
            AddAccessKeyEventDependents(binding, binding.EndSpecs, dependents);
        }

        return dependents;
    }

    private static void AddPointerEventDependents(
        AnimationBinding binding,
        IEnumerable<TimingSpec> specs,
        Dictionary<string, List<PointerEventDependency>> dependents)
    {
        foreach (var spec in specs)
        {
            if (!TryGetPointerEventInstanceKey(spec, out var eventInstanceKey))
            {
                continue;
            }

            if (!dependents.TryGetValue(eventInstanceKey, out var bindingsForKey))
            {
                bindingsForKey = new List<PointerEventDependency>();
                dependents[eventInstanceKey] = bindingsForKey;
            }

            if (bindingsForKey.Any(existing => ReferenceEquals(existing.Binding, binding)))
            {
                continue;
            }

            bindingsForKey.Add(new PointerEventDependency(binding));
        }
    }
}

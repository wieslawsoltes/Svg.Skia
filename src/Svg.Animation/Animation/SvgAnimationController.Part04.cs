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

    private static List<ResolvedAnimationInterval> ResolveAnimationIntervalsCore(
        AnimationBinding binding,
        IReadOnlyList<ResolvedTimingInstance> beginInstances,
        IReadOnlyList<ResolvedTimingInstance> endInstances,
        bool allowIndefiniteDiscrete,
        TimeSpan? horizon)
    {
        var intervals = new List<ResolvedAnimationInterval>();
        ResolvedAnimationInterval? selected = null;

        for (var index = 0; index < beginInstances.Count; index++)
        {
            var begin = beginInstances[index];
            if (horizon.HasValue && begin.Time > horizon.Value)
            {
                break;
            }

            if (selected.HasValue)
            {
                switch (binding.Animation.Restart)
                {
                    case SvgAnimationRestart.Never:
                        continue;
                    case SvgAnimationRestart.WhenNotActive:
                        if (!selected.Value.ActiveEnd.HasValue || begin.Time < selected.Value.ActiveEnd.Value)
                        {
                            continue;
                        }

                        break;
                    case SvgAnimationRestart.Always:
                        TruncateRestartedInterval(intervals, selected.Value, begin.Time);
                        break;
                }
            }

            var effectiveEndInstances = CreateEffectiveEndInstances(binding, endInstances, begin.Time, horizon);
            if (!TryResolveIntervalEndDetailed(binding.Animation, begin.Time, effectiveEndInstances, allowIndefiniteDiscrete, out var activeEnd, out var endInstance))
            {
                continue;
            }

            selected = new ResolvedAnimationInterval(begin, activeEnd, endInstance);
            intervals.Add(selected.Value);
        }

        return intervals;
    }

    private static List<ResolvedAnimationInterval> ResolveAnimationIntervalsWithSelfSync(
        AnimationBinding binding,
        IReadOnlyList<ResolvedTimingInstance> seedBeginInstances,
        IReadOnlyList<ResolvedTimingInstance> endInstances,
        bool allowIndefiniteDiscrete,
        TimeSpan? horizon)
    {
        const int maxSelfSyncIntervals = 4096;

        var pendingBeginInstances = new List<ResolvedTimingInstance>(seedBeginInstances);
        SortAndDeduplicateTimingInstances(pendingBeginInstances);

        var knownBeginTimes = new HashSet<long>();
        for (var index = 0; index < pendingBeginInstances.Count; index++)
        {
            knownBeginTimes.Add(pendingBeginInstances[index].Time.Ticks);
        }

        var intervals = new List<ResolvedAnimationInterval>();
        ResolvedAnimationInterval? selected = null;
        var cursor = 0;

        while (cursor < pendingBeginInstances.Count && intervals.Count < maxSelfSyncIntervals)
        {
            var begin = pendingBeginInstances[cursor++];
            if (horizon.HasValue && begin.Time > horizon.Value)
            {
                break;
            }

            if (selected.HasValue)
            {
                switch (binding.Animation.Restart)
                {
                    case SvgAnimationRestart.Never:
                        continue;
                    case SvgAnimationRestart.WhenNotActive:
                        if (!selected.Value.ActiveEnd.HasValue || begin.Time < selected.Value.ActiveEnd.Value)
                        {
                            continue;
                        }

                        break;
                    case SvgAnimationRestart.Always:
                        TruncateRestartedInterval(intervals, selected.Value, begin.Time);
                        break;
                }
            }

            var effectiveEndInstances = CreateEffectiveEndInstances(binding, endInstances, begin.Time, horizon);
            if (!TryResolveIntervalEndDetailed(binding.Animation, begin.Time, effectiveEndInstances, allowIndefiniteDiscrete, out var activeEnd, out var endInstance))
            {
                continue;
            }

            selected = new ResolvedAnimationInterval(begin, activeEnd, endInstance);
            intervals.Add(selected.Value);

            AddSelfSyncBeginInstances(
                binding,
                selected.Value,
                pendingBeginInstances,
                knownBeginTimes,
                horizon);

            if (pendingBeginInstances.Count > cursor)
            {
                SortAndDeduplicateTimingInstances(pendingBeginInstances);
            }
        }

        return intervals;
    }

    private static void TruncateRestartedInterval(
        List<ResolvedAnimationInterval> intervals,
        ResolvedAnimationInterval selected,
        TimeSpan restartTime)
    {
        if (intervals.Count == 0 ||
            (selected.ActiveEnd.HasValue && selected.ActiveEnd.Value <= restartTime))
        {
            return;
        }

        intervals[intervals.Count - 1] = new ResolvedAnimationInterval(
            selected.BeginInstance,
            restartTime,
            selected.EndInstance);
    }

    private static IReadOnlyList<ResolvedTimingInstance> CreateEffectiveEndInstances(
        AnimationBinding binding,
        IReadOnlyList<ResolvedTimingInstance> endInstances,
        TimeSpan beginTime,
        TimeSpan? horizon)
    {
        if (!HasSelfEventTiming(binding.EndSpecs, binding.AnimationAddress))
        {
            return endInstances;
        }

        var effective = new List<ResolvedTimingInstance>(endInstances);
        for (var index = 0; index < binding.EndSpecs.Count; index++)
        {
            var spec = binding.EndSpecs[index];
            if (!IsSelfEventTiming(spec, binding.AnimationAddress))
            {
                continue;
            }

            var eventInstanceKey = CreateEventInstanceKey(binding.AnimationAddress, spec.EventType);
            switch (spec.EventType)
            {
                case SvgAnimationTimingEventType.Begin:
                    AddSelfEndInstance(beginTime, beginTime, spec.Offset, eventInstanceKey, effective, horizon);
                    break;
                case SvgAnimationTimingEventType.Repeat:
                    var provisionalInterval = new ResolvedAnimationInterval(
                        new ResolvedTimingInstance(beginTime, eventInstanceKey: null, sourceEventTime: null),
                        activeEnd: null,
                        endInstance: null);
                    var repeatTimes = new List<TimeSpan>();
                    AddRepeatEventInstances(binding.Animation, provisionalInterval, spec.RepeatIteration, repeatTimes);
                    for (var repeatIndex = 0; repeatIndex < repeatTimes.Count; repeatIndex++)
                    {
                        AddSelfEndInstance(repeatTimes[repeatIndex], beginTime, spec.Offset, eventInstanceKey, effective, horizon);
                    }

                    break;
            }
        }

        SortAndDeduplicateTimingInstances(effective);
        return effective.Count == 0 ? s_emptyResolvedTimingInstances : effective;
    }

    private static void AddSelfEndInstance(
        TimeSpan eventTime,
        TimeSpan sourceBegin,
        TimeSpan offset,
        string eventInstanceKey,
        List<ResolvedTimingInstance> endInstances,
        TimeSpan? horizon)
    {
        var candidateTime = eventTime + offset;
        if (candidateTime <= sourceBegin ||
            (horizon.HasValue && candidateTime > horizon.Value))
        {
            return;
        }

        endInstances.Add(new ResolvedTimingInstance(candidateTime, eventInstanceKey, eventTime));
    }

    private static bool HasSelfEventTiming(IReadOnlyList<TimingSpec> specs, SvgElementAddress animationAddress)
    {
        for (var index = 0; index < specs.Count; index++)
        {
            if (IsSelfEventTiming(specs[index], animationAddress))
            {
                return true;
            }
        }

        return false;
    }

    private static bool IsSelfEventTiming(TimingSpec spec, SvgElementAddress animationAddress)
    {
        return spec.IsEvent &&
               spec.EventAddress is { } eventAddress &&
               string.Equals(eventAddress.Key, animationAddress.Key, StringComparison.Ordinal);
    }

    private static void AddSelfSyncBeginInstances(
        AnimationBinding binding,
        ResolvedAnimationInterval interval,
        List<ResolvedTimingInstance> pendingBeginInstances,
        HashSet<long> knownBeginTimes,
        TimeSpan? horizon)
    {
        for (var index = 0; index < binding.BeginSpecs.Count; index++)
        {
            var spec = binding.BeginSpecs[index];
            if (!IsSelfEventTiming(spec, binding.AnimationAddress))
            {
                continue;
            }

            var eventInstanceKey = CreateEventInstanceKey(binding.AnimationAddress, spec.EventType);
            switch (spec.EventType)
            {
                case SvgAnimationTimingEventType.Begin:
                    AddSelfSyncBeginInstance(
                        interval.BeginInstance.Time,
                        interval.BeginInstance.Time,
                        spec.Offset,
                        eventInstanceKey,
                        pendingBeginInstances,
                        knownBeginTimes,
                        horizon);
                    break;
                case SvgAnimationTimingEventType.End:
                    if (interval.ActiveEnd.HasValue)
                    {
                        AddSelfSyncBeginInstance(
                            interval.ActiveEnd.Value,
                            interval.BeginInstance.Time,
                            spec.Offset,
                            eventInstanceKey,
                            pendingBeginInstances,
                            knownBeginTimes,
                            horizon);
                    }

                    break;
                case SvgAnimationTimingEventType.Repeat:
                    var repeatEventTimes = new List<TimeSpan>();
                    AddRepeatEventInstances(binding.Animation, interval, spec.RepeatIteration, repeatEventTimes);
                    for (var repeatIndex = 0; repeatIndex < repeatEventTimes.Count; repeatIndex++)
                    {
                        AddSelfSyncBeginInstance(
                            repeatEventTimes[repeatIndex],
                            interval.BeginInstance.Time,
                            spec.Offset,
                            eventInstanceKey,
                            pendingBeginInstances,
                            knownBeginTimes,
                            horizon);
                    }

                    break;
            }
        }
    }

    private static void AddSelfSyncBeginInstance(
        TimeSpan eventTime,
        TimeSpan sourceBegin,
        TimeSpan offset,
        string eventInstanceKey,
        List<ResolvedTimingInstance> pendingBeginInstances,
        HashSet<long> knownBeginTimes,
        TimeSpan? horizon)
    {
        var candidateTime = eventTime + offset;
        if (candidateTime <= sourceBegin)
        {
            return;
        }

        if (horizon.HasValue && candidateTime > horizon.Value)
        {
            return;
        }

        if (!knownBeginTimes.Add(candidateTime.Ticks))
        {
            return;
        }

        pendingBeginInstances.Add(new ResolvedTimingInstance(candidateTime, eventInstanceKey, eventTime));
    }

    private static bool TrySelectCurrentInterval(
        SvgAnimationElement animation,
        TimeSpan time,
        IReadOnlyList<ResolvedAnimationInterval> intervals,
        bool requireActive,
        out ResolvedAnimationInterval interval)
    {
        interval = default;
        ResolvedAnimationInterval? selected = null;

        for (var index = 0; index < intervals.Count; index++)
        {
            var candidate = intervals[index];
            if (candidate.BeginInstance.Time > time)
            {
                break;
            }

            selected = candidate;
        }

        if (!selected.HasValue)
        {
            return false;
        }

        var resolved = selected.Value;
        if (resolved.IsActive(time) || (!requireActive && animation.AnimationFill == SvgAnimationFill.Freeze))
        {
            interval = resolved;
            return true;
        }

        return false;
    }

    private static bool TryResolveCurrentIntervalDetailed(
        SvgAnimationElement animation,
        TimeSpan time,
        bool allowIndefiniteDiscrete,
        IReadOnlyList<ResolvedTimingInstance> beginInstances,
        IReadOnlyList<ResolvedTimingInstance> endInstances,
        out ResolvedAnimationInterval interval)
    {
        interval = default;

        if (beginInstances.Count == 0)
        {
            return false;
        }

        ResolvedAnimationInterval? selected = null;

        for (var index = 0; index < beginInstances.Count; index++)
        {
            var begin = beginInstances[index];
            if (begin.Time > time)
            {
                break;
            }

            if (selected.HasValue)
            {
                switch (animation.Restart)
                {
                    case SvgAnimationRestart.Never:
                        continue;
                    case SvgAnimationRestart.WhenNotActive:
                        if (!selected.Value.ActiveEnd.HasValue || begin.Time < selected.Value.ActiveEnd.Value)
                        {
                            continue;
                        }

                        break;
                }
            }

            if (!TryResolveIntervalEndDetailed(animation, begin.Time, endInstances, allowIndefiniteDiscrete, out var activeEnd, out var endInstance))
            {
                continue;
            }

            selected = new ResolvedAnimationInterval(begin, activeEnd, endInstance);
        }

        if (!selected.HasValue)
        {
            return false;
        }

        var resolved = selected.Value;
        if (resolved.IsActive(time) || animation.AnimationFill == SvgAnimationFill.Freeze)
        {
            interval = resolved;
            return true;
        }

        return false;
    }

    private static bool ContainsDynamicTiming(IReadOnlyList<TimingSpec> specs)
    {
        for (var index = 0; index < specs.Count; index++)
        {
            if (specs[index].IsEvent || specs[index].IsAccessKey)
            {
                return true;
            }
        }

        return false;
    }

    private static IReadOnlyList<ResolvedTimingInstance> CreateStaticTimingInstances(IReadOnlyList<TimingSpec> specs)
    {
        if (specs.Count == 0)
        {
            return s_emptyResolvedTimingInstances;
        }

        var instances = new ResolvedTimingInstance[specs.Count];
        for (var index = 0; index < specs.Count; index++)
        {
            instances[index] = new ResolvedTimingInstance(specs[index].Offset, eventInstanceKey: null, sourceEventTime: null);
        }

        if (instances.Length > 1)
        {
            Array.Sort(instances, static (left, right) => left.Time.CompareTo(right.Time));
        }

        return instances;
    }

    private static bool TryResolveIntervalEnd(SvgAnimationElement animation, TimeSpan begin, IReadOnlyList<TimeSpan> endInstances, bool allowIndefiniteDiscrete, out TimeSpan? activeEnd)
    {
        activeEnd = null;

        TimeSpan? explicitEnd = null;
        foreach (var endInstance in endInstances)
        {
            if (endInstance > begin)
            {
                explicitEnd = endInstance;
                break;
            }
        }

        var hasDuration = TryGetSimpleDuration(animation, out var duration);
        if (!hasDuration)
        {
            if (!allowIndefiniteDiscrete)
            {
                return false;
            }

            activeEnd = ComputeIndefiniteActiveEnd(animation, begin, explicitEnd);
            return true;
        }

        activeEnd = ComputeActiveEnd(animation, begin, duration, explicitEnd);
        return true;
    }

    private static bool TryResolveIntervalEndDetailed(
        SvgAnimationElement animation,
        TimeSpan begin,
        IReadOnlyList<ResolvedTimingInstance> endInstances,
        bool allowIndefiniteDiscrete,
        out TimeSpan? activeEnd,
        out ResolvedTimingInstance? endInstance)
    {
        activeEnd = null;
        endInstance = null;

        TimeSpan? explicitEnd = null;
        for (var index = 0; index < endInstances.Count; index++)
        {
            var candidate = endInstances[index];
            if (candidate.Time <= begin)
            {
                continue;
            }

            explicitEnd = candidate.Time;
            endInstance = candidate;
            break;
        }

        var hasDuration = TryGetSimpleDuration(animation, out var duration);
        if (!hasDuration)
        {
            if (!allowIndefiniteDiscrete)
            {
                return false;
            }

            activeEnd = ComputeIndefiniteActiveEnd(animation, begin, explicitEnd);
            return true;
        }

        activeEnd = ComputeActiveEnd(animation, begin, duration, explicitEnd);
        return true;
    }

    private static TimeSpan? ComputeActiveEnd(SvgAnimationElement animation, TimeSpan begin, TimeSpan simpleDuration, TimeSpan? explicitEnd)
    {
        var totalDuration = ComputeTotalDuration(animation, simpleDuration, explicitEnd, begin);
        return totalDuration.HasValue
            ? begin + totalDuration.Value
            : null;
    }

    private static TimeSpan? ComputeIndefiniteActiveEnd(SvgAnimationElement animation, TimeSpan begin, TimeSpan? explicitEnd)
    {
        var totalDuration = ComputeConstrainedTotalDuration(animation, totalDuration: null, explicitEnd, begin);
        return totalDuration.HasValue
            ? begin + totalDuration.Value
            : null;
    }

    private static TimeSpan? ComputeTotalDuration(SvgAnimationElement animation, TimeSpan simpleDuration, TimeSpan? explicitEnd, TimeSpan begin)
    {
        TimeSpan? totalDuration;
        var repeatCountMode = ParseRepeatCount(animation.RepeatCount, out var repeatCount);

        switch (repeatCountMode)
        {
            case RepeatCountMode.Indefinite:
                totalDuration = null;
                break;
            case RepeatCountMode.Finite:
                totalDuration = Multiply(simpleDuration, repeatCount);
                break;
            default:
                totalDuration = simpleDuration;
                break;
        }

        switch (ParseRepeatDuration(animation.RepeatDuration, out var repeatDuration))
        {
            case RepeatDurationMode.Indefinite:
                if (repeatCountMode != RepeatCountMode.Finite)
                {
                    totalDuration = null;
                }

                break;
            case RepeatDurationMode.Finite:
                totalDuration = MinDuration(totalDuration, repeatDuration);
                break;
        }

        return ComputeConstrainedTotalDuration(animation, totalDuration, explicitEnd, begin);
    }
}

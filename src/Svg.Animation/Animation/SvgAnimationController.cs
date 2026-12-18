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

public sealed class SvgAnimationFrameChangedEventArgs : EventArgs
{
    internal SvgAnimationFrameChangedEventArgs(TimeSpan time)
    {
        Time = time;
    }

    public TimeSpan Time { get; }
}

internal readonly struct SvgAnimationTimelineCallback
{
    public SvgAnimationTimelineCallback(SvgElementAddress animationAddress, string eventType, string attributeName, TimeSpan time)
    {
        AnimationAddress = animationAddress;
        EventType = eventType;
        AttributeName = attributeName;
        Time = time;
    }

    public SvgElementAddress AnimationAddress { get; }

    public string EventType { get; }

    public string AttributeName { get; }

    public TimeSpan Time { get; }
}

public sealed partial class SvgAnimationController : IDisposable
{
    private static readonly ResolvedTimingInstance[] s_emptyResolvedTimingInstances = Array.Empty<ResolvedTimingInstance>();

    private readonly struct TimingSpec
    {
        public TimingSpec(TimeSpan offset)
        {
            IsEvent = false;
            IsAccessKey = false;
            Offset = offset;
            EventAddress = null;
            EventType = default;
            RepeatIteration = null;
            AccessKey = null;
        }

        public TimingSpec(SvgElementAddress eventAddress, SvgAnimationTimingEventType eventType, TimeSpan offset, int? repeatIteration = null)
        {
            IsEvent = true;
            IsAccessKey = false;
            Offset = offset;
            EventAddress = eventAddress;
            EventType = eventType;
            RepeatIteration = repeatIteration;
            AccessKey = null;
        }

        public TimingSpec(string accessKey, TimeSpan offset)
        {
            IsEvent = false;
            IsAccessKey = true;
            Offset = offset;
            EventAddress = null;
            EventType = SvgAnimationTimingEventType.AccessKey;
            RepeatIteration = null;
            AccessKey = accessKey;
        }

        public bool IsEvent { get; }

        public bool IsAccessKey { get; }

        public TimeSpan Offset { get; }

        public SvgElementAddress? EventAddress { get; }

        public SvgAnimationTimingEventType EventType { get; }

        public int? RepeatIteration { get; }

        public string? AccessKey { get; }
    }

    private readonly struct MotionSource
    {
        public MotionSource(string? pathData, IReadOnlyList<SKPoint>? points)
        {
            PathData = pathData;
            Points = points;
        }

        public string? PathData { get; }

        public IReadOnlyList<SKPoint>? Points { get; }
    }

    private readonly struct ResolvedTimingInstance
    {
        public ResolvedTimingInstance(TimeSpan time, string? eventInstanceKey, TimeSpan? sourceEventTime)
        {
            Time = time;
            EventInstanceKey = eventInstanceKey;
            SourceEventTime = sourceEventTime;
        }

        public TimeSpan Time { get; }

        public string? EventInstanceKey { get; }

        public TimeSpan? SourceEventTime { get; }
    }

    private sealed class PointerEventDependency
    {
        public PointerEventDependency(AnimationBinding binding)
        {
            Binding = binding;
        }

        public AnimationBinding Binding { get; }
    }

    private sealed class AnimationBinding
    {
        public AnimationBinding(SvgAnimationElement animation, SvgElement sourceTarget, SvgElementAddress targetAddress, string attributeName, DateTimeOffset wallclockTimeOrigin)
        {
            Animation = animation;
            AnimationAddress = SvgElementAddress.Create(animation);
            SourceTarget = sourceTarget;
            TargetAddress = targetAddress;
            AttributeName = attributeName;
            var propertyDescriptor = GetAttributePropertyDescriptor(sourceTarget, attributeName);
            ValueConverter = propertyDescriptor?.Converter;
            ValueContext = sourceTarget.OwnerDocument;
            BaseValue = GetAttributeValue(sourceTarget, attributeName);
            BaseValueString = ConvertAttributeValueToString(BaseValue);
            HasExplicitBaseAttribute = HasExplicitAnimationBaseAttribute(sourceTarget, attributeName, BaseValue);
            PropertyType = propertyDescriptor?.Type ?? BaseValue?.GetType();
            TargetAttributeKey = string.Concat(targetAddress.Key, "|", attributeName);
            BeginSpecs = ParseTimingSpecifications(animation.Begin, animation.OwnerDocument, targetAddress, wallclockTimeOrigin, includeImplicitDocumentBegin: true);
            EndSpecs = ParseTimingSpecifications(animation.End, animation.OwnerDocument, targetAddress, wallclockTimeOrigin, includeImplicitDocumentBegin: false);
            HasDynamicBeginTiming = ContainsDynamicTiming(BeginSpecs);
            HasDynamicEndTiming = ContainsDynamicTiming(EndSpecs);
            StaticBeginInstances = HasDynamicBeginTiming ? s_emptyResolvedTimingInstances : CreateStaticTimingInstances(BeginSpecs);
            StaticEndInstances = HasDynamicEndTiming ? s_emptyResolvedTimingInstances : CreateStaticTimingInstances(EndSpecs);
        }

        public SvgAnimationElement Animation { get; }

        public SvgElementAddress AnimationAddress { get; }

        public SvgElement SourceTarget { get; }

        public SvgElementAddress TargetAddress { get; }

        public string AttributeName { get; }

        public bool HasExplicitBaseAttribute { get; }

        public object? BaseValue { get; }

        public string? BaseValueString { get; }

        public Type? PropertyType { get; }

        public TypeConverter? ValueConverter { get; }

        public ITypeDescriptorContext? ValueContext { get; }

        public string TargetAttributeKey { get; }

        public IReadOnlyList<TimingSpec> BeginSpecs { get; }

        public IReadOnlyList<TimingSpec> EndSpecs { get; }

        public bool HasDynamicBeginTiming { get; }

        public bool HasDynamicEndTiming { get; }

        public IReadOnlyList<ResolvedTimingInstance> StaticBeginInstances { get; }

        public IReadOnlyList<ResolvedTimingInstance> StaticEndInstances { get; }

        private List<string>? _resolvedAnimationValues;
        private bool _resolvedAnimationValuesInitialized;
        private bool? _authoredValuesLegal;
        private MotionSource _resolvedMotionSource;
        private bool _resolvedMotionSourceInitialized;

        public bool GetAuthoredValuesLegal(Func<bool> legalityFactory)
        {
            _authoredValuesLegal ??= legalityFactory();
            return _authoredValuesLegal.Value;
        }

        public List<string> GetResolvedAnimationValues(Func<List<string>> valueFactory)
        {
            if (!_resolvedAnimationValuesInitialized)
            {
                _resolvedAnimationValues = valueFactory();
                _resolvedAnimationValuesInitialized = true;
            }

            return _resolvedAnimationValues ?? new List<string>();
        }

        public MotionSource GetResolvedMotionSource(Func<MotionSource> motionFactory)
        {
            if (!_resolvedMotionSourceInitialized)
            {
                _resolvedMotionSource = motionFactory();
                _resolvedMotionSourceInitialized = true;
            }

            return _resolvedMotionSource;
        }
    }

    private enum RepeatCountMode
    {
        DefaultOne,
        Finite,
        Indefinite
    }

    private enum RepeatDurationMode
    {
        None,
        Finite,
        Indefinite
    }

    private readonly struct AnimationSample
    {
        public AnimationSample(float progress, int iterationIndex)
        {
            Progress = progress;
            IterationIndex = iterationIndex;
        }

        public float Progress { get; }

        public int IterationIndex { get; }
    }

    private readonly struct PathDataToken
    {
        public PathDataToken(char command)
        {
            IsCommand = true;
            Command = command;
            Number = 0f;
        }

        public PathDataToken(float number)
        {
            IsCommand = false;
            Command = '\0';
            Number = number;
        }

        public bool IsCommand { get; }

        public char Command { get; }

        public float Number { get; }
    }

    private static readonly TypeConverter s_paintServerConverter = new SvgPaintServerFactory();

    private List<AnimationBinding> _bindings;
    private List<AnimationBinding> _frameEvaluationBindings;
    private Dictionary<string, AnimationBinding> _bindingsByTargetAttributeKey;
    private Dictionary<string, AnimationBinding> _bindingsByAnimationAddressKey;
    private readonly Dictionary<string, List<TimeSpan>> _pointerEventInstances = new(StringComparer.Ordinal);
    private readonly Dictionary<string, List<TimeSpan>> _accessKeyEventInstances = new(StringComparer.Ordinal);
    private readonly Dictionary<string, List<TimeSpan>> _scheduledBeginInstances = new(StringComparer.Ordinal);
    private readonly Dictionary<string, List<TimeSpan>> _scheduledEndInstances = new(StringComparer.Ordinal);
    private HashSet<string> _pointerEventDependencies;
    private HashSet<string> _accessKeyEventDependencies;
    private Dictionary<string, List<PointerEventDependency>> _pointerEventDependents;
    private Dictionary<string, List<PointerEventDependency>> _accessKeyEventDependents;
    private List<AnimationBinding> _timelineTrackedBindings;
    private int[]? _animatedTopLevelChildIndexes;
    private SvgAnimationFrameState? _cachedFrameState;
    private int _frameStateVersion;
    private bool _disposed;

    public SvgAnimationController(SvgDocument sourceDocument, DateTimeOffset? wallclockTimeOrigin = null)
    {
        SourceDocument = sourceDocument ?? throw new ArgumentNullException(nameof(sourceDocument));
        WallclockTimeOrigin = (wallclockTimeOrigin ?? DateTimeOffset.UtcNow).ToUniversalTime();
        Clock = new SvgAnimationClock();
        Clock.TimeChanged += OnClockTimeChanged;
        _bindings = DiscoverBindings(sourceDocument, WallclockTimeOrigin);
        _frameEvaluationBindings = CreateFrameEvaluationBindings(_bindings);
        _bindingsByTargetAttributeKey = BuildBindingLookup(_bindings);
        _bindingsByAnimationAddressKey = BuildAnimationBindingLookup(_bindings);
        _pointerEventDependencies = BuildPointerEventDependencies(_bindings);
        _accessKeyEventDependencies = BuildAccessKeyEventDependencies(_bindings);
        _pointerEventDependents = BuildPointerEventDependents(_bindings);
        _accessKeyEventDependents = BuildAccessKeyEventDependents(_bindings);
        _timelineTrackedBindings = DiscoverTimelineTrackedBindings(_bindings);
        _animatedTopLevelChildIndexes = DiscoverAnimatedTopLevelChildIndexes(sourceDocument, _bindings);
    }

    /// <summary>Re-discovers edited animation elements while retaining the clock and recorded timing events.</summary>
    internal void RefreshBindings()
    {
        ThrowIfDisposed();
        _bindings = DiscoverBindings(SourceDocument, WallclockTimeOrigin);
        _frameEvaluationBindings = CreateFrameEvaluationBindings(_bindings);
        _bindingsByTargetAttributeKey = BuildBindingLookup(_bindings);
        _bindingsByAnimationAddressKey = BuildAnimationBindingLookup(_bindings);
        _pointerEventDependencies = BuildPointerEventDependencies(_bindings);
        _accessKeyEventDependencies = BuildAccessKeyEventDependencies(_bindings);
        _pointerEventDependents = BuildPointerEventDependents(_bindings);
        _accessKeyEventDependents = BuildAccessKeyEventDependents(_bindings);
        _timelineTrackedBindings = DiscoverTimelineTrackedBindings(_bindings);
        _animatedTopLevelChildIndexes = DiscoverAnimatedTopLevelChildIndexes(SourceDocument, _bindings);
        InvalidateFrameStateCache();
    }

    public SvgDocument SourceDocument { get; }

    public DateTimeOffset WallclockTimeOrigin { get; }

    public SvgAnimationClock Clock { get; }

    public bool HasAnimations => _bindings.Count > 0;

    public event EventHandler<SvgAnimationFrameChangedEventArgs>? FrameChanged;

    internal bool TryGetAnimatedTopLevelChildIndexes(out IReadOnlyList<int> childIndexes)
    {
        if (_animatedTopLevelChildIndexes is not { Length: > 0 })
        {
            childIndexes = Array.Empty<int>();
            return false;
        }

        childIndexes = _animatedTopLevelChildIndexes;
        return true;
    }

    internal bool HasDocumentRootAnimationTargets()
    {
        for (var i = 0; i < _bindings.Count; i++)
        {
            if (string.IsNullOrWhiteSpace(_bindings[i].TargetAddress.Key))
            {
                return true;
            }
        }

        return false;
    }

    internal IReadOnlyList<string> GetAnimatedTargetAddressKeys()
    {
        if (_bindings.Count == 0)
        {
            return Array.Empty<string>();
        }

        var keys = new List<string>(_bindings.Count);
        var seen = new HashSet<string>(StringComparer.Ordinal);

        foreach (var binding in _bindings)
        {
            var key = binding.TargetAddress.Key;
            if (string.IsNullOrWhiteSpace(key) || !seen.Add(key))
            {
                continue;
            }

            keys.Add(key);
        }

        return keys;
    }

    internal bool BeginElement(SvgAnimationElement animation, TimeSpan offset)
    {
        ThrowIfDisposed();

        return TryScheduleElementInstance(animation, offset, _scheduledBeginInstances);
    }

    internal bool EndElement(SvgAnimationElement animation, TimeSpan offset)
    {
        ThrowIfDisposed();

        return TryScheduleElementInstance(animation, offset, _scheduledEndInstances);
    }

    internal bool TryGetStartTime(SvgAnimationElement animation, out TimeSpan startTime)
    {
        return TryGetStartTime(animation, Clock.CurrentTime, out startTime);
    }

    internal bool TryGetBaseAttributeValue(SvgElement element, string attributeName, out string value)
    {
        value = string.Empty;
        if (element is null || string.IsNullOrWhiteSpace(attributeName))
        {
            return false;
        }

        var targetAddress = SvgElementAddress.Create(element);
        if (!TryGetBindingByAttributeName(targetAddress, attributeName, out var binding))
        {
            return false;
        }

        value = binding.BaseValueString ?? string.Empty;
        return true;
    }

    private bool TryGetBindingByAttributeName(SvgElementAddress targetAddress, string attributeName, out AnimationBinding binding)
    {
        var key = string.Concat(targetAddress.Key, "|", attributeName);
        if (_bindingsByTargetAttributeKey.TryGetValue(key, out binding!))
        {
            return true;
        }

        var colonIndex = attributeName.IndexOf(':');
        if (colonIndex >= 0)
        {
            var localName = attributeName.Substring(colonIndex + 1);
            key = string.Concat(targetAddress.Key, "|", localName);
            return _bindingsByTargetAttributeKey.TryGetValue(key, out binding!);
        }

        key = string.Concat(targetAddress.Key, "|xlink:", attributeName);
        return _bindingsByTargetAttributeKey.TryGetValue(key, out binding!);
    }

    internal bool TryGetStartTime(SvgAnimationElement animation, TimeSpan currentTime, out TimeSpan startTime)
    {
        ThrowIfDisposed();

        startTime = default;
        if (!TryGetBinding(animation, out var binding))
        {
            return false;
        }

        var intervals = ResolveAnimationIntervals(binding, recursionGuard: null);
        if (intervals.Count == 0)
        {
            return false;
        }

        if (TrySelectCurrentInterval(binding.Animation, currentTime, intervals, requireActive: true, out var activeInterval))
        {
            startTime = activeInterval.BeginInstance.Time;
            return true;
        }

        for (var index = 0; index < intervals.Count; index++)
        {
            var candidate = intervals[index];
            if (candidate.BeginInstance.Time <= currentTime)
            {
                continue;
            }

            startTime = candidate.BeginInstance.Time;
            return true;
        }

        return false;
    }

    internal IReadOnlyList<SvgAnimationTimelineCallback> GetTimelineCallbacks(TimeSpan currentTime, TimeSpan? previousTime)
    {
        ThrowIfDisposed();

        if (_timelineTrackedBindings.Count == 0)
        {
            return Array.Empty<SvgAnimationTimelineCallback>();
        }

        if (previousTime.HasValue && currentTime < previousTime.Value)
        {
            return Array.Empty<SvgAnimationTimelineCallback>();
        }

        var callbacks = new List<SvgAnimationTimelineCallback>();
        for (var i = 0; i < _timelineTrackedBindings.Count; i++)
        {
            CollectTimelineCallbacks(_timelineTrackedBindings[i], previousTime, currentTime, callbacks);
        }

        callbacks.Sort(static (left, right) =>
        {
            var comparison = left.Time.CompareTo(right.Time);
            if (comparison != 0)
            {
                return comparison;
            }

            return string.CompareOrdinal(left.AttributeName, right.AttributeName);
        });

        return callbacks;
    }

    public SvgDocument CreateAnimatedDocument()
    {
        return CreateAnimatedDocument(EvaluateFrameState(Clock.CurrentTime));
    }

    public SvgDocument CreateAnimatedDocument(TimeSpan time)
    {
        ThrowIfDisposed();

        if (time < TimeSpan.Zero)
        {
            time = TimeSpan.Zero;
        }

        return CreateAnimatedDocument(EvaluateFrameState(time));
    }

    internal SvgDocument CreateAnimatedDocument(SvgAnimationFrameState frameState)
    {
        ThrowIfDisposed();

        var clone = SourceDocument.DeepCopy() as SvgDocument
            ?? throw new InvalidOperationException("Svg animation runtime requires SvgDocument.DeepCopy() to return SvgDocument.");
        clone.RebindSameDocumentDeferredPaintServers();

        if (_bindings.Count == 0)
        {
            return clone;
        }

        ApplyFrameState(clone, frameState, previousState: null);

        return clone;
    }
}

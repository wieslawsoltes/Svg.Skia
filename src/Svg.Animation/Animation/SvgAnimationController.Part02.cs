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

    private static void AddAccessKeyEventDependents(
        AnimationBinding binding,
        IEnumerable<TimingSpec> specs,
        Dictionary<string, List<PointerEventDependency>> dependents)
    {
        foreach (var spec in specs)
        {
            if (!TryGetAccessKeyEventInstanceKey(spec, out var eventInstanceKey))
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

    private static List<AnimationBinding> CreateFrameEvaluationBindings(List<AnimationBinding> bindings)
    {
        return bindings
            .Select(static (binding, index) => (binding, index))
            .OrderBy(static entry => IsCurrentColorSourceAttribute(entry.binding.AttributeName) ? 0 : 1)
            .ThenBy(static entry => entry.index)
            .Select(static entry => entry.binding)
            .ToList();
    }

    private static Dictionary<string, AnimationBinding> BuildBindingLookup(IEnumerable<AnimationBinding> bindings)
    {
        var lookup = new Dictionary<string, AnimationBinding>(StringComparer.Ordinal);

        foreach (var binding in bindings)
        {
            if (!lookup.ContainsKey(binding.TargetAttributeKey))
            {
                lookup.Add(binding.TargetAttributeKey, binding);
            }
        }

        return lookup;
    }

    private static Dictionary<string, AnimationBinding> BuildAnimationBindingLookup(IEnumerable<AnimationBinding> bindings)
    {
        var lookup = new Dictionary<string, AnimationBinding>(StringComparer.Ordinal);

        foreach (var binding in bindings)
        {
            if (!lookup.ContainsKey(binding.AnimationAddress.Key))
            {
                lookup.Add(binding.AnimationAddress.Key, binding);
            }
        }

        return lookup;
    }

    private static List<AnimationBinding> DiscoverTimelineTrackedBindings(IEnumerable<AnimationBinding> bindings)
    {
        var trackedBindings = new List<AnimationBinding>();

        foreach (var binding in bindings)
        {
            trackedBindings.Add(binding);
        }

        return trackedBindings;
    }

    private static int[]? DiscoverAnimatedTopLevelChildIndexes(SvgDocument sourceDocument, IEnumerable<AnimationBinding> bindings)
    {
        var indexes = new SortedSet<int>();

        foreach (var binding in bindings)
        {
            var current = binding.SourceTarget;
            while (current.Parent is SvgElement parent && parent is not SvgDocument)
            {
                current = parent;
            }

            if (current.Parent is not SvgDocument)
            {
                return null;
            }

            var childIndex = sourceDocument.Children.IndexOf(current);
            if (childIndex < 0)
            {
                return null;
            }

            indexes.Add(childIndex);
        }

        return indexes.Count > 0 ? indexes.ToArray() : null;
    }

    private static void AddEventDependencies(IEnumerable<TimingSpec> specs, HashSet<string> dependencies)
    {
        foreach (var spec in specs)
        {
            if (TryGetPointerEventInstanceKey(spec, out var eventInstanceKey))
            {
                dependencies.Add(eventInstanceKey);
            }
        }
    }

    private static void AddAccessKeyEventDependencies(IEnumerable<TimingSpec> specs, HashSet<string> dependencies)
    {
        foreach (var spec in specs)
        {
            if (TryGetAccessKeyEventInstanceKey(spec, out var eventInstanceKey))
            {
                dependencies.Add(eventInstanceKey);
            }
        }
    }

    private static bool TryGetPointerEventInstanceKey(TimingSpec spec, out string key)
    {
        if (spec.IsEvent && IsPointerTimingEventType(spec.EventType))
        {
            key = CreateEventInstanceKey(spec.EventAddress!, spec.EventType);
            return true;
        }

        key = string.Empty;
        return false;
    }

    private static bool TryGetAccessKeyEventInstanceKey(TimingSpec spec, out string key)
    {
        if (spec.IsAccessKey && spec.AccessKey is { } accessKey)
        {
            key = CreateAccessKeyEventInstanceKey(accessKey);
            return true;
        }

        key = string.Empty;
        return false;
    }

    private static bool HasExplicitAnimationBaseAttribute(SvgElement sourceTarget, string attributeName, object? baseValue)
    {
        if (sourceTarget.ContainsAttribute(attributeName))
        {
            return true;
        }

        return IsHrefAnimationAttribute(attributeName) && baseValue is not null;
    }

    private static bool IsHrefAnimationAttribute(string attributeName)
    {
        return string.Equals(attributeName, "href", StringComparison.Ordinal) ||
               string.Equals(attributeName, "xlink:href", StringComparison.Ordinal) ||
               attributeName.StartsWith(SvgNamespaces.XLinkNamespace + ":href", StringComparison.Ordinal);
    }

    private static List<AnimationBinding> DiscoverBindings(SvgDocument sourceDocument, DateTimeOffset wallclockTimeOrigin)
    {
        var bindings = new List<AnimationBinding>();

        foreach (var animation in sourceDocument.Descendants().OfType<SvgAnimationElement>())
        {
            var target = animation.TargetElement;
            var attributeName = ResolveAttributeName(animation);

            if (target is null || string.IsNullOrWhiteSpace(attributeName) || IsNonAnimatableAttribute(attributeName!))
            {
                continue;
            }

            if (ShouldIgnorePaintServerDefinitionAnimateColorBinding(animation, target, attributeName!))
            {
                continue;
            }

            bindings.Add(new AnimationBinding(animation, target, SvgElementAddress.Create(target), attributeName!, wallclockTimeOrigin));
        }

        return bindings;
    }

    private static bool ShouldIgnorePaintServerDefinitionAnimateColorBinding(
        SvgAnimationElement animation,
        SvgElement target,
        string attributeName)
    {
        // Direct SVG 1.1 animateColor interpolation is supported. This guard is
        // limited to inherited paint-server color state in defs, where current
        // browser snapshots keep referenced gradients stable while regular
        // numeric animation on the same subtree still applies.
        if (animation is not SvgAnimateColor ||
            !IsInheritedPaintServerColorAttribute(attributeName) ||
            !IsInsideDefinitions(target))
        {
            return false;
        }

        return SubtreeContainsPaintServer(target);
    }

    private static bool IsInheritedPaintServerColorAttribute(string attributeName)
    {
        return string.Equals(attributeName, "color", StringComparison.Ordinal) ||
               string.Equals(attributeName, "stop-color", StringComparison.Ordinal);
    }

    private static bool IsCurrentColorSourceAttribute(string attributeName)
    {
        return string.Equals(attributeName, "color", StringComparison.Ordinal);
    }

    private static bool IsInsideDefinitions(SvgElement element)
    {
        for (var current = element.Parent as SvgElement; current is not null; current = current.Parent as SvgElement)
        {
            if (current is SvgDefinitionList)
            {
                return true;
            }
        }

        return false;
    }

    private static bool SubtreeContainsPaintServer(SvgElement element)
    {
        if (element is SvgPaintServer)
        {
            return true;
        }

        for (var i = 0; i < element.Children.Count; i++)
        {
            if (SubtreeContainsPaintServer(element.Children[i]))
            {
                return true;
            }
        }

        return false;
    }

    private void InvalidateFrameStateCache()
    {
        _frameStateVersion++;
        _cachedFrameState = null;
    }

    private static List<TimingSpec> ParseTimingSpecifications(string? value, SvgDocument? document, SvgElementAddress defaultEventAddress, DateTimeOffset wallclockTimeOrigin, bool includeImplicitDocumentBegin)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return includeImplicitDocumentBegin
                ? new List<TimingSpec> { new(TimeSpan.Zero) }
                : new List<TimingSpec>();
        }

        var specs = new List<TimingSpec>();
        foreach (var token in SvgAnimationParser.SplitSemicolonList(value))
        {
            if (SvgAnimationParser.TryParseClockValue(token, out var clockOffset))
            {
                specs.Add(new TimingSpec(clockOffset));
                continue;
            }

            if (SvgAnimationParser.TryParseWallclockTimingSpec(token, out var wallclockTime))
            {
                specs.Add(new TimingSpec(wallclockTime.ToUniversalTime() - wallclockTimeOrigin));
                continue;
            }

            if (SvgAnimationParser.TryParseAccessKeyTimingSpec(token, out var accessKey, out var accessKeyOffset))
            {
                specs.Add(new TimingSpec(NormalizeAccessKey(accessKey), accessKeyOffset));
                continue;
            }

            if (TryParseEventTimingSpec(token, document, defaultEventAddress, out var eventTimingSpec))
            {
                specs.Add(eventTimingSpec);
            }
        }

        return specs;
    }

    private void PrunePointerEventInstances(string key)
    {
        if (!_pointerEventInstances.TryGetValue(key, out var eventTimes) ||
            eventTimes.Count <= 1)
        {
            return;
        }

        PruneUserEventInstances(key, eventTimes, _pointerEventDependents);
    }

    private void PruneAccessKeyEventInstances(string key)
    {
        if (!_accessKeyEventInstances.TryGetValue(key, out var eventTimes) ||
            eventTimes.Count <= 1)
        {
            return;
        }

        PruneUserEventInstances(key, eventTimes, _accessKeyEventDependents);
    }

    private void PruneUserEventInstances(
        string key,
        List<TimeSpan> eventTimes,
        IReadOnlyDictionary<string, List<PointerEventDependency>> dependentsByKey)
    {
        if (!dependentsByKey.TryGetValue(key, out var dependents) ||
            dependents.Count == 0)
        {
            eventTimes.Clear();
            return;
        }

        eventTimes.Sort();

        var currentTime = Clock.CurrentTime;
        var relevantEventTimes = new HashSet<long>();

        foreach (var dependent in dependents)
        {
            CollectRelevantEventTimesForBinding(key, dependent.Binding, currentTime, relevantEventTimes);
        }

        eventTimes.RemoveAll(eventTime => !relevantEventTimes.Contains(eventTime.Ticks));
    }

    private void CollectRelevantEventTimesForBinding(
        string key,
        AnimationBinding binding,
        TimeSpan currentTime,
        HashSet<long> relevantEventTimes)
    {
        var beginInstances = ResolveBeginInstances(binding, recursionGuard: null);
        var endInstances = ResolveEndTimingInstances(binding, recursionGuard: null);

        PreserveFutureEventInstances(key, beginInstances, currentTime, relevantEventTimes);
        PreserveFutureEventInstances(key, endInstances, currentTime, relevantEventTimes);

        var allowIndefiniteDiscrete = binding.Animation is SvgSet;
        if (!TryResolveCurrentIntervalDetailed(binding.Animation, currentTime, allowIndefiniteDiscrete, beginInstances, endInstances, out var interval))
        {
            return;
        }

        if (interval.BeginInstance.EventInstanceKey == key && interval.BeginInstance.SourceEventTime.HasValue)
        {
            relevantEventTimes.Add(interval.BeginInstance.SourceEventTime.Value.Ticks);
        }

        if (interval.EndInstance is { EventInstanceKey: var endKey, SourceEventTime: { } endSourceTime } &&
            endKey == key)
        {
            relevantEventTimes.Add(endSourceTime.Ticks);
        }
    }

    private static void PreserveFutureEventInstances(
        string key,
        IReadOnlyList<ResolvedTimingInstance> instances,
        TimeSpan currentTime,
        HashSet<long> relevantEventTimes)
    {
        for (var index = 0; index < instances.Count; index++)
        {
            var instance = instances[index];
            if (instance.Time <= currentTime ||
                instance.EventInstanceKey != key ||
                !instance.SourceEventTime.HasValue)
            {
                continue;
            }

            relevantEventTimes.Add(instance.SourceEventTime.Value.Ticks);
        }
    }

    private static bool TryParseEventTimingSpec(string value, SvgDocument? document, SvgElementAddress defaultEventAddress, out TimingSpec spec)
    {
        spec = default;

        if (!SvgAnimationParser.TryParseEventTimingSpec(value, document, defaultEventAddress, out var parsedTiming))
        {
            return false;
        }

        spec = new TimingSpec(parsedTiming.EventAddress, parsedTiming.EventType, parsedTiming.Offset, parsedTiming.RepeatIteration);
        return true;
    }

    // SVG 1.1 19.2.7 (animate.TargetAttributes#2): the target attribute must be animatable.
    // These attributes are "Animatable: no" on every element; Chrome ignores animations of them
    // too (id, systemLanguage, requiredExtensions, xml:space verified over HTTP). The style
    // attribute is deliberately still animatable here (CreateAnimatedDocument_AppliesAnimatedInlineStyle),
    // although Chrome ignores it.
    private static readonly HashSet<string> s_nonAnimatableAttributes = new(StringComparer.Ordinal)
    {
        "id", "xml:base", "xml:lang", "xml:space", "lang",
        "requiredFeatures", "requiredExtensions", "systemLanguage", "externalResourcesRequired",
        "version", "baseProfile", "contentScriptType", "contentStyleType", "zoomAndPan",
        // SVG 1.1 19.2.6 (animate.TargetAttributes#2): 'style' is not animatable; Chrome ignores it too.
        "style",
    };

    internal static bool IsNonAnimatableAttribute(string attributeName)
    {
        // Event handler attributes (onclick, onload, ...) are not animatable either.
        return s_nonAnimatableAttributes.Contains(attributeName) ||
               (attributeName.Length > 2 &&
                attributeName.StartsWith("on", StringComparison.Ordinal) &&
                attributeName.IndexOf(':') < 0 &&
                IsAsciiLowerLetters(attributeName));
    }

    private static bool IsAsciiLowerLetters(string value)
    {
        foreach (var ch in value)
        {
            if (ch < 'a' || ch > 'z')
            {
                return false;
            }
        }

        return true;
    }

    private static string? ResolveAttributeName(SvgAnimationElement animation)
    {
        if (animation is SvgAnimateMotion)
        {
            return "transform";
        }

        if (animation is SvgAnimateTransform animateTransform)
        {
            return string.IsNullOrWhiteSpace(animateTransform.AnimationAttributeName)
                ? "transform"
                : ResolveNamespacedAnimationAttributeName(animation, animateTransform.AnimationAttributeName);
        }

        if (animation is SvgAnimationAttributeElement attributeAnimation)
        {
            return ResolveNamespacedAnimationAttributeName(animation, attributeAnimation.AnimationAttributeName);
        }

        return null;
    }

    private static string? ResolveNamespacedAnimationAttributeName(SvgAnimationElement animation, string? attributeName)
    {
        if (string.IsNullOrWhiteSpace(attributeName))
        {
            return attributeName;
        }

        var resolvedAttributeName = attributeName!;
        var colonIndex = resolvedAttributeName.IndexOf(':');
        if (colonIndex <= 0 || colonIndex == resolvedAttributeName.Length - 1)
        {
            return resolvedAttributeName;
        }

        var prefix = resolvedAttributeName.Substring(0, colonIndex);
        var localName = resolvedAttributeName.Substring(colonIndex + 1);
        if (TryResolveNamespace(animation, prefix, out var namespaceName))
        {
            if (string.Equals(namespaceName, SvgNamespaces.XLinkNamespace, StringComparison.Ordinal))
            {
                return string.Concat("xlink:", localName);
            }

            if (string.Equals(namespaceName, SvgNamespaces.XmlNamespace, StringComparison.Ordinal))
            {
                return string.Concat("xml:", localName);
            }

            return resolvedAttributeName;
        }

        return resolvedAttributeName;
    }

    private static bool TryResolveNamespace(SvgElement element, string prefix, out string namespaceName)
    {
        for (SvgElement? current = element; current is not null; current = current.Parent as SvgElement)
        {
            if (current.Namespaces.TryGetValue(prefix, out var resolvedNamespace))
            {
                namespaceName = resolvedNamespace;
                return true;
            }
        }

        var document = element as SvgDocument ?? element.OwnerDocument;
        if (document is not null && document.Namespaces.TryGetValue(prefix, out var documentNamespace))
        {
            namespaceName = documentNamespace;
            return true;
        }

        namespaceName = string.Empty;
        return false;
    }
}

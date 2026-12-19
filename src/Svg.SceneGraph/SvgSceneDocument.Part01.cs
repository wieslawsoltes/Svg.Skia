using System;
using System.Collections;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

public sealed partial class SvgSceneDocument
{

    private void RebuildResourceGraph(
        SvgElementAddressKeyCache addressKeyCache,
        bool includeMarkerReferences,
        bool includeClipPathReferences)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene resource indexing");
        if (SourceDocument is null)
        {
            return;
        }

        var activeResources = _resourceGraphActiveResources;
        var pendingDependencyKeysByResource = _resourceGraphPendingDependencyKeys;
        var traversalStack = _resourceGraphTraversalStack;
        activeResources.Clear();
        pendingDependencyKeysByResource.Clear();
        traversalStack.Clear();
        traversalStack.Push((SourceDocument, null, false));

        try
        {
            while (traversalStack.Count > 0)
            {
                var frame = traversalStack.Pop();
                if (frame.IsExit)
                {
                    if (frame.ResourceToExit is not null &&
                        activeResources.Count > 0 &&
                        ReferenceEquals(activeResources[activeResources.Count - 1], frame.ResourceToExit))
                    {
                        activeResources.RemoveAt(activeResources.Count - 1);
                    }

                    continue;
                }

                var element = frame.Element;
                var elementAddressKey = addressKeyCache.GetOrCreate(element);
                SvgSceneResource? enteredResource = null;

                if (SvgSceneCompiler.TryGetResourceKind(element, out var resourceKind) &&
                    !string.IsNullOrWhiteSpace(elementAddressKey))
                {
                    enteredResource = new SvgSceneResource(elementAddressKey!, resourceKind, element, elementAddressKey);
                    _resourcesByKey[elementAddressKey!] = enteredResource;

                    if (!string.IsNullOrWhiteSpace(enteredResource.Id) && !_resourcesById.ContainsKey(enteredResource.Id!))
                    {
                        _resourcesById.Add(enteredResource.Id!, enteredResource);
                    }

                    activeResources.Add(enteredResource);
                    traversalStack.Push((element, enteredResource, true));
                }

                if (!string.IsNullOrWhiteSpace(elementAddressKey))
                {
                    for (var i = 0; i < activeResources.Count; i++)
                    {
                        var resource = activeResources[i];
                        resource.AddSubtreeAddress(elementAddressKey!);
                        if (!_resourcesByAddress.TryGetValue(elementAddressKey!, out var resources))
                        {
                            resources = new List<SvgSceneResource>();
                            _resourcesByAddress.Add(elementAddressKey!, resources);
                        }

                        resources.Add(resource);
                    }
                }

                if (activeResources.Count > 0 &&
                    SvgSceneCompiler.MayReferenceOtherElements(element, includeMarkerReferences, includeClipPathReferences))
                {
                    SvgSceneCompiler.VisitReferencedElements(
                        element,
                        static (_, dependencyAddressKey, state) =>
                        {
                            for (var i = 0; i < state.ActiveResources.Count; i++)
                            {
                                var resource = state.ActiveResources[i];
                                if (!state.PendingDependencyKeysByResource.TryGetValue(resource.Key, out var dependencyKeys))
                                {
                                    dependencyKeys = new HashSet<string>(StringComparer.Ordinal);
                                    state.PendingDependencyKeysByResource.Add(resource.Key, dependencyKeys);
                                }

                                dependencyKeys.Add(dependencyAddressKey);
                            }
                        },
                        includeMarkerReferences,
                        includeClipPathReferences,
                        addressKeyCache.GetOrCreate,
                        (ActiveResources: activeResources, PendingDependencyKeysByResource: pendingDependencyKeysByResource));
                }

                for (var i = element.Children.Count - 1; i >= 0; i--)
                {
                    traversalStack.Push((element.Children[i], null, false));
                }
            }
        }
        finally
        {
            activeResources.Clear();
            traversalStack.Clear();
        }

        foreach (var resource in _resourcesByKey.Values)
        {
            if (!pendingDependencyKeysByResource.TryGetValue(resource.Key, out var dependencyAddressKeys))
            {
                continue;
            }

            foreach (var dependencyAddressKey in dependencyAddressKeys)
            {
                if (_resourcesByKey.TryGetValue(dependencyAddressKey, out var dependencyResource))
                {
                    resource.AddDependency(dependencyResource.Key);
                    dependencyResource.AddReverseDependency(resource.Key);
                }
            }
        }

        pendingDependencyKeysByResource.Clear();
    }

    internal void RegisterNodeDependencies(SvgElementAddressKeyCache addressKeyCache)
    {
        RegisterNodeDependencies(addressKeyCache, _mayContainReferenceDependencies);
    }

    internal void RegisterNodeDependencies(SvgElementAddressKeyCache addressKeyCache, bool includeReferencedDependencies)
    {
        var useNodeSubtreeRegistration = !includeReferencedDependencies &&
                                         _addressableElementCount > 0 &&
                                         _nodesByAddress.Count >= _addressableElementCount;
        RegisterNodeDependencies(
            addressKeyCache,
            includeReferencedDependencies,
            _mayContainMarkerReferenceDeclarations,
            _mayContainClipPathDeclarations,
            useNodeSubtreeRegistration);
    }

    private void RegisterNodeDependencies(
        SvgElementAddressKeyCache addressKeyCache,
        bool includeReferencedDependencies,
        bool includeMarkerReferences,
        bool includeClipPathReferences,
        bool useNodeSubtreeRegistration = false)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene dependency indexing");
        if (_compilationRootsByKey.Count == 0)
        {
            return;
        }

        if (!includeReferencedDependencies)
        {
            _useOnDemandSubtreeCompilationRoots = true;
            return;
        }

        if (useNodeSubtreeRegistration)
        {
            RegisterCompilationRootSubtreeAddressesFromNodes();
        }
        else
        {
            RegisterCompilationRootSubtreeAddresses(addressKeyCache);
        }
        var activeCompilationRootKeys = _nodeDependencyActiveCompilationRootKeys;
        activeCompilationRootKeys.Clear();
        try
        {
            RegisterNodeDependencies(Root, activeCompilationRootKeys, addressKeyCache, includeMarkerReferences, includeClipPathReferences);
        }
        finally
        {
            activeCompilationRootKeys.Clear();
        }
    }

    private (bool HasResourceElements, bool HasReferenceDependencies, bool HasMarkerReferenceDeclarations, bool HasClipPathDeclarations, bool HasMaskDeclarations, bool HasFilterDeclarations, int AddressableElementCount, int ElementIdCount) AnalyzeDependencyRequirements(bool? knownMarkerReferenceDeclarations)
    {
        if (SourceDocument is null)
        {
            return (false, false, false, false, false, false, 0, 0);
        }

        var featureFlags = SourceDocument.GetCascadedStyleFeatureFlags(
            SvgCascadedStyleFeatureFlags.ClipPath |
            SvgCascadedStyleFeatureFlags.Mask |
            SvgCascadedStyleFeatureFlags.Filter);
        var hasResourceElements = false;
        var hasReferenceDependencies = false;
        var hasMarkerReferenceDeclarations = knownMarkerReferenceDeclarations.GetValueOrDefault();
        var hasClipPathDeclarations = (featureFlags & SvgCascadedStyleFeatureFlags.ClipPath) != 0;
        var hasMaskDeclarations = (featureFlags & SvgCascadedStyleFeatureFlags.Mask) != 0;
        var hasFilterDeclarations = (featureFlags & SvgCascadedStyleFeatureFlags.Filter) != 0;
        var addressableElementCount = 0;
        var elementIdCount = 0;
        var traversalStack = _elementTraversalStack;
        traversalStack.Clear();
        traversalStack.Push(SourceDocument);

        while (traversalStack.Count > 0)
        {
            var element = traversalStack.Pop();
            if (!ReferenceEquals(element, SourceDocument))
            {
                addressableElementCount++;
            }

            if (!string.IsNullOrWhiteSpace(element.ID))
            {
                elementIdCount++;
            }

            if (!hasResourceElements &&
                SvgSceneCompiler.TryGetResourceKind(element, out _))
            {
                hasResourceElements = true;
            }

            if (!knownMarkerReferenceDeclarations.HasValue &&
                !hasMarkerReferenceDeclarations &&
                SvgSceneCompiler.HasOwnMarkerReferenceDeclarationCandidate(element))
            {
                hasMarkerReferenceDeclarations = true;
            }

            if (!hasReferenceDependencies &&
                SvgSceneCompiler.MayReferenceOtherElements(element, hasMarkerReferenceDeclarations, hasClipPathDeclarations))
            {
                hasReferenceDependencies = true;
            }

            if (hasResourceElements &&
                hasReferenceDependencies &&
                (knownMarkerReferenceDeclarations.HasValue || hasMarkerReferenceDeclarations) &&
                hasClipPathDeclarations)
            {
                break;
            }

            for (var i = element.Children.Count - 1; i >= 0; i--)
            {
                traversalStack.Push(element.Children[i]);
            }
        }

        traversalStack.Clear();

        return (hasResourceElements, hasReferenceDependencies, hasMarkerReferenceDeclarations, hasClipPathDeclarations, hasMaskDeclarations, hasFilterDeclarations, addressableElementCount, elementIdCount);
    }

    private bool TryGetOnDemandSubtreeCompilationRoots(string addressKey, out CompilationRootKeySet compilationRootKeys)
    {
        compilationRootKeys = default;

        var lookupKey = addressKey;
        while (!string.IsNullOrWhiteSpace(lookupKey))
        {
            if (_nodesByAddress.TryGetValue(lookupKey, out var nodes))
            {
                AddOnDemandSubtreeCompilationRoots(nodes, ref compilationRootKeys);
                return compilationRootKeys.Count > 0;
            }

            var parentSeparatorIndex = lookupKey.LastIndexOf('/');
            if (parentSeparatorIndex < 0)
            {
                break;
            }

            lookupKey = lookupKey.Substring(0, parentSeparatorIndex);
        }

        return false;
    }

    private static void AddOnDemandSubtreeCompilationRoots(NodeAddressSet nodes, ref CompilationRootKeySet compilationRootKeys)
    {
        for (var i = 0; i < nodes.Count; i++)
        {
            for (var current = nodes[i]; current is not null; current = current.Parent)
            {
                if (current.IsCompilationRootBoundary &&
                    !string.IsNullOrWhiteSpace(current.CompilationRootKey))
                {
                    compilationRootKeys.Add(current.CompilationRootKey!);
                }
            }
        }
    }

    private void RegisterCompilationRootSubtreeAddressesFromNodes()
    {
        var activeCompilationRootKeys = _compilationRootSubtreeActiveKeys;
        activeCompilationRootKeys.Clear();
        try
        {
            RegisterCompilationRootSubtreeAddressesFromNode(Root, activeCompilationRootKeys);
        }
        finally
        {
            activeCompilationRootKeys.Clear();
        }
    }

    private void RegisterCompilationRootSubtreeAddressesFromNode(
        SvgSceneNode node,
        List<string> activeCompilationRootKeys)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene dependency traversal");
        var addedCompilationRootKey = false;
        if (node.IsCompilationRootBoundary && !string.IsNullOrWhiteSpace(node.CompilationRootKey))
        {
            activeCompilationRootKeys.Add(node.CompilationRootKey!);
            addedCompilationRootKey = true;
        }

        if (activeCompilationRootKeys.Count > 0 && !string.IsNullOrWhiteSpace(node.ElementAddressKey))
        {
            for (var i = 0; i < activeCompilationRootKeys.Count; i++)
            {
                RegisterDependentAddress(node.ElementAddressKey!, activeCompilationRootKeys[i]);
            }
        }

        if (node.MaskNode is { } maskNode)
        {
            RegisterCompilationRootSubtreeAddressesFromNode(maskNode, activeCompilationRootKeys);
        }

        for (var i = 0; i < node.Children.Count; i++)
        {
            RegisterCompilationRootSubtreeAddressesFromNode(node.Children[i], activeCompilationRootKeys);
        }

        if (addedCompilationRootKey)
        {
            activeCompilationRootKeys.RemoveAt(activeCompilationRootKeys.Count - 1);
        }
    }

    private void RegisterCompilationRootSubtreeAddresses(SvgElementAddressKeyCache addressKeyCache)
    {
        if (SourceDocument is null)
        {
            return;
        }

        var compilationRootsByElement = BuildCompilationRootLookup(addressKeyCache);
        if (compilationRootsByElement is null || compilationRootsByElement.Count == 0)
        {
            return;
        }

        var activeCompilationRootKeys = _compilationRootSubtreeActiveKeys;
        var traversalStack = _compilationRootSubtreeTraversalStack;
        activeCompilationRootKeys.Clear();
        traversalStack.Clear();
        traversalStack.Push((SourceDocument, 0, false));

        try
        {
            while (traversalStack.Count > 0)
            {
                var frame = traversalStack.Pop();
                if (frame.IsExit)
                {
                    if (frame.AddedCompilationRootCount > 0)
                    {
                        activeCompilationRootKeys.RemoveRange(
                            activeCompilationRootKeys.Count - frame.AddedCompilationRootCount,
                            frame.AddedCompilationRootCount);
                    }

                    continue;
                }

                var addedCompilationRootCount = 0;
                if (compilationRootsByElement.TryGetValue(frame.Element, out var elementCompilationRootKeys))
                {
                    addedCompilationRootCount = elementCompilationRootKeys.Count;
                    for (var i = 0; i < elementCompilationRootKeys.Count; i++)
                    {
                        activeCompilationRootKeys.Add(elementCompilationRootKeys[i]);
                    }

                    traversalStack.Push((frame.Element, addedCompilationRootCount, true));
                }

                var subtreeAddressKey = addressKeyCache.GetOrCreate(frame.Element);
                if (!string.IsNullOrWhiteSpace(subtreeAddressKey))
                {
                    for (var i = 0; i < activeCompilationRootKeys.Count; i++)
                    {
                        RegisterDependentAddress(subtreeAddressKey!, activeCompilationRootKeys[i]);
                    }
                }

                for (var i = frame.Element.Children.Count - 1; i >= 0; i--)
                {
                    traversalStack.Push((frame.Element.Children[i], 0, false));
                }
            }
        }
        finally
        {
            activeCompilationRootKeys.Clear();
            traversalStack.Clear();
        }
    }

    private Dictionary<SvgElement, CompilationRootKeySet>? BuildCompilationRootLookup(SvgElementAddressKeyCache addressKeyCache)
    {
        Dictionary<SvgElement, CompilationRootKeySet>? compilationRootsByElement = null;
        var traversalStack = _runtimePayloadTraversalStackInUse
            ? new Stack<SvgSceneNode>()
            : _runtimePayloadTraversalStack;
        var wasTraversalStackInUse = _runtimePayloadTraversalStackInUse;
        _runtimePayloadTraversalStackInUse = true;
        traversalStack.Clear();
        traversalStack.Push(Root);

        try
        {
            while (traversalStack.Count > 0)
            {
                var node = traversalStack.Pop();
                if (node.IsCompilationRootBoundary &&
                    !string.IsNullOrWhiteSpace(node.CompilationRootKey) &&
                    node.Element is not null)
                {
                    if (node.Element.Children.Count == 0)
                    {
                        var elementAddressKey = node.ElementAddressKey ?? addressKeyCache.GetOrCreate(node.Element);
                        if (!string.IsNullOrWhiteSpace(elementAddressKey))
                        {
                            RegisterDependentAddress(elementAddressKey!, node.CompilationRootKey!);
                        }
                    }
                    else
                    {
                        var compilationRootKeys = default(CompilationRootKeySet);
                        var hasExistingKeys = compilationRootsByElement is not null &&
                                              compilationRootsByElement.TryGetValue(node.Element, out compilationRootKeys);
                        if (compilationRootKeys.Add(node.CompilationRootKey!))
                        {
                            compilationRootsByElement ??= new Dictionary<SvgElement, CompilationRootKeySet>(SvgElementReferenceComparer.Instance);
                            if (hasExistingKeys)
                            {
                                compilationRootsByElement[node.Element] = compilationRootKeys;
                            }
                            else
                            {
                                compilationRootsByElement.Add(node.Element, compilationRootKeys);
                            }
                        }
                    }
                }

                if (node.MaskNode is { } maskNode)
                {
                    traversalStack.Push(maskNode);
                }

                for (var i = node.Children.Count - 1; i >= 0; i--)
                {
                    traversalStack.Push(node.Children[i]);
                }
            }
        }
        finally
        {
            traversalStack.Clear();
            _runtimePayloadTraversalStackInUse = wasTraversalStackInUse;
        }

        return compilationRootsByElement;
    }

    private void RegisterNodeDependencies(
        SvgSceneNode node,
        List<string> activeCompilationRootKeys,
        SvgElementAddressKeyCache addressKeyCache,
        bool includeMarkerReferences,
        bool includeClipPathReferences)
    {
        var addedCompilationRootKey = false;
        if (node.IsCompilationRootBoundary && !string.IsNullOrWhiteSpace(node.CompilationRootKey))
        {
            activeCompilationRootKeys.Add(node.CompilationRootKey!);
            addedCompilationRootKey = true;
        }

        if (activeCompilationRootKeys.Count > 0)
        {
            if (!string.IsNullOrWhiteSpace(node.ElementAddressKey))
            {
                for (var i = 0; i < activeCompilationRootKeys.Count; i++)
                {
                    RegisterDependentAddress(node.ElementAddressKey!, activeCompilationRootKeys[i]);
                }
            }

            if (node.Element is not null &&
                SvgSceneCompiler.MayReferenceOtherElements(node.Element, includeMarkerReferences, includeClipPathReferences))
            {
                SvgSceneCompiler.VisitReferencedElements(
                    node.Element,
                    static (_, dependencyAddressKey, state) =>
                    {
                        for (var i = 0; i < state.ActiveCompilationRootKeys.Count; i++)
                        {
                            var compilationRootKey = state.ActiveCompilationRootKeys[i];
                            if (state.ResourcesByKey.TryGetValue(dependencyAddressKey, out var resource))
                            {
                                resource.AddDependentCompilationRoot(compilationRootKey);
                            }
                            else
                            {
                                state.SceneDocument.RegisterDependentAddress(dependencyAddressKey, compilationRootKey);
                            }
                        }
                    },
                    includeMarkerReferences,
                    includeClipPathReferences,
                    addressKeyCache.GetOrCreate,
                    (SceneDocument: this, ResourcesByKey: _resourcesByKey, ActiveCompilationRootKeys: activeCompilationRootKeys));
            }
        }

        if (node.MaskNode is { } maskNode)
        {
            RegisterNodeDependencies(maskNode, activeCompilationRootKeys, addressKeyCache, includeMarkerReferences, includeClipPathReferences);
        }

        for (var i = 0; i < node.Children.Count; i++)
        {
            RegisterNodeDependencies(node.Children[i], activeCompilationRootKeys, addressKeyCache, includeMarkerReferences, includeClipPathReferences);
        }

        if (addedCompilationRootKey)
        {
            activeCompilationRootKeys.RemoveAt(activeCompilationRootKeys.Count - 1);
        }
    }

    internal void ResolveRuntimePayloads(SvgElementAddressKeyCache addressKeyCache)
    {
        var gradientPaintCache = new SvgScenePaintingService.GradientPaintCache();
        var opacityPaintCache = new Dictionary<float, SKPaint>();
        var solidFillPaintCache = new Dictionary<SvgScenePaintingService.SolidFillPaintCacheKey, SKPaint>();
        ResolveRuntimePayloadTree(Root, refreshRetainedMetadata: false, addressKeyCache, gradientPaintCache, opacityPaintCache, solidFillPaintCache);
    }
}

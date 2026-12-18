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
    private readonly Dictionary<string, NodeAddressSet> _nodesByAddress = new(StringComparer.Ordinal);
    private readonly Dictionary<string, SvgSceneNode> _nodesById = new(StringComparer.Ordinal);
    private readonly Dictionary<string, SvgSceneNode> _compilationRootsByKey = new(StringComparer.Ordinal);
    private readonly Dictionary<string, CompilationRootKeySet> _compilationRootsByDependentAddress = new(StringComparer.Ordinal);
    private readonly Dictionary<string, SvgSceneResource> _resourcesByKey = new(StringComparer.Ordinal);
    private readonly Dictionary<string, SvgSceneResource> _resourcesById = new(StringComparer.Ordinal);
    private readonly Dictionary<string, List<SvgSceneResource>> _resourcesByAddress = new(StringComparer.Ordinal);
    private readonly HashSet<string> _resolvingMaskResourceKeys = new(StringComparer.Ordinal);
    private readonly List<SvgSceneResource> _resourceGraphActiveResources = new();
    private readonly Dictionary<string, HashSet<string>> _resourceGraphPendingDependencyKeys = new(StringComparer.Ordinal);
    private readonly Stack<(SvgElement Element, SvgSceneResource? ResourceToExit, bool IsExit)> _resourceGraphTraversalStack = new();
    private readonly List<string> _compilationRootSubtreeActiveKeys = new();
    private readonly Stack<(SvgElement Element, int AddedCompilationRootCount, bool IsExit)> _compilationRootSubtreeTraversalStack = new();
    private readonly List<string> _nodeDependencyActiveCompilationRootKeys = new();
    private readonly Stack<SvgElement> _elementTraversalStack = new();
    private readonly Stack<SvgSceneNode> _runtimePayloadTraversalStack = new();
    private readonly ReadOnlyDictionary<string, SvgSceneNode> _readOnlyNodesById;
    private readonly ReadOnlyDictionary<string, SvgSceneResource> _readOnlyResourcesById;
    private bool _runtimePayloadTraversalStackInUse;
    private bool _mayContainResourceElements = true;
    private bool _mayContainReferenceDependencies = true;
    private bool _mayContainMarkerReferenceDeclarations = true;
    private bool _mayContainClipPathDeclarations = true;
    private bool _mayContainMaskDeclarations = true;
    private bool _mayContainFilterDeclarations = true;
    private bool _useOnDemandSubtreeCompilationRoots;
    private int _addressableElementCount;

    internal SvgSceneDocument(
        SvgDocument? sourceDocument,
        SKRect cullRect,
        SKRect compilationViewport,
        SvgSceneNode root,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        bool? mayContainMarkerReferenceDeclarations = null)
    {
        SourceDocument = sourceDocument;
        CullRect = cullRect;
        CompilationViewport = compilationViewport;
        Root = root ?? throw new ArgumentNullException(nameof(root));
        AssetLoader = assetLoader ?? throw new ArgumentNullException(nameof(assetLoader));
        IgnoreAttributes = ignoreAttributes;
        _readOnlyNodesById = new ReadOnlyDictionary<string, SvgSceneNode>(_nodesById);
        _readOnlyResourcesById = new ReadOnlyDictionary<string, SvgSceneResource>(_resourcesById);
        RebuildIndexesAndDependencies(mayContainMarkerReferenceDeclarations);
    }

    public SvgDocument? SourceDocument { get; }

    public SKRect CullRect { get; }

    public SvgSceneNode Root { get; }

    public IReadOnlyDictionary<string, SvgSceneNode> NodesById => _readOnlyNodesById;

    public IReadOnlyDictionary<string, SvgSceneResource> ResourcesById => _readOnlyResourcesById;

    public long Revision { get; private set; }

    internal SKRect CompilationViewport { get; }

    internal ISvgAssetLoader AssetLoader { get; }

    internal DrawAttributes IgnoreAttributes { get; }

    public IEnumerable<SvgSceneNode> Traverse()
    {
        return Traverse(Root);
    }

    public bool TryGetNodes(string addressKey, out IReadOnlyList<SvgSceneNode> nodes)
    {
        if (_nodesByAddress.TryGetValue(addressKey, out var sceneNodes))
        {
            nodes = sceneNodes;
            return true;
        }

        nodes = Array.Empty<SvgSceneNode>();
        return false;
    }

    public bool TryGetNode(string addressKey, out SvgSceneNode? node)
    {
        if (_nodesByAddress.TryGetValue(addressKey, out var sceneNodes) &&
            sceneNodes.Count > 0)
        {
            node = sceneNodes[0];
            return true;
        }

        node = null;
        return false;
    }

    public bool TryGetNode(SvgElement element, out SvgSceneNode? node)
    {
        if (element is null)
        {
            throw new ArgumentNullException(nameof(element));
        }

        return TryGetNode(SvgSceneCompiler.TryGetElementAddressKey(element) ?? string.Empty, out node);
    }

    public bool TryGetNodeById(string id, out SvgSceneNode? node)
    {
        if (_nodesById.TryGetValue(id, out node))
        {
            return true;
        }

        node = null;
        return false;
    }

    public bool TryGetResourceById(string id, out SvgSceneResource? resource)
    {
        if (_resourcesById.TryGetValue(id, out resource))
        {
            return true;
        }

        resource = null;
        return false;
    }

    public bool TryGetResource(string addressKey, out SvgSceneResource? resource)
    {
        if (_resourcesByKey.TryGetValue(addressKey, out resource))
        {
            return true;
        }

        resource = null;
        return false;
    }

    public bool TryGetElement(string addressKey, out SvgElement? element)
    {
        return TryResolveElement(addressKey, out element);
    }

    public bool TryGetElementById(string id, out SvgElement? element)
    {
        element = null;
        if (SourceDocument is null || string.IsNullOrWhiteSpace(id))
        {
            return false;
        }

        element = SourceDocument.GetElementById(id);
        return element is not null;
    }

    public int MarkDirty(string addressKey, bool includeDescendants = false)
    {
        if (!_nodesByAddress.TryGetValue(addressKey, out var nodes))
        {
            return 0;
        }

        for (var i = 0; i < nodes.Count; i++)
        {
            if (includeDescendants)
            {
                nodes[i].MarkSubtreeDirty();
            }
            else
            {
                nodes[i].MarkDirty();
            }
        }

        Revision++;
        return nodes.Count;
    }

    public SvgSceneMutationResult ApplyMutation(SvgElement element, IReadOnlyCollection<string>? changedAttributes = null)
    {
        if (element is null)
        {
            throw new ArgumentNullException(nameof(element));
        }

        return SvgSceneCompiler.ApplyMutation(this, element, changedAttributes);
    }

    public SvgSceneMutationResult ApplyMutation(string addressKey, IReadOnlyCollection<string>? changedAttributes = null)
    {
        return TryResolveElement(addressKey, out var element) && element is not null
            ? ApplyMutation(element, changedAttributes)
            : new SvgSceneMutationResult(false, 0, 0);
    }

    public SvgSceneMutationResult ApplyMutationById(string id, IReadOnlyCollection<string>? changedAttributes = null)
    {
        return TryGetElementById(id, out var element) && element is not null
            ? ApplyMutation(element, changedAttributes)
            : new SvgSceneMutationResult(false, 0, 0);
    }

    public void ClearDirty()
    {
        Root.ClearDirty();
    }

    public IEnumerable<SvgSceneNode> HitTest(SKPoint point)
    {
        return SvgSceneHitTestService.HitTest(this, point);
    }

    public IEnumerable<SvgSceneNode> HitTest(SKRect rect)
    {
        return SvgSceneHitTestService.HitTest(this, rect);
    }

    public SvgSceneNode? HitTestTopmostNode(SKPoint point)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene hit testing");
        return SvgSceneHitTestService.HitTestTopmostNode(this, point);
    }

    public SKPicture? CreateModel()
    {
        using var processingScope = SvgProcessingLimits.Enter("scene model creation");
        return SvgSceneRenderer.Render(this);
    }

    public SKPicture? CreateNodeModel(SvgSceneNode node, SKRect? clip = null)
    {
        if (node is null)
        {
            throw new ArgumentNullException(nameof(node));
        }

        using var processingScope = SvgProcessingLimits.Enter("scene model creation");
        return SvgSceneRenderer.RenderNodePicture(this, node, clip);
    }

    internal bool TryGetCompilationRoot(string compilationRootKey, out SvgSceneNode? node)
    {
        if (_compilationRootsByKey.TryGetValue(compilationRootKey, out node))
        {
            return true;
        }

        node = null;
        return false;
    }

    internal bool TryEnterMaskResolution(string resourceKey)
    {
        if (string.IsNullOrWhiteSpace(resourceKey))
        {
            return false;
        }

        return _resolvingMaskResourceKeys.Add(resourceKey);
    }

    internal void ExitMaskResolution(string resourceKey)
    {
        if (!string.IsNullOrWhiteSpace(resourceKey))
        {
            _resolvingMaskResourceKeys.Remove(resourceKey);
        }
    }

    internal bool TryResolveElement(string addressKey, out SvgElement? element)
    {
        element = null;
        if (SourceDocument is null || string.IsNullOrWhiteSpace(addressKey))
        {
            return false;
        }

        var current = (SvgElement)SourceDocument;
        var index = 0;

        while (index < addressKey.Length)
        {
            var childIndex = 0;
            var hasDigit = false;
            while (index < addressKey.Length && addressKey[index] != '/')
            {
                var digit = addressKey[index] - '0';
                if ((uint)digit > 9)
                {
                    return false;
                }

                hasDigit = true;
                if (childIndex > (int.MaxValue - digit) / 10)
                {
                    return false;
                }

                childIndex = (childIndex * 10) + digit;
                index++;
            }

            if (!hasDigit || childIndex < 0 || childIndex >= current.Children.Count)
            {
                return false;
            }

            current = current.Children[childIndex];

            if (index < addressKey.Length)
            {
                index++;
                if (index >= addressKey.Length)
                {
                    return false;
                }
            }
        }

        element = current;
        return true;
    }

    internal IReadOnlyList<SvgSceneResource> GetResourcesForAddress(string addressKey)
    {
        return _resourcesByAddress.TryGetValue(addressKey, out var resources)
            ? resources
            : Array.Empty<SvgSceneResource>();
    }

    internal IReadOnlyCollection<string> GetCompilationRootsForMutation(string addressKey)
    {
        if (string.IsNullOrWhiteSpace(addressKey))
        {
            return Array.Empty<string>();
        }

        var hasDirectCompilationRoots = _compilationRootsByDependentAddress.TryGetValue(addressKey, out var directCompilationRoots);
        var onDemandCompilationRoots = default(CompilationRootKeySet);
        var hasOnDemandCompilationRoots = _useOnDemandSubtreeCompilationRoots &&
                                          TryGetOnDemandSubtreeCompilationRoots(addressKey, out onDemandCompilationRoots);
        var hasResources = _resourcesByAddress.TryGetValue(addressKey, out var resources);
        if (!hasResources)
        {
            if (hasDirectCompilationRoots && !hasOnDemandCompilationRoots)
            {
                return directCompilationRoots;
            }

            if (hasOnDemandCompilationRoots && !hasDirectCompilationRoots)
            {
                return onDemandCompilationRoots;
            }
        }

        HashSet<string>? results = null;

        if (hasDirectCompilationRoots)
        {
            results = new HashSet<string>(directCompilationRoots, StringComparer.Ordinal);
        }

        if (hasOnDemandCompilationRoots)
        {
            results ??= new HashSet<string>(StringComparer.Ordinal);
            for (var i = 0; i < onDemandCompilationRoots.Count; i++)
            {
                results.Add(onDemandCompilationRoots[i]);
            }
        }

        if (hasResources)
        {
            var visitedResources = new HashSet<string>(StringComparer.Ordinal);
            for (var i = 0; i < resources!.Count; i++)
            {
                results ??= new HashSet<string>(StringComparer.Ordinal);
                CollectResourceDependents(resources[i], results, visitedResources);
            }
        }

        return results is null ? Array.Empty<string>() : results;
    }

    internal void RebuildIndexesAndDependencies()
    {
        RebuildIndexesAndDependencies(knownMarkerReferenceDeclarations: null);
    }

    private void RebuildIndexesAndDependencies(bool? knownMarkerReferenceDeclarations)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene dependency indexing");
        var addressKeyCache = new SvgElementAddressKeyCache();
        var (hasResourceElements, hasReferenceDependencies, hasMarkerReferenceDeclarations, hasClipPathDeclarations, hasMaskDeclarations, hasFilterDeclarations, addressableElementCount, elementIdCount) =
            AnalyzeDependencyRequirements(knownMarkerReferenceDeclarations);
        _mayContainResourceElements = hasResourceElements;
        _mayContainReferenceDependencies = hasReferenceDependencies;
        _mayContainMarkerReferenceDeclarations = hasMarkerReferenceDeclarations;
        _mayContainClipPathDeclarations = hasClipPathDeclarations;
        _mayContainMaskDeclarations = hasMaskDeclarations;
        _mayContainFilterDeclarations = hasFilterDeclarations;
        _addressableElementCount = addressableElementCount;
        ClearIndexesAndDependencies();
        EnsureIndexCapacity(addressableElementCount, elementIdCount);
        ReindexNodes();
        if (hasResourceElements)
        {
            RebuildResourceGraph(addressKeyCache, hasMarkerReferenceDeclarations, hasClipPathDeclarations);
        }

        var canUseNodeSubtreeRegistration = !hasReferenceDependencies &&
                                            addressableElementCount > 0 &&
                                            _nodesByAddress.Count >= addressableElementCount;
        RegisterNodeDependencies(
            addressKeyCache,
            hasReferenceDependencies,
            hasMarkerReferenceDeclarations,
            hasClipPathDeclarations,
            canUseNodeSubtreeRegistration);
        ResolveRuntimePayloads(addressKeyCache);
        Revision++;
    }

    internal void ClearIndexesAndDependencies()
    {
        _nodesByAddress.Clear();
        _nodesById.Clear();
        _compilationRootsByKey.Clear();
        _compilationRootsByDependentAddress.Clear();
        _resourcesByKey.Clear();
        _resourcesById.Clear();
        _resourcesByAddress.Clear();
        _useOnDemandSubtreeCompilationRoots = false;
    }

    private void EnsureIndexCapacity(int addressableElementCount, int elementIdCount)
    {
#if NET6_0_OR_GREATER
        if (addressableElementCount > 0)
        {
            _nodesByAddress.EnsureCapacity(addressableElementCount);
            _compilationRootsByKey.EnsureCapacity(addressableElementCount);
            _compilationRootsByDependentAddress.EnsureCapacity(addressableElementCount);
        }

        if (elementIdCount > 0)
        {
            _nodesById.EnsureCapacity(elementIdCount);
        }
#endif
    }

    internal void ReindexNodes()
    {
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
                if (!string.IsNullOrWhiteSpace(node.ElementAddressKey))
                {
                    RegisterNodeAddress(node.ElementAddressKey!, node);
                }

                if (!string.IsNullOrWhiteSpace(node.ElementId) && !_nodesById.ContainsKey(node.ElementId!))
                {
                    _nodesById.Add(node.ElementId!, node);
                }

                if (node.IsCompilationRootBoundary && !string.IsNullOrWhiteSpace(node.CompilationRootKey))
                {
                    _compilationRootsByKey[node.CompilationRootKey!] = node;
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
    }

    internal void RebuildResourceGraph(SvgElementAddressKeyCache addressKeyCache)
    {
        if (!_mayContainResourceElements)
        {
            return;
        }

        RebuildResourceGraph(
            addressKeyCache,
            _mayContainMarkerReferenceDeclarations,
            _mayContainClipPathDeclarations);
    }
}

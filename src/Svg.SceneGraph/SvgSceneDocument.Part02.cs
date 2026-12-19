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

    internal void ResolveRuntimePayloadTree(
        SvgSceneNode? root,
        bool refreshRetainedMetadata = false,
        SvgElementAddressKeyCache? addressKeyCache = null,
        SvgScenePaintingService.GradientPaintCache? gradientPaintCache = null,
        Dictionary<float, SKPaint>? opacityPaintCache = null,
        Dictionary<SvgScenePaintingService.SolidFillPaintCacheKey, SKPaint>? solidFillPaintCache = null)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene resource resolution");
        if (root is null)
        {
            return;
        }

        gradientPaintCache ??= new SvgScenePaintingService.GradientPaintCache();
        opacityPaintCache ??= new Dictionary<float, SKPaint>();
        solidFillPaintCache ??= new Dictionary<SvgScenePaintingService.SolidFillPaintCacheKey, SKPaint>();

        var useDocumentFeatureHints = ReferenceEquals(root, Root);
        var mayContainClipPathDeclarations = useDocumentFeatureHints
            ? _mayContainClipPathDeclarations
            : true;
        var mayContainMaskDeclarations = useDocumentFeatureHints
            ? _mayContainMaskDeclarations
            : true;
        var mayContainFilterDeclarations = useDocumentFeatureHints
            ? _mayContainFilterDeclarations
            : true;

        var traversalStack = _runtimePayloadTraversalStackInUse
            ? new Stack<SvgSceneNode>()
            : _runtimePayloadTraversalStack;
        var wasTraversalStackInUse = _runtimePayloadTraversalStackInUse;
        _runtimePayloadTraversalStackInUse = true;
        traversalStack.Clear();
        traversalStack.Push(root);

        try
        {
            while (traversalStack.Count > 0)
            {
                var node = traversalStack.Pop();
                ResolveRuntimePayload(
                    node,
                    refreshRetainedMetadata,
                    addressKeyCache,
                    gradientPaintCache,
                    opacityPaintCache,
                    solidFillPaintCache,
                    mayContainClipPathDeclarations,
                    mayContainMaskDeclarations,
                    mayContainFilterDeclarations);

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

    private void ResolveRuntimePayload(
        SvgSceneNode node,
        bool refreshRetainedMetadata,
        SvgElementAddressKeyCache? addressKeyCache,
        SvgScenePaintingService.GradientPaintCache gradientPaintCache,
        Dictionary<float, SKPaint> opacityPaintCache,
        Dictionary<SvgScenePaintingService.SolidFillPaintCacheKey, SKPaint> solidFillPaintCache,
        bool mayContainClipPathDeclarations,
        bool mayContainMaskDeclarations,
        bool mayContainFilterDeclarations)
    {
        if (!node.IsRenderable || node.Element is not SvgElement element)
        {
            return;
        }

        Func<SvgElement?, string?>? getElementAddressKey = null;
        if (refreshRetainedMetadata)
        {
            SvgSceneCompiler.AssignRetainedVisualState(node, element);
            if (addressKeyCache is not null)
            {
                getElementAddressKey = addressKeyCache.GetOrCreate;
            }
        }

        if (node.Kind == SvgSceneNodeKind.Marker)
        {
            node.IsVisible = true;
            node.IsDisplayNone = false;
        }

        if (refreshRetainedMetadata)
        {
            SvgSceneCompiler.AssignRetainedResourceKeys(node, element, getElementAddressKey);
        }

        var opacityValue = IgnoreAttributes.Has(DrawAttributes.Opacity)
            ? 1f
            : SvgScenePaintingService.AdjustSvgOpacity(element.Opacity);
        node.OpacityValue = opacityValue;
        node.Opacity = IgnoreAttributes.Has(DrawAttributes.Opacity)
            ? null
            : GetCachedOpacityPaint(opacityValue, opacityPaintCache);

        node.SetMask(null);
        node.MaskPaint = null;
        node.MaskDstIn = null;

        if (mayContainMaskDeclarations &&
            !IgnoreAttributes.Has(DrawAttributes.Mask))
        {
            if (ResolveMaskPayload(node) is { } maskPayload)
            {
                node.SetMask(maskPayload.MaskNode);
                node.MaskPaint = maskPayload.MaskPaint;
                node.MaskDstIn = maskPayload.MaskDstIn;
            }
        }

        if (IgnoreAttributes.Has(DrawAttributes.ClipPath) ||
            !mayContainClipPathDeclarations)
        {
            node.ClipPath = null;
        }
        else
        {
            var clipPath = ResolveClipPath(node);
            node.ClipPath = clipPath is not null || !mayContainClipPathDeclarations
                ? clipPath
                : SvgSceneClipCompiler.CompileBasicShapeClipPath(element, node.GeometryBounds, CompilationViewport);
        }

        if (element is SvgVisualElement visualElement)
        {
            var hasOwnPaintPayload = HasOwnPaintPayload(node);
            var resolveFillPayload = hasOwnPaintPayload && RequiresResolvedFillPayload(node);
            var canUseRetainedPaintHitTestFlags = CanUseRetainedPaintHitTestFlags(node);
            var hasFillPayload = canUseRetainedPaintHitTestFlags
                ? node.SupportsFillHitTest
                : SvgScenePaintingService.IsValidFill(visualElement);
            var hasStrokePayload = canUseRetainedPaintHitTestFlags
                ? node.SupportsStrokeHitTest
                : SvgScenePaintingService.IsValidStroke(visualElement, node.GeometryBounds);
            node.Fill = resolveFillPayload && hasFillPayload
                ? GetFillPayload(node, visualElement, gradientPaintCache, solidFillPaintCache)
                : null;
            node.Stroke = hasOwnPaintPayload && hasStrokePayload
                ? GetStrokePayload(node, visualElement, gradientPaintCache)
                : null;
            node.StrokeWidth = hasOwnPaintPayload ? node.Stroke?.StrokeWidth ?? 0f : 0f;
            node.IsStrokeNonScaling = hasOwnPaintPayload && visualElement.VectorEffect == SvgVectorEffect.NonScalingStroke;
            node.Filter = null;
            node.FilterClip = null;
            node.FilterUsesGlobalLayer = false;
            node.FilterGlobalClip = null;
            node.SuppressSubtreeRendering = false;

            if (mayContainFilterDeclarations &&
                !IgnoreAttributes.Has(DrawAttributes.Filter))
            {
                if (ResolveFilterPayload(node) is { } filterPayload)
                {
                    if (filterPayload.IsValid)
                    {
                        node.Filter = filterPayload.FilterPaint;
                        node.FilterClip = filterPayload.FilterClip;
                        node.FilterUsesGlobalLayer = filterPayload.UsesGlobalLayer;
                        node.FilterGlobalClip = filterPayload.GlobalClip;
                    }
                    else
                    {
                        node.SuppressSubtreeRendering = true;
                    }
                }
            }
        }
    }

    private static SKPaint? GetCachedOpacityPaint(float opacityValue, Dictionary<float, SKPaint> opacityPaintCache)
    {
        if (opacityValue >= 1f)
        {
            return null;
        }

        if (!opacityPaintCache.TryGetValue(opacityValue, out var paint))
        {
            paint = SvgScenePaintingService.GetOpacityPaint(opacityValue)!;
            opacityPaintCache[opacityValue] = paint;
        }

        return paint;
    }

    private static SKPaint? GetCachedFillPaint(
        SvgVisualElement visualElement,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgScenePaintingService.GradientPaintCache gradientPaintCache,
        Dictionary<SvgScenePaintingService.SolidFillPaintCacheKey, SKPaint> solidFillPaintCache)
    {
        if (SvgScenePaintingService.TryCreateSolidFillPaintCacheKey(visualElement, ignoreAttributes, out var key))
        {
            if (!solidFillPaintCache.TryGetValue(key, out var paint))
            {
                paint = SvgScenePaintingService.CreateSolidFillPaint(key);
                solidFillPaintCache[key] = paint;
            }

            return paint;
        }

        return SvgScenePaintingService.GetFillPaint(
            visualElement,
            geometryBounds,
            assetLoader,
            ignoreAttributes,
            gradientPaintCache: gradientPaintCache);
    }

    private SKPaint? GetFillPayload(
        SvgSceneNode node,
        SvgVisualElement visualElement,
        SvgScenePaintingService.GradientPaintCache gradientPaintCache,
        Dictionary<SvgScenePaintingService.SolidFillPaintCacheKey, SKPaint> solidFillPaintCache)
    {
        return node.LocalFill ??
               GetCachedFillPaint(visualElement, node.GeometryBounds, AssetLoader, IgnoreAttributes, gradientPaintCache, solidFillPaintCache);
    }

    private SKPaint? GetStrokePayload(
        SvgSceneNode node,
        SvgVisualElement visualElement,
        SvgScenePaintingService.GradientPaintCache gradientPaintCache)
    {
        return node.LocalStroke ??
               SvgScenePaintingService.GetStrokePaint(
                   visualElement,
                   node.GeometryBounds,
                   AssetLoader,
                   IgnoreAttributes,
                   geometryPath: node.HitTestPath,
                   gradientPaintCache: gradientPaintCache);
    }

    private static bool HasOwnPaintPayload(SvgSceneNode node)
    {
        return node.HasLocalVisuals ||
               node.HitTestPath is not null ||
               node.SupportsFillHitTest ||
               node.SupportsStrokeHitTest;
    }

    private static bool RequiresResolvedFillPayload(SvgSceneNode node)
    {
        return node.Kind != SvgSceneNodeKind.Text ||
               node.HitTestPath is not null;
    }

    private static bool CanUseRetainedPaintHitTestFlags(SvgSceneNode node)
    {
        return node.Kind is SvgSceneNodeKind.Path or SvgSceneNodeKind.Shape or SvgSceneNodeKind.Text;
    }

    private ClipPath? ResolveClipPath(SvgSceneNode node)
    {
        if (IgnoreAttributes.Has(DrawAttributes.ClipPath) || string.IsNullOrWhiteSpace(node.ClipResourceKey))
        {
            return null;
        }

        return _resourcesByKey.TryGetValue(node.ClipResourceKey!, out var resource)
            ? resource.ResolveClipPayload(this, node)?.ClipPath
            : null;
    }

    private SvgSceneMaskPayload? ResolveMaskPayload(SvgSceneNode node)
    {
        if (string.IsNullOrWhiteSpace(node.MaskResourceKey))
        {
            return null;
        }

        return _resourcesByKey.TryGetValue(node.MaskResourceKey!, out var resource)
            ? resource.ResolveMaskPayload(this, node)
            : null;
    }

    private SvgSceneFilterPayload? ResolveFilterPayload(SvgSceneNode node)
    {
        if (string.IsNullOrWhiteSpace(node.FilterResourceKey))
        {
            return ResolveUntrackedFilterPayload(node);
        }

        return _resourcesByKey.TryGetValue(node.FilterResourceKey!, out var resource)
            ? resource.ResolveFilterPayload(this, node)
            : ResolveUntrackedFilterPayload(node);
    }

    private SvgSceneFilterPayload? ResolveUntrackedFilterPayload(SvgSceneNode node)
    {
        if (node.Element is not SvgVisualElement visualElement ||
            !SvgSceneFilterContext.HasFilterDeclaration(visualElement))
        {
            return null;
        }

        var filterContext = new SvgSceneFilterContext(
            this,
            visualElement,
            node.GeometryBounds,
            CompilationViewport,
            new SvgSceneFilterSource(this, node),
            AssetLoader,
            references: null,
            targetTransform: node.TotalTransform,
            initialReferenceUri: node.Element.OwnerDocument?.BaseUri);

        if (filterContext.FilterPaint is { } filterPaint)
        {
            return new SvgSceneFilterPayload(
                filterPaint,
                filterContext.FilterClip,
                isValid: true,
                filterContext.UsesGlobalLayer,
                filterContext.GlobalClip);
        }

        return filterContext.IsValid
            ? null
            : SvgSceneFilterPayload.Invalid(filterContext.FilterClip);
    }

    private void RegisterDependentAddress(string addressKey, string compilationRootKey)
    {
        var hasExistingKeys = _compilationRootsByDependentAddress.TryGetValue(addressKey, out var compilationRootKeys);
        if (compilationRootKeys.Add(compilationRootKey))
        {
            if (hasExistingKeys)
            {
                _compilationRootsByDependentAddress[addressKey] = compilationRootKeys;
            }
            else
            {
                _compilationRootsByDependentAddress.Add(addressKey, compilationRootKeys);
            }
        }
    }

    private void RegisterNodeAddress(string addressKey, SvgSceneNode node)
    {
        var hasExistingNodes = _nodesByAddress.TryGetValue(addressKey, out var nodes);
        nodes.Add(node);
        if (hasExistingNodes)
        {
            _nodesByAddress[addressKey] = nodes;
        }
        else
        {
            _nodesByAddress.Add(addressKey, nodes);
        }
    }

    private void CollectResourceDependents(SvgSceneResource resource, HashSet<string> results, HashSet<string> visitedResources)
    {
        var pending = new Stack<SvgSceneResource>();
        pending.Push(resource);
        while (pending.Count > 0)
        {
            var current = pending.Pop();
            if (!visitedResources.Add(current.Key))
            {
                continue;
            }

            foreach (var compilationRootKey in current.DependentCompilationRoots)
            {
                results.Add(compilationRootKey);
            }

            foreach (var reverseDependencyKey in current.ReverseDependencyKeys)
            {
                if (_resourcesByKey.TryGetValue(reverseDependencyKey, out var reverseDependency))
                {
                    pending.Push(reverseDependency);
                }
            }
        }
    }

    private static IEnumerable<SvgSceneNode> Traverse(SvgSceneNode root)
    {
        var stack = new Stack<SvgSceneNode>();
        stack.Push(root);

        while (stack.Count > 0)
        {
            var current = stack.Pop();
            yield return current;

            if (current.MaskNode is { } maskNode)
            {
                stack.Push(maskNode);
            }

            for (var i = current.Children.Count - 1; i >= 0; i--)
            {
                stack.Push(current.Children[i]);
            }
        }
    }

    private sealed class SvgElementReferenceComparer : IEqualityComparer<SvgElement>
    {
        public static readonly SvgElementReferenceComparer Instance = new();

        public bool Equals(SvgElement? x, SvgElement? y)
        {
            return ReferenceEquals(x, y);
        }

        public int GetHashCode(SvgElement obj)
        {
            return RuntimeHelpers.GetHashCode(obj);
        }
    }

    private struct NodeAddressSet : IReadOnlyList<SvgSceneNode>
    {
        private SvgSceneNode? _first;
        private SvgSceneNode? _second;
        private SvgSceneNode[]? _additional;
        private int _additionalCount;

        public readonly int Count =>
            (_first is null ? 0 : 1) +
            (_second is null ? 0 : 1) +
            _additionalCount;

        public readonly SvgSceneNode this[int index]
        {
            get
            {
                if (index == 0 && _first is not null)
                {
                    return _first;
                }

                if (index == 1 && _second is not null)
                {
                    return _second;
                }

                var additionalIndex = index - 2;
                if (_additional is not null &&
                    additionalIndex >= 0 &&
                    additionalIndex < _additionalCount)
                {
                    return _additional[additionalIndex];
                }

                throw new ArgumentOutOfRangeException(nameof(index));
            }
        }

        public void Add(SvgSceneNode node)
        {
            if (_first is null)
            {
                _first = node;
                return;
            }

            if (_second is null)
            {
                _second = node;
                return;
            }

            if (_additional is null)
            {
                _additional = new SvgSceneNode[4];
            }
            else if (_additionalCount >= _additional.Length)
            {
                Array.Resize(ref _additional, _additional.Length * 2);
            }

            _additional[_additionalCount++] = node;
        }

        public readonly IEnumerator<SvgSceneNode> GetEnumerator()
        {
            if (_first is not null)
            {
                yield return _first;
            }

            if (_second is not null)
            {
                yield return _second;
            }

            if (_additional is not null)
            {
                for (var i = 0; i < _additionalCount; i++)
                {
                    yield return _additional[i];
                }
            }
        }

        readonly IEnumerator IEnumerable.GetEnumerator() => GetEnumerator();
    }
}

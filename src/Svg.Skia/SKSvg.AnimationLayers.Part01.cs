using System;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg;
using Svg.Model;

namespace Svg.Skia;

public partial class SKSvg
{

    private static bool TryCollectAnimationLayerRootInfos(
        SvgSceneDocument sceneDocument,
        IReadOnlyList<string> animatedTargetKeys,
        out List<AnimationLayerRootInfo> rootInfos,
        out SKRect cullRect)
    {
        rootInfos = new List<AnimationLayerRootInfo>();
        cullRect = sceneDocument.CullRect;
        if (cullRect.IsEmpty)
        {
            cullRect = sceneDocument.Root.TransformedBounds;
        }

        if (cullRect.IsEmpty)
        {
            return false;
        }

        var impactedCompilationRoots = new HashSet<string>(StringComparer.Ordinal);
        for (var i = 0; i < animatedTargetKeys.Count; i++)
        {
            foreach (var compilationRootKey in sceneDocument.GetCompilationRootsForMutation(animatedTargetKeys[i]))
            {
                if (!string.IsNullOrWhiteSpace(compilationRootKey))
                {
                    impactedCompilationRoots.Add(compilationRootKey);
                }
            }
        }

        var selectedCompilationRoots = PruneCompilationRoots(sceneDocument, impactedCompilationRoots);
        if (selectedCompilationRoots.Count == 0)
        {
            return false;
        }

        var orderLookup = new Dictionary<string, int>(selectedCompilationRoots.Count, StringComparer.Ordinal);
        var selectedRootKeys = new HashSet<string>(selectedCompilationRoots, StringComparer.Ordinal);
        var order = 0;
        PopulateCompilationRootOrder(sceneDocument.Root, selectedRootKeys, orderLookup, ref order);

        for (var i = 0; i < selectedCompilationRoots.Count; i++)
        {
            var compilationRootKey = selectedCompilationRoots[i];
            if (!sceneDocument.TryGetCompilationRoot(compilationRootKey, out var node) ||
                node is null ||
                !orderLookup.TryGetValue(compilationRootKey, out var nodeOrder))
            {
                return false;
            }

            rootInfos.Add(new AnimationLayerRootInfo(compilationRootKey, node, nodeOrder));
        }

        rootInfos.Sort(static (left, right) => left.Order.CompareTo(right.Order));
        return rootInfos.Count > 0;
    }

    private static List<string> PruneCompilationRoots(
        SvgSceneDocument sceneDocument,
        IReadOnlyCollection<string> compilationRootKeys)
    {
        var nodes = new List<SvgSceneNode>(compilationRootKeys.Count);
        foreach (var compilationRootKey in compilationRootKeys)
        {
            if (sceneDocument.TryGetCompilationRoot(compilationRootKey, out var node) && node is not null)
            {
                nodes.Add(node);
            }
        }

        // Depths are computed once per node (#605): the comparator used to walk to the root on every call.
        // The stable index keeps equal-depth roots in their original order, like the former sort's inputs.
        var depthOrder = new (int Depth, int Index, SvgSceneNode Node)[nodes.Count];
        for (var i = 0; i < nodes.Count; i++)
        {
            depthOrder[i] = (GetDepth(nodes[i]), i, nodes[i]);
        }

        Array.Sort(depthOrder, static (left, right) =>
        {
            var byDepth = left.Depth.CompareTo(right.Depth);
            return byDepth != 0 ? byDepth : left.Index.CompareTo(right.Index);
        });

        for (var i = 0; i < depthOrder.Length; i++)
        {
            nodes[i] = depthOrder[i].Node;
        }

        var result = new List<string>(nodes.Count);
        var selected = new HashSet<string>(StringComparer.Ordinal);
        for (var i = 0; i < nodes.Count; i++)
        {
            var node = nodes[i];
            var skip = false;
            for (var current = node.Parent; current is not null; current = current.Parent)
            {
                if (current.IsCompilationRootBoundary &&
                    !string.IsNullOrWhiteSpace(current.CompilationRootKey) &&
                    selected.Contains(current.CompilationRootKey!))
                {
                    skip = true;
                    break;
                }
            }

            if (skip ||
                string.IsNullOrWhiteSpace(node.CompilationRootKey) ||
                !selected.Add(node.CompilationRootKey!))
            {
                continue;
            }

            result.Add(node.CompilationRootKey!);
        }

        return result;
    }

    private static void PopulateCompilationRootOrder(
        SvgSceneNode node,
        HashSet<string> selectedCompilationRoots,
        Dictionary<string, int> orderLookup,
        ref int order)
    {
        if (node.IsCompilationRootBoundary &&
            !string.IsNullOrWhiteSpace(node.CompilationRootKey) &&
            selectedCompilationRoots.Contains(node.CompilationRootKey!) &&
            !orderLookup.ContainsKey(node.CompilationRootKey!))
        {
            orderLookup.Add(node.CompilationRootKey!, order++);
        }

        for (var i = 0; i < node.Children.Count; i++)
        {
            PopulateCompilationRootOrder(node.Children[i], selectedCompilationRoots, orderLookup, ref order);
        }

        if (node.MaskNode is { } maskNode)
        {
            PopulateCompilationRootOrder(maskNode, selectedCompilationRoots, orderLookup, ref order);
        }
    }

    private static int GetDepth(SvgSceneNode node)
    {
        var depth = 0;
        for (var current = node.Parent; current is not null; current = current.Parent)
        {
            depth++;
        }

        return depth;
    }

    private static bool IsInheritedAnimationAttribute(string attributeName)
    {
        return SvgAnimationInvalidation.AffectsDescendantSubtree(attributeName);
    }

    private static bool IsSameOrDescendantAddress(string? candidateAddressKey, string ancestorAddressKey)
    {
        if (string.IsNullOrWhiteSpace(candidateAddressKey) || string.IsNullOrWhiteSpace(ancestorAddressKey))
        {
            return false;
        }

        if (string.Equals(candidateAddressKey, ancestorAddressKey, StringComparison.Ordinal))
        {
            return true;
        }

        return candidateAddressKey!.StartsWith(ancestorAddressKey + "/", StringComparison.Ordinal);
    }

    private static bool TryGetAddressKey(string targetAttributeKey, out string addressKey)
    {
        var separatorIndex = targetAttributeKey.IndexOf('|');
        if (separatorIndex < 0)
        {
            addressKey = targetAttributeKey;
            return !string.IsNullOrWhiteSpace(addressKey);
        }

        addressKey = targetAttributeKey.Substring(0, separatorIndex);
        return !string.IsNullOrWhiteSpace(addressKey);
    }

    private static bool AreRectsEqual(SKRect left, SKRect right)
    {
        return left.Left == right.Left &&
               left.Top == right.Top &&
               left.Right == right.Right &&
               left.Bottom == right.Bottom;
    }

    private static SKPicture RecordStaticLayerModel(
        SvgSceneDocument sceneDocument,
        IReadOnlyList<AnimationLayerRootInfo> rootInfos,
        SKRect cullRect,
        DrawAttributes ignoreAttributes)
    {
        var cutRoots = new HashSet<SvgSceneNode>();
        for (var i = 0; i < rootInfos.Count; i++)
        {
            cutRoots.Add(rootInfos[i].RootNode);
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        _ = RenderStaticNodeToCanvas(sceneDocument.Root, canvas, cutRoots, ignoreAttributes);
        return recorder.EndRecording();
    }

    private static SKPicture RecordDynamicLayerModel(RetainedAnimationLayerEntry[] layerEntries, SKRect cullRect)
    {
        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);

        for (var i = 0; i < layerEntries.Length; i++)
        {
            if (layerEntries[i].Model is { } layerModel)
            {
                if (CanDrawModelInCull(layerModel, cullRect))
                {
                    canvas.DrawPicture(layerModel);
                }
            }
        }

        return recorder.EndRecording();
    }

    private static SKPicture ComposeAnimationLayerModel(SKPicture? staticLayerModel, SKPicture? dynamicLayerModel, SKRect cullRect)
    {
        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);

        if (staticLayerModel is { })
        {
            if (CanDrawModelInCull(staticLayerModel, cullRect))
            {
                canvas.DrawPicture(staticLayerModel);
            }
        }

        if (dynamicLayerModel is { })
        {
            if (CanDrawModelInCull(dynamicLayerModel, cullRect))
            {
                canvas.DrawPicture(dynamicLayerModel);
            }
        }

        return recorder.EndRecording();
    }

    private static SKPicture? RecordOverlayNodeModel(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        DrawAttributes ignoreAttributes)
    {
        var bounds = SvgSceneNodeBoundsService.GetRenderablePaintBounds(node);
        if (bounds.IsEmpty || bounds.Width <= 0f || bounds.Height <= 0f)
        {
            return null;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(bounds);

        if (!node.TotalTransform.IsIdentity)
        {
            canvas.SetMatrix(node.TotalTransform);
        }

        _ = SvgSceneRenderer.RenderNodeToCanvas(
            sceneDocument,
            node,
            canvas,
            ignoreAttributes,
            until: null,
            enableTransform: false);
        return recorder.EndRecording();
    }

    private static bool RenderStaticNodeToCanvas(
        SvgSceneNode node,
        SKCanvas canvas,
        HashSet<SvgSceneNode> cutRoots,
        DrawAttributes ignoreAttributes)
    {
        if (cutRoots.Contains(node))
        {
            return true;
        }

        if (!node.IsRenderable)
        {
            return true;
        }

        canvas.Save();

        var enableClip = !ignoreAttributes.Has(DrawAttributes.ClipPath);
        if (node.Overflow is { } overflow)
        {
            canvas.ClipRect(overflow, SKClipOperation.Intersect);
        }

        if (!node.Transform.IsIdentity)
        {
            canvas.SetMatrix(node.Transform);
        }

        if (node.Clip is { } clip)
        {
            canvas.ClipRect(clip, SKClipOperation.Intersect);
        }

        if (node.ClipPath is { } clipPath && enableClip)
        {
            canvas.ClipPath(clipPath, SKClipOperation.Intersect, node.IsAntialias);
        }

        if (node.InnerClip is { } innerClip)
        {
            canvas.ClipRect(innerClip, SKClipOperation.Intersect);
        }

        var enableMask = !ignoreAttributes.Has(DrawAttributes.Mask);
        var enableOpacity = !ignoreAttributes.Has(DrawAttributes.Opacity);
        var enableFilter = !ignoreAttributes.Has(DrawAttributes.Filter);
        var enableBlendMode = node.BlendModePaint is not null;
        var enableIsolation = node.IsIsolationGroup &&
            !enableBlendMode &&
            (node.MaskPaint is null || node.MaskNode is null || !enableMask) &&
            (node.Opacity is null || !enableOpacity) &&
            (node.Filter is null || !enableFilter);

        var hasLayerBounds = SvgSceneRenderer.TryGetLocalLayerBounds(node, out var layerBounds);

        if (enableIsolation)
        {
            SvgSceneRenderer.SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, new SKPaint());
        }

        if (enableBlendMode)
        {
            SvgSceneRenderer.SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, node.BlendModePaint!);
        }

        if (node.MaskPaint is { } maskPaint && node.MaskNode is not null && enableMask)
        {
            SvgSceneRenderer.SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, maskPaint);
        }

        if (node.Opacity is { } opacity && enableOpacity)
        {
            SvgSceneRenderer.SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, opacity);
        }

        if (node.Filter is { } filter && enableFilter)
        {
            if (node.FilterClip is { } filterClip)
            {
                canvas.ClipRect(filterClip, SKClipOperation.Intersect);
                canvas.SaveLayer(filterClip, filter);
            }
            else
            {
                SvgSceneRenderer.SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, filter);
            }
        }

        SvgSceneRenderer.DrawNodeLocalVisuals(node, canvas);

        for (var i = 0; i < node.Children.Count; i++)
        {
            if (!RenderStaticNodeToCanvas(node.Children[i], canvas, cutRoots, ignoreAttributes))
            {
                RestoreStaticNode(canvas, node, enableMask, enableOpacity, enableFilter, enableBlendMode, enableIsolation);
                return false;
            }
        }

        if (node.MaskNode is { } maskNode && node.MaskDstIn is { } maskDstIn && enableMask)
        {
            SvgSceneRenderer.SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, maskDstIn);
            _ = RenderStaticNodeToCanvas(maskNode, canvas, cutRoots, ignoreAttributes);
            canvas.Restore();
        }

        RestoreStaticNode(canvas, node, enableMask, enableOpacity, enableFilter, enableBlendMode, enableIsolation);
        return true;
    }

    private static void RestoreStaticNode(
        SKCanvas canvas,
        SvgSceneNode node,
        bool enableMask,
        bool enableOpacity,
        bool enableFilter,
        bool enableBlendMode,
        bool enableIsolation)
    {
        if (node.Filter is not null && enableFilter)
        {
            canvas.Restore();
        }

        if (node.Opacity is not null && enableOpacity)
        {
            canvas.Restore();
        }

        if (node.MaskNode is not null && enableMask)
        {
            canvas.Restore();
        }

        if (enableBlendMode)
        {
            canvas.Restore();
        }

        if (enableIsolation)
        {
            canvas.Restore();
        }

        canvas.Restore();
    }

    private bool CanDrawLayerModel(SKPicture model, SkiaSharp.SKCanvas canvas)
    {
        return SKPictureExtensions.CanDrawPictureCullRect(SkiaModel.ToSKRect(model.CullRect), canvas);
    }

    private static bool CanDrawModelInCull(SKPicture model, SKRect cullRect)
    {
        return !HasPositiveArea(model.CullRect) ||
               !HasPositiveArea(cullRect) ||
               RectsIntersect(model.CullRect, cullRect);
    }

    private static bool RectsIntersect(SKRect left, SKRect right)
    {
        return left.Left < right.Right &&
               right.Left < left.Right &&
               left.Top < right.Bottom &&
               right.Top < left.Bottom;
    }

    private static bool HasPositiveArea(SKRect bounds)
    {
        return bounds.Width > 0f && bounds.Height > 0f;
    }
}

using System;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

public static partial class SvgSceneRenderer
{
    private enum SvgScenePaintPhase
    {
        Fill,
        Stroke,
        Markers
    }

    private static IDisposable? PushDocumentFonts(SvgSceneDocument sceneDocument)
    {
        if (sceneDocument.SourceDocument is not null &&
            sceneDocument.AssetLoader is ISvgDocumentFontLoader fontLoader)
        {
            return fontLoader.PushDocumentFonts(sceneDocument.SourceDocument);
        }

        return null;
    }

    public static SKPicture? Render(SvgSceneDocument? sceneDocument)
    {
        if (sceneDocument is null)
        {
            return null;
        }

        var cullRect = sceneDocument.CullRect;
        if (cullRect.IsEmpty)
        {
            cullRect = sceneDocument.Root.TransformedBounds;
        }

        if (cullRect.IsEmpty)
        {
            return null;
        }

        using var documentFontScope = PushDocumentFonts(sceneDocument);
        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        RenderNodeToCanvasCore(sceneDocument, sceneDocument.Root, canvas);
        return recorder.EndRecording();
    }

    /// <summary>
    /// Records selected subtrees in document coordinates, retaining their ancestors' transforms,
    /// clipping, masks, filters and group opacity. Selection order does not change SVG paint order.
    /// The scene and source document are not modified.
    /// </summary>
    public static SKPicture? RenderSelection(SvgSceneDocument sceneDocument,
        IReadOnlyCollection<SvgSceneNode> selectedNodes)
    {
        if (sceneDocument is null)
            throw new ArgumentNullException(nameof(sceneDocument));
        if (selectedNodes is null)
            throw new ArgumentNullException(nameof(selectedNodes));
        if (selectedNodes.Count == 0)
            return null;

        var selection = new SelectionRenderContext(selectedNodes);
        if (!selection.Includes(sceneDocument.Root))
            return null;
        var cullRect = sceneDocument.CullRect;
        if (cullRect.IsEmpty)
            cullRect = sceneDocument.Root.TransformedBounds;
        if (cullRect.IsEmpty)
            return null;

        using var documentFontScope = PushDocumentFonts(sceneDocument);
        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        RenderNodeToCanvasCore(sceneDocument, sceneDocument.Root, canvas, selection: selection);
        return recorder.EndRecording();
    }

    private sealed class SelectionRenderContext
    {
        public HashSet<SvgSceneNode> Selected { get; }
        private readonly HashSet<SvgSceneNode> _ancestors = new();

        public SelectionRenderContext(IReadOnlyCollection<SvgSceneNode> nodes)
        {
            Selected = new HashSet<SvgSceneNode>(nodes);
            foreach (var node in nodes)
                for (var parent = node.Parent; parent is not null; parent = parent.Parent)
                    if (!_ancestors.Add(parent))
                        break;
        }

        public bool Includes(SvgSceneNode node) => Selected.Contains(node) || _ancestors.Contains(node);
    }

    internal static SKPicture? RenderNodePicture(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKRect? clip = null,
        DrawAttributes ignoreAttributes = DrawAttributes.None,
        SvgSceneNode? until = null,
        bool enableRootTransform = true,
        bool ignoreRootOpacity = false,
        bool ignoreRootMask = false,
        bool ignoreRootFilter = false)
    {
        var cullRect = clip ?? SvgSceneNodeBoundsService.GetRenderableBounds(node);
        if (cullRect.IsEmpty)
        {
            return null;
        }

        using var documentFontScope = PushDocumentFonts(sceneDocument);
        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        RenderNodeToCanvasCore(sceneDocument, node, canvas, ignoreAttributes, until, enableRootTransform, ignoreRootOpacity, ignoreRootMask, ignoreRootFilter);
        return recorder.EndRecording();
    }

    internal static bool RenderNodeToCanvas(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        DrawAttributes ignoreAttributes = DrawAttributes.None,
        SvgSceneNode? until = null,
        bool enableTransform = true,
        bool ignoreCurrentOpacity = false,
        bool ignoreCurrentMask = false,
        bool ignoreCurrentFilter = false)
    {
        using var documentFontScope = PushDocumentFonts(sceneDocument);
        return RenderNodeToCanvasCore(
            sceneDocument,
            node,
            canvas,
            ignoreAttributes,
            until,
            enableTransform,
            ignoreCurrentOpacity,
            ignoreCurrentMask,
            ignoreCurrentFilter);
    }

    private static bool RenderNodeToCanvasCore(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        DrawAttributes ignoreAttributes = DrawAttributes.None,
        SvgSceneNode? until = null,
        bool enableTransform = true,
        bool ignoreCurrentOpacity = false,
        bool ignoreCurrentMask = false,
        bool ignoreCurrentFilter = false,
        SelectionRenderContext? selection = null)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene rendering");
        if (until is not null && ReferenceEquals(node, until))
        {
            return false;
        }

        if (node.IsDisplayNone)
        {
            return true;
        }

        if (node.SuppressSubtreeRendering)
        {
            return true;
        }

        if (selection is not null)
        {
            if (selection.Selected.Contains(node))
                selection = null; // An explicitly selected subtree is rendered in full, once.
            else if (!selection.Includes(node))
                return true;
        }

        using var commandSource = canvas.PushCommandSource(
            node.ElementId,
            node.ElementAddressKey,
            node.ElementTypeName);

        var enableClip = !ignoreAttributes.Has(DrawAttributes.ClipPath);
        var enableMask = !ignoreAttributes.Has(DrawAttributes.Mask) && !ignoreCurrentMask;
        var enableOpacity = !ignoreAttributes.Has(DrawAttributes.Opacity) && !ignoreCurrentOpacity;
        var enableFilter = !ignoreAttributes.Has(DrawAttributes.Filter) && !ignoreCurrentFilter;
        var enableBlendMode = node.BlendModePaint is not null;
        var enableIsolation = node.IsIsolationGroup &&
            !enableBlendMode &&
            (node.MaskPaint is null || node.MaskNode is null || !enableMask) &&
            (node.Opacity is null || !enableOpacity) &&
            (node.Filter is null || !enableFilter);
        if (IsStateFreeNode(node, enableTransform, enableClip, enableMask, enableOpacity, enableFilter, enableBlendMode, enableIsolation))
        {
            return RenderNodeContentToCanvas(sceneDocument, node, canvas, ignoreAttributes, until, selection);
        }

        if (selection is null && TryRenderTransformOnlySimpleChildrenToCanvas(
                node,
                canvas,
                until,
                enableTransform,
                enableClip,
                enableMask,
                enableOpacity,
                enableFilter,
                enableBlendMode,
                enableIsolation))
        {
            return true;
        }

        canvas.Save();

        if (node.Overflow is { } overflow)
        {
            canvas.ClipRect(overflow, SKClipOperation.Intersect);
        }

        if (enableTransform && !node.Transform.IsIdentity)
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

        var needsLocalLayerBounds =
            enableIsolation ||
            enableBlendMode ||
            (node.MaskPaint is { } && node.MaskNode is not null && enableMask) ||
            (node.Opacity is { } && enableOpacity);
        SKRect layerBounds = default;
        var hasLayerBounds = needsLocalLayerBounds && TryGetLocalLayerBounds(node, out layerBounds);

        if (enableIsolation)
        {
            SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, new SKPaint());
        }

        if (enableBlendMode)
        {
            SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, node.BlendModePaint!);
        }

        if (node.MaskPaint is { } maskPaint && node.MaskNode is not null && enableMask)
        {
            SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, maskPaint);
        }

        if (node.Opacity is { } opacity && enableOpacity)
        {
            SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, opacity);
        }

        var enableGlobalFilterLayer = false;
        if (node.Filter is { } filter && enableFilter)
        {
            enableGlobalFilterLayer = SaveFilterLayerToCanvas(node, canvas, filter);
        }

        if (!RenderNodeContentToCanvas(sceneDocument, node, canvas, ignoreAttributes, until, selection))
        {
            RestoreNode(canvas, node, enableMask, enableOpacity, enableFilter, enableBlendMode, enableIsolation, enableGlobalFilterLayer);
            return false;
        }

        if (node.MaskNode is { } maskNode && node.MaskDstIn is { } maskDstIn && enableMask)
        {
            SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, maskDstIn);
            RenderNodeToCanvasCore(sceneDocument, maskNode, canvas, ignoreAttributes, until: null);
            canvas.Restore();
        }

        RestoreNode(canvas, node, enableMask, enableOpacity, enableFilter, enableBlendMode, enableIsolation, enableGlobalFilterLayer);
        return true;
    }

    internal static bool RenderBackgroundToCanvas(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        SvgSceneNode until,
        bool enableTransform = true)
    {
        if (until is null)
        {
            throw new ArgumentNullException(nameof(until));
        }

        using var documentFontScope = PushDocumentFonts(sceneDocument);
        return RenderBackgroundToCanvasCore(sceneDocument, node, canvas, until, enableTransform);
    }

    private static bool RenderBackgroundToCanvasCore(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        SvgSceneNode until,
        bool enableTransform)
    {
        if (ReferenceEquals(node, until))
        {
            return false;
        }

        if (node.IsDisplayNone)
        {
            return true;
        }

        if (node.SuppressSubtreeRendering)
        {
            return true;
        }

        var isOnUntilPath = IsSelfOrAncestor(node, until);

        using var commandSource = canvas.PushCommandSource(
            node.ElementId,
            node.ElementAddressKey,
            node.ElementTypeName);

        canvas.Save();

        if (node.Overflow is { } overflow)
        {
            canvas.ClipRect(overflow, SKClipOperation.Intersect);
        }

        if (enableTransform && !node.Transform.IsIdentity)
        {
            canvas.SetMatrix(node.Transform);
        }

        if (node.Clip is { } clip)
        {
            canvas.ClipRect(clip, SKClipOperation.Intersect);
        }

        if (node.ClipPath is { } clipPath)
        {
            canvas.ClipPath(clipPath, SKClipOperation.Intersect, node.IsAntialias);
        }

        if (node.InnerClip is { } innerClip)
        {
            canvas.ClipRect(innerClip, SKClipOperation.Intersect);
        }

        var enableMask = node.MaskPaint is not null && node.MaskNode is not null && !isOnUntilPath;
        var enableOpacity = node.Opacity is not null && !isOnUntilPath;
        var enableFilter = node.Filter is not null && !isOnUntilPath;
        var enableBlendMode = node.BlendModePaint is not null && !isOnUntilPath;
        var enableIsolation = node.IsIsolationGroup &&
            !isOnUntilPath &&
            !enableBlendMode &&
            !enableMask &&
            !enableOpacity &&
            !enableFilter;

        var needsLocalLayerBounds =
            enableIsolation ||
            enableBlendMode ||
            enableMask ||
            enableOpacity;
        SKRect layerBounds = default;
        var hasLayerBounds = needsLocalLayerBounds && TryGetLocalLayerBounds(node, out layerBounds);

        if (enableIsolation)
        {
            SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, new SKPaint());
        }

        if (enableBlendMode)
        {
            SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, node.BlendModePaint!);
        }

        if (enableMask)
        {
            SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, node.MaskPaint!);
        }

        if (enableOpacity)
        {
            SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, node.Opacity!);
        }

        var enableGlobalFilterLayer = false;
        if (enableFilter)
        {
            enableGlobalFilterLayer = SaveFilterLayerToCanvas(node, canvas, node.Filter!);
        }

        if (!RenderBackgroundNodeContentToCanvas(sceneDocument, node, canvas, until))
        {
            RestoreNode(canvas, node, enableMask, enableOpacity, enableFilter, enableBlendMode, enableIsolation, enableGlobalFilterLayer);
            return false;
        }

        if (enableMask && node.MaskNode is { } maskNode && node.MaskDstIn is { } maskDstIn)
        {
            SaveLayerToCanvas(canvas, hasLayerBounds ? layerBounds : null, maskDstIn);
            RenderNodeToCanvasCore(sceneDocument, maskNode, canvas, until: null);
            canvas.Restore();
        }

        RestoreNode(canvas, node, enableMask, enableOpacity, enableFilter, enableBlendMode, enableIsolation, enableGlobalFilterLayer);
        return true;
    }

    internal static void DrawNodeLocalVisuals(SvgSceneNode node, SKCanvas canvas)
    {
        if (node.LocalModel is { } localModel)
        {
            if (!node.LocalModelSourceMetadataApplied)
            {
                ApplySourceMetadata(localModel, node, overwrite: false);
                node.LocalModelSourceMetadataApplied = true;
            }

            canvas.DrawPicture(localModel);
            return;
        }

        if (node.LocalPath is not { } localPath)
        {
            return;
        }

        if (node.LocalFill is { } localFill)
        {
            canvas.DrawPath(localPath, localFill);
        }

        if (node.LocalStroke is { } localStroke)
        {
            canvas.DrawPath(localPath, localStroke);
        }
    }

    private static bool RenderNodeContentToCanvas(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        DrawAttributes ignoreAttributes,
        SvgSceneNode? until,
        SelectionRenderContext? selection = null)
    {
        if (selection is not null)
        {
            // An ancestor contributes its compositing state, but not its unselected local artwork.
            return RenderChildrenToCanvas(sceneDocument, node, canvas, ignoreAttributes, until, selection);
        }

        if (!ShouldApplyPaintOrder(node))
        {
            if (node.IsRenderable)
            {
                DrawNodeLocalVisuals(node, canvas);
            }

            return RenderChildrenToCanvas(sceneDocument, node, canvas, ignoreAttributes, until);
        }

        if (!RenderNodePaintOrderPhases(sceneDocument, node, canvas, ignoreAttributes, until))
        {
            return false;
        }

        return RenderNonMarkerChildrenToCanvas(sceneDocument, node, canvas, ignoreAttributes, until);
    }

    private static bool RenderBackgroundNodeContentToCanvas(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        SvgSceneNode until)
    {
        if (!ShouldApplyPaintOrder(node))
        {
            if (node.IsRenderable)
            {
                DrawNodeLocalVisuals(node, canvas);
            }

            return RenderBackgroundChildrenToCanvas(sceneDocument, node, canvas, until);
        }

        if (!RenderBackgroundNodePaintOrderPhases(sceneDocument, node, canvas, until))
        {
            return false;
        }

        return RenderBackgroundNonMarkerChildrenToCanvas(sceneDocument, node, canvas, until);
    }

    private static bool RenderNodePaintOrderPhases(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        DrawAttributes ignoreAttributes,
        SvgSceneNode? until)
    {
        return GetEffectivePaintOrder(node) switch
        {
            SvgPaintOrder.FillMarkersStroke =>
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Fill) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Markers) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Stroke),
            SvgPaintOrder.StrokeFillMarkers =>
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Stroke) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Fill) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Markers),
            SvgPaintOrder.StrokeMarkersFill =>
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Stroke) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Markers) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Fill),
            SvgPaintOrder.MarkersFillStroke =>
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Markers) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Fill) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Stroke),
            SvgPaintOrder.MarkersStrokeFill =>
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Markers) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Stroke) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Fill),
            _ =>
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Fill) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Stroke) &&
                RenderNodePaintPhase(sceneDocument, node, canvas, ignoreAttributes, until, SvgScenePaintPhase.Markers)
        };
    }

    private static bool RenderBackgroundNodePaintOrderPhases(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        SvgSceneNode until)
    {
        return GetEffectivePaintOrder(node) switch
        {
            SvgPaintOrder.FillMarkersStroke =>
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Fill) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Markers) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Stroke),
            SvgPaintOrder.StrokeFillMarkers =>
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Stroke) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Fill) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Markers),
            SvgPaintOrder.StrokeMarkersFill =>
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Stroke) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Markers) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Fill),
            SvgPaintOrder.MarkersFillStroke =>
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Markers) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Fill) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Stroke),
            SvgPaintOrder.MarkersStrokeFill =>
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Markers) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Stroke) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Fill),
            _ =>
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Fill) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Stroke) &&
                RenderBackgroundNodePaintPhase(sceneDocument, node, canvas, until, SvgScenePaintPhase.Markers)
        };
    }
}

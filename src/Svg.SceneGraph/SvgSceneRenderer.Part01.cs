using System;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

public static partial class SvgSceneRenderer
{

    private static bool RenderNodePaintPhase(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        DrawAttributes ignoreAttributes,
        SvgSceneNode? until,
        SvgScenePaintPhase phase)
    {
        switch (phase)
        {
            case SvgScenePaintPhase.Fill:
                DrawNodeLocalFill(node, canvas);
                return true;
            case SvgScenePaintPhase.Stroke:
                DrawNodeLocalStroke(node, canvas);
                return true;
            case SvgScenePaintPhase.Markers:
                return RenderMarkerChildrenToCanvas(sceneDocument, node, canvas, ignoreAttributes, until);
            default:
                return true;
        }
    }

    private static bool RenderBackgroundNodePaintPhase(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        SvgSceneNode until,
        SvgScenePaintPhase phase)
    {
        switch (phase)
        {
            case SvgScenePaintPhase.Fill:
                DrawNodeLocalFill(node, canvas);
                return true;
            case SvgScenePaintPhase.Stroke:
                DrawNodeLocalStroke(node, canvas);
                return true;
            case SvgScenePaintPhase.Markers:
                return RenderBackgroundMarkerChildrenToCanvas(sceneDocument, node, canvas, until);
            default:
                return true;
        }
    }

    private static void DrawNodeLocalFill(SvgSceneNode node, SKCanvas canvas)
    {
        if (!node.IsRenderable ||
            node.LocalPath is not { } localPath ||
            node.LocalFill is not { } localFill)
        {
            return;
        }

        canvas.DrawPath(localPath, localFill);
    }

    private static void DrawNodeLocalStroke(SvgSceneNode node, SKCanvas canvas)
    {
        if (!node.IsRenderable ||
            node.LocalPath is not { } localPath ||
            node.LocalStroke is not { } localStroke)
        {
            return;
        }

        canvas.DrawPath(localPath, localStroke);
    }

    internal static void ApplySourceMetadata(SKPicture picture, SvgSceneNode node, bool overwrite)
    {
        if (picture.Commands is null)
        {
            return;
        }

        for (var i = 0; i < picture.Commands.Count; i++)
        {
            ApplySourceMetadata(picture.Commands[i], node, overwrite);
        }
    }

    private static void ApplySourceMetadata(CanvasCommand command, SvgSceneNode node, bool overwrite)
    {
        if (overwrite ||
            (command.SourceElementId is null &&
             command.SourceElementAddress is null &&
             command.SourceElementTypeName is null))
        {
            command.SourceElementId = node.ElementId;
            command.SourceElementAddress = node.ElementAddressKey;
            command.SourceElementTypeName = node.ElementTypeName;
        }

        if (command is DrawPictureCanvasCommand { Picture: { } nestedPicture })
        {
            ApplySourceMetadata(nestedPicture, node, overwrite);
        }
    }

    private static bool RenderChildrenToCanvas(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        DrawAttributes ignoreAttributes,
        SvgSceneNode? until,
        SelectionRenderContext? selection = null)
    {
        for (var i = 0; i < node.Children.Count; i++)
        {
            if (!RenderNodeToCanvasCore(sceneDocument, node.Children[i], canvas, ignoreAttributes, until,
                    selection: selection))
            {
                return false;
            }
        }

        return true;
    }

    private static bool RenderMarkerChildrenToCanvas(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        DrawAttributes ignoreAttributes,
        SvgSceneNode? until)
    {
        for (var i = 0; i < node.Children.Count; i++)
        {
            var child = node.Children[i];
            if (child.Kind != SvgSceneNodeKind.Marker)
            {
                continue;
            }

            if (!RenderNodeToCanvasCore(sceneDocument, child, canvas, ignoreAttributes, until))
            {
                return false;
            }
        }

        return true;
    }

    private static bool RenderNonMarkerChildrenToCanvas(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        DrawAttributes ignoreAttributes,
        SvgSceneNode? until)
    {
        for (var i = 0; i < node.Children.Count; i++)
        {
            var child = node.Children[i];
            if (child.Kind == SvgSceneNodeKind.Marker)
            {
                continue;
            }

            if (!RenderNodeToCanvasCore(sceneDocument, child, canvas, ignoreAttributes, until))
            {
                return false;
            }
        }

        return true;
    }

    private static bool RenderBackgroundChildrenToCanvas(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        SvgSceneNode until)
    {
        for (var i = 0; i < node.Children.Count; i++)
        {
            if (!RenderBackgroundToCanvasCore(sceneDocument, node.Children[i], canvas, until, enableTransform: true))
            {
                return false;
            }
        }

        return true;
    }

    private static bool RenderBackgroundMarkerChildrenToCanvas(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        SvgSceneNode until)
    {
        for (var i = 0; i < node.Children.Count; i++)
        {
            var child = node.Children[i];
            if (child.Kind != SvgSceneNodeKind.Marker)
            {
                continue;
            }

            if (!RenderBackgroundToCanvasCore(sceneDocument, child, canvas, until, enableTransform: true))
            {
                return false;
            }
        }

        return true;
    }

    private static bool RenderBackgroundNonMarkerChildrenToCanvas(
        SvgSceneDocument sceneDocument,
        SvgSceneNode node,
        SKCanvas canvas,
        SvgSceneNode until)
    {
        for (var i = 0; i < node.Children.Count; i++)
        {
            var child = node.Children[i];
            if (child.Kind == SvgSceneNodeKind.Marker)
            {
                continue;
            }

            if (!RenderBackgroundToCanvasCore(sceneDocument, child, canvas, until, enableTransform: true))
            {
                return false;
            }
        }

        return true;
    }

    private static bool ShouldApplyPaintOrder(SvgSceneNode node)
    {
        if (node.LocalModel is not null ||
            node.Element is not SvgVisualElement visualElement)
        {
            return false;
        }

        var paintOrder = visualElement.PaintOrder;
        return paintOrder != SvgPaintOrder.Normal &&
               paintOrder != SvgPaintOrder.FillStrokeMarkers &&
               (node.LocalPath is not null || HasMarkerChildren(node));
    }

    private static SvgPaintOrder GetEffectivePaintOrder(SvgSceneNode node)
    {
        return node.Element is SvgVisualElement visualElement
            ? visualElement.PaintOrder
            : SvgPaintOrder.Normal;
    }

    private static bool HasMarkerChildren(SvgSceneNode node)
    {
        for (var i = 0; i < node.Children.Count; i++)
        {
            if (node.Children[i].Kind == SvgSceneNodeKind.Marker)
            {
                return true;
            }
        }

        return false;
    }

    private static bool IsStateFreeNode(
        SvgSceneNode node,
        bool enableTransform,
        bool enableClip,
        bool enableMask,
        bool enableOpacity,
        bool enableFilter,
        bool enableBlendMode,
        bool enableIsolation)
    {
        return node.Overflow is null &&
               (!enableTransform || node.Transform.IsIdentity) &&
               node.Clip is null &&
               (node.ClipPath is null || !enableClip) &&
               node.InnerClip is null &&
               (node.MaskNode is null || !enableMask) &&
               (node.Opacity is null || !enableOpacity) &&
               (node.Filter is null || !enableFilter) &&
               !enableBlendMode &&
               !enableIsolation;
    }

    private static bool TryRenderTransformOnlySimpleChildrenToCanvas(
        SvgSceneNode node,
        SKCanvas canvas,
        SvgSceneNode? until,
        bool enableTransform,
        bool enableClip,
        bool enableMask,
        bool enableOpacity,
        bool enableFilter,
        bool enableBlendMode,
        bool enableIsolation)
    {
        if (until is not null ||
            !enableTransform ||
            node.Transform.IsIdentity ||
            node.HasLocalVisuals ||
            node.Children.Count == 0 ||
            node.Overflow is not null ||
            node.Clip is not null ||
            (node.ClipPath is not null && enableClip) ||
            node.InnerClip is not null ||
            (node.MaskNode is not null && enableMask) ||
            (node.Opacity is not null && enableOpacity) ||
            (node.Filter is not null && enableFilter) ||
            enableBlendMode ||
            enableIsolation)
        {
            return false;
        }

        for (var i = 0; i < node.Children.Count; i++)
        {
            if (!CanRenderTransformedSimpleChild(node.Children[i], enableClip, enableMask, enableOpacity, enableFilter))
            {
                return false;
            }
        }

        for (var i = 0; i < node.Children.Count; i++)
        {
            RenderTransformedSimpleChild(node.Children[i], node.Transform, canvas, enableOpacity);
        }

        return true;
    }

    private static bool CanRenderTransformedSimpleChild(
        SvgSceneNode child,
        bool enableClip,
        bool enableMask,
        bool enableOpacity,
        bool enableFilter)
    {
        if (child.IsDisplayNone || child.SuppressSubtreeRendering)
        {
            return true;
        }

        if (!child.IsRenderable ||
            child.LocalPath is null ||
            child.LocalFill is null ||
            child.LocalStroke is not null ||
            child.LocalModel is not null ||
            child.Children.Count != 0 ||
            child.Overflow is not null ||
            child.Clip is not null ||
            (child.ClipPath is not null && enableClip) ||
            child.InnerClip is not null ||
            (child.MaskNode is not null && enableMask) ||
            !CanInlineSimpleLeafOpacity(child, enableOpacity) ||
            (child.Filter is not null && enableFilter) ||
            child.BlendModePaint is not null ||
            child.IsIsolationGroup ||
            !IsSimpleSolidFill(child.LocalFill) ||
            !CanCreateTransformedSimpleFillPath(child.LocalPath))
        {
            return false;
        }

        return true;
    }

    private static bool IsSimpleSolidFill(SKPaint paint)
    {
        return paint.Style == SKPaintStyle.Fill &&
               !paint.IsStrokeNonScaling &&
               paint.Color is not null &&
               paint.Shader is null &&
               paint.ColorFilter is null &&
               paint.ImageFilter is null &&
               paint.PathEffect is null &&
               paint.BlendMode == SKBlendMode.SrcOver;
    }

    private static bool CanInlineSimpleLeafOpacity(SvgSceneNode child, bool enableOpacity)
    {
        return !enableOpacity ||
               child.Opacity is null ||
               child.OpacityValue is >= 0f and <= 1f;
    }

    private static void RenderTransformedSimpleChild(
        SvgSceneNode child,
        SKMatrix parentTransform,
        SKCanvas canvas,
        bool enableOpacity)
    {
        if (child.IsDisplayNone || child.SuppressSubtreeRendering)
        {
            return;
        }

        var transform = parentTransform.PreConcat(child.Transform);
        var path = CreateTransformedSimpleFillPath(child.LocalPath!, transform)!;
        var fill = GetSimpleLeafFill(child, enableOpacity);
        using var commandSource = canvas.PushCommandSource(
            child.ElementId,
            child.ElementAddressKey,
            child.ElementTypeName);
        canvas.DrawPath(path, fill);
    }

    private static SKPaint GetSimpleLeafFill(SvgSceneNode child, bool enableOpacity)
    {
        var fill = child.LocalFill!;
        if (!enableOpacity || child.Opacity is null || child.OpacityValue >= 1f)
        {
            return fill;
        }

        var color = fill.Color!.Value;
        var alpha = (byte)Math.Round(color.Alpha * child.OpacityValue);
        var adjusted = fill.Clone();
        adjusted.Color = new SKColor(color.Red, color.Green, color.Blue, alpha);
        return adjusted;
    }

    private static bool CanCreateTransformedSimpleFillPath(SKPath sourcePath)
    {
        return sourcePath.Commands is { Count: > 0 } commands &&
               CanCreateTransformedSimpleFillPath(commands);
    }

    private static bool CanCreateTransformedSimpleFillPath(IList<PathCommand> commands)
    {
        if (commands.Count == 1)
        {
            return commands[0] is AddRectPathCommand or AddPolyPathCommand { Points.Count: >= 3 };
        }

        return IsClosedPolyline(commands);
    }

    private static SKPath? CreateTransformedSimpleFillPath(SKPath sourcePath, SKMatrix transform)
    {
        return sourcePath.Commands is { Count: > 0 } commands &&
               TryCreateTransformedSimpleFillPath(commands, transform, sourcePath.FillType, out var transformedPath)
            ? transformedPath
            : null;
    }

    private static bool TryCreateTransformedSimpleFillPath(
        IList<PathCommand> commands,
        SKMatrix transform,
        SKPathFillType fillType,
        out SKPath? transformedPath)
    {
        transformedPath = null;
        if (commands.Count == 1)
        {
            switch (commands[0])
            {
                case AddRectPathCommand addRect:
                    transformedPath = CreatePolygonPath(
                        fillType,
                        transform.MapPoint(new SKPoint(addRect.Rect.Left, addRect.Rect.Top)),
                        transform.MapPoint(new SKPoint(addRect.Rect.Right, addRect.Rect.Top)),
                        transform.MapPoint(new SKPoint(addRect.Rect.Right, addRect.Rect.Bottom)),
                        transform.MapPoint(new SKPoint(addRect.Rect.Left, addRect.Rect.Bottom)));
                    return true;
                case AddPolyPathCommand { Points: { Count: >= 3 } points } addPoly:
                    transformedPath = CreateTransformedPolygonPath(fillType, points, addPoly.Close, transform);
                    return true;
            }

            return false;
        }

        if (!IsClosedPolyline(commands))
        {
            return false;
        }

        transformedPath = CreateTransformedClosedPolylinePath(fillType, commands, transform);
        return true;
    }

    private static bool IsClosedPolyline(IList<PathCommand> commands)
    {
        if (commands.Count < 4 ||
            commands[0] is not MoveToPathCommand ||
            commands[commands.Count - 1] is not ClosePathCommand)
        {
            return false;
        }

        for (var i = 1; i < commands.Count - 1; i++)
        {
            if (commands[i] is not LineToPathCommand)
            {
                return false;
            }
        }

        return true;
    }

    private static SKPath CreatePolygonPath(
        SKPathFillType fillType,
        SKPoint point0,
        SKPoint point1,
        SKPoint point2,
        SKPoint point3)
    {
        var path = new SKPath { FillType = fillType };
        path.AddPoly(point0, point1, point2, point3, close: true);
        return path;
    }

    private static SKPath CreateTransformedClosedPolylinePath(
        SKPathFillType fillType,
        IList<PathCommand> commands,
        SKMatrix transform)
    {
        var transformed = new SKPoint[commands.Count - 1];
        if (commands[0] is MoveToPathCommand moveTo)
        {
            transformed[0] = transform.MapPoint(new SKPoint(moveTo.X, moveTo.Y));
        }

        for (var i = 1; i < commands.Count - 1; i++)
        {
            if (commands[i] is LineToPathCommand lineTo)
            {
                transformed[i] = transform.MapPoint(new SKPoint(lineTo.X, lineTo.Y));
            }
        }

        var path = new SKPath { FillType = fillType };
        path.AddPoly(transformed, close: true);
        return path;
    }
}

using System;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

public static partial class SvgSceneRenderer
{

    private static SKPath CreateTransformedPolygonPath(
        SKPathFillType fillType,
        IList<SKPoint> points,
        bool close,
        SKMatrix transform)
    {
        var pointCount = points.Count;
        var path = new SKPath { FillType = fillType };
        if (pointCount == 3)
        {
            path.AddPoly(
                transform.MapPoint(points[0]),
                transform.MapPoint(points[1]),
                transform.MapPoint(points[2]),
                close);
            return path;
        }

        if (pointCount == 4)
        {
            path.AddPoly(
                transform.MapPoint(points[0]),
                transform.MapPoint(points[1]),
                transform.MapPoint(points[2]),
                transform.MapPoint(points[3]),
                close);
            return path;
        }

        var transformed = new SKPoint[pointCount];
        for (var i = 0; i < pointCount; i++)
        {
            transformed[i] = transform.MapPoint(points[i]);
        }

        path.AddPoly(transformed, close);
        return path;
    }

    private static bool IsSelfOrAncestor(SvgSceneNode node, SvgSceneNode descendant)
    {
        for (var current = descendant; current is not null; current = current.Parent)
        {
            if (ReferenceEquals(current, node))
            {
                return true;
            }
        }

        return false;
    }

    internal static bool TryGetLocalLayerBounds(SvgSceneNode node, out SKRect bounds)
    {
        bounds = SKRect.Empty;

        if (node.IsDisplayNone || node.SuppressSubtreeRendering)
        {
            return true;
        }

        if (node.Filter is not null)
        {
            if (!TryGetLocalFilterBounds(node, out bounds))
            {
                return false;
            }

            ApplyLocalClipBounds(node, ref bounds);
            return true;
        }

        if (node.IsRenderable)
        {
            if (!TryGetLocalVisualBounds(node, out var localBounds))
            {
                return false;
            }

            bounds = SvgSceneNodeBoundsService.UnionNonEmpty(bounds, localBounds);
        }

        for (var i = 0; i < node.Children.Count; i++)
        {
            var child = node.Children[i];
            if (!TryGetLocalLayerBounds(child, out var childBounds))
            {
                return false;
            }

            if (HasPositiveArea(childBounds))
            {
                bounds = SvgSceneNodeBoundsService.UnionNonEmpty(bounds, child.Transform.MapRect(childBounds));
            }
        }

        ApplyLocalClipBounds(node, ref bounds);
        return true;
    }

    private static bool TryGetLocalFilterBounds(SvgSceneNode node, out SKRect bounds)
    {
        if (node.FilterClip is { } filterClip)
        {
            bounds = filterClip;
            return true;
        }

        if (node.FilterUsesGlobalLayer &&
            node.FilterGlobalClip is { } globalClip &&
            node.TotalTransform.TryInvert(out var inverseTotalTransform))
        {
            bounds = inverseTotalTransform.MapRect(globalClip);
            return true;
        }

        bounds = SKRect.Empty;
        return false;
    }

    private static bool TryGetLocalVisualBounds(SvgSceneNode node, out SKRect bounds)
    {
        bounds = node.GeometryBounds;
        if (!HasPositiveArea(bounds) && node.LocalPath is { } localPath)
        {
            bounds = localPath.Bounds;
        }

        if (!HasPositiveArea(bounds) || node.StrokeWidth <= 0f)
        {
            return true;
        }

        var inflation = node.StrokeWidth * 0.5f;
        if (node.IsStrokeNonScaling)
        {
            if (!node.TotalTransform.TryInvert(out var inverseTotalTransform))
            {
                bounds = SKRect.Empty;
                return false;
            }

            var scaleX = Math.Sqrt((inverseTotalTransform.ScaleX * inverseTotalTransform.ScaleX) + (inverseTotalTransform.SkewY * inverseTotalTransform.SkewY));
            var scaleY = Math.Sqrt((inverseTotalTransform.SkewX * inverseTotalTransform.SkewX) + (inverseTotalTransform.ScaleY * inverseTotalTransform.ScaleY));
            inflation = (float)(Math.Max(scaleX, scaleY) * inflation);
        }

        bounds.Left -= inflation;
        bounds.Top -= inflation;
        bounds.Right += inflation;
        bounds.Bottom += inflation;
        return true;
    }

    private static void ApplyLocalClipBounds(SvgSceneNode node, ref SKRect bounds)
    {
        if (TryIntersect(bounds, node.Overflow, out var clippedBounds))
        {
            bounds = clippedBounds;
        }

        if (TryIntersect(bounds, node.Clip, out clippedBounds))
        {
            bounds = clippedBounds;
        }

        if (TryIntersect(bounds, node.InnerClip, out clippedBounds))
        {
            bounds = clippedBounds;
        }
    }

    private static bool TryIntersect(SKRect bounds, SKRect? clip, out SKRect result)
    {
        result = bounds;
        if (clip is not { } clipRect || !HasPositiveArea(bounds))
        {
            return false;
        }

        var left = Math.Max(bounds.Left, clipRect.Left);
        var top = Math.Max(bounds.Top, clipRect.Top);
        var right = Math.Min(bounds.Right, clipRect.Right);
        var bottom = Math.Min(bounds.Bottom, clipRect.Bottom);
        result = right > left && bottom > top
            ? new SKRect(left, top, right, bottom)
            : SKRect.Empty;
        return true;
    }

    private static bool HasPositiveArea(SKRect bounds)
    {
        return bounds.Width > 0f && bounds.Height > 0f;
    }

    internal static void SaveLayerToCanvas(SKCanvas canvas, SKRect? bounds, SKPaint paint)
    {
        if (bounds is { } layerBounds && HasPositiveArea(layerBounds))
        {
            canvas.SaveLayer(layerBounds, paint);
        }
        else
        {
            canvas.SaveLayer(paint);
        }
    }

    private static bool SaveFilterLayerToCanvas(SvgSceneNode node, SKCanvas canvas, SKPaint filter)
    {
        if (node.FilterUsesGlobalLayer &&
            node.TotalTransform.TryInvert(out var inverseTotalTransform))
        {
            canvas.Save();
            canvas.SetMatrix(inverseTotalTransform);

            if (node.FilterGlobalClip is { } globalClip)
            {
                canvas.ClipRect(globalClip, SKClipOperation.Intersect);
                canvas.SaveLayer(globalClip, filter);
            }
            else
            {
                canvas.SaveLayer(filter);
            }
            canvas.SetMatrix(node.TotalTransform);
            return true;
        }

        if (node.FilterClip is { } filterClip)
        {
            canvas.ClipRect(filterClip, SKClipOperation.Intersect);
            canvas.SaveLayer(filterClip, filter);
        }
        else
        {
            canvas.SaveLayer(filter);
        }
        return false;
    }

    /// <summary>
    /// The single predicate for the mask layer, used both to open it and to restore it (#620), so the
    /// save/restore stream stays balanced even for a mask node without a mask paint.
    /// </summary>
    internal static bool OpensMaskLayer(SvgSceneNode node, bool enableMask)
    {
        return enableMask && node.MaskPaint is not null && node.MaskNode is not null;
    }

    private static void RestoreNode(
        SKCanvas canvas,
        SvgSceneNode node,
        bool enableMask,
        bool enableOpacity,
        bool enableFilter,
        bool enableBlendMode,
        bool enableIsolation,
        bool enableGlobalFilterLayer = false)
    {
        if (node.Filter is not null && enableFilter)
        {
            if (enableGlobalFilterLayer &&
                node.TotalTransform.TryInvert(out var inverseTotalTransform))
            {
                canvas.SetMatrix(inverseTotalTransform);
            }

            canvas.Restore();
            if (enableGlobalFilterLayer)
            {
                canvas.Restore();
            }
        }

        if (node.Opacity is not null && enableOpacity)
        {
            canvas.Restore();
        }

        if (OpensMaskLayer(node, enableMask))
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
}

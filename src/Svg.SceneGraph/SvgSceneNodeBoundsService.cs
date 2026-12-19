using System;
using ShimSkiaSharp;

namespace Svg.Skia;

internal static class SvgSceneNodeBoundsService
{
    public static SKRect GetRenderableBounds(SvgSceneNode? node)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene bounds traversal");
        if (node is null)
        {
            return SKRect.Empty;
        }

        var bounds = node.IsRenderable ? node.TransformedBounds : SKRect.Empty;
        for (var i = 0; i < node.Children.Count; i++)
        {
            bounds = UnionNonEmpty(bounds, GetRenderableBounds(node.Children[i]));
        }

        return bounds;
    }

    public static SKRect GetRenderablePaintBounds(SvgSceneNode? node)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene bounds traversal");
        if (node is null)
        {
            return SKRect.Empty;
        }

        var bounds = node.IsRenderable
            ? GetInflatedBounds(node, node.TransformedBounds)
            : SKRect.Empty;

        for (var i = 0; i < node.Children.Count; i++)
        {
            bounds = UnionNonEmpty(bounds, GetRenderablePaintBounds(node.Children[i]));
        }

        return bounds;
    }

    public static SKRect GetPixelAlignedBounds(SKRect bounds)
    {
        if (bounds.IsEmpty)
        {
            return bounds;
        }

        var left = (float)Math.Floor(bounds.Left);
        var top = (float)Math.Floor(bounds.Top);
        var right = (float)Math.Ceiling(bounds.Right);
        var bottom = (float)Math.Ceiling(bounds.Bottom);

        if (right <= left || bottom <= top)
        {
            return bounds;
        }

        return SKRect.Create(left, top, right - left, bottom - top);
    }

    /// <summary>
    /// How far the painted stroke can reach beyond the geometry, in half stroke widths (#587): miter
    /// joins reach up to the miter limit, square caps up to √2, everything else 1.
    /// </summary>
    internal static float GetStrokeOutsetFactor(SKPaint? stroke)
    {
        var factor = 1f;
        if (stroke is null)
        {
            return factor;
        }

        if (stroke.StrokeJoin == SKStrokeJoin.Miter && stroke.StrokeMiter > factor)
        {
            factor = stroke.StrokeMiter;
        }

        if (stroke.StrokeCap == SKStrokeCap.Square && factor < Sqrt2)
        {
            factor = Sqrt2;
        }

        return factor;
    }

    // Rounded up from √2 so that the square-cap outset never falls short of the corner.
    private const float Sqrt2 = 1.4142136f;

    public static SKRect GetInflatedBounds(SvgSceneNode node, SKRect bounds)
    {
        if (bounds.IsEmpty || node.StrokeWidth <= 0f)
        {
            return bounds;
        }

        var inflation = node.StrokeWidth / 2f * GetStrokeOutsetFactor(node.Stroke);
        if (!node.IsStrokeNonScaling)
        {
            var scaleX = Math.Sqrt((node.TotalTransform.ScaleX * node.TotalTransform.ScaleX) + (node.TotalTransform.SkewY * node.TotalTransform.SkewY));
            var scaleY = Math.Sqrt((node.TotalTransform.SkewX * node.TotalTransform.SkewX) + (node.TotalTransform.ScaleY * node.TotalTransform.ScaleY));
            inflation = (float)(Math.Max(scaleX, scaleY) * inflation);
        }
        if (inflation <= 0f)
        {
            return bounds;
        }

        bounds.Left -= inflation;
        bounds.Top -= inflation;
        bounds.Right += inflation;
        bounds.Bottom += inflation;
        return bounds;
    }

    public static SKRect UnionNonEmpty(SKRect current, SKRect candidate)
    {
        if (candidate.IsEmpty)
        {
            return current;
        }

        return current.IsEmpty
            ? candidate
            : SKRect.Union(current, candidate);
    }
}

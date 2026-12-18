using System;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.Skia.TypefaceProviders;

namespace Svg.Skia;

public partial class SkiaModel
{

    private bool TryDrawDirectFilledPrimitivePath(
        SkiaSharp.SKCanvas skCanvas,
        SkiaSharp.SKPaint paint,
        SKPaint sourcePaint,
        SKPath? sourcePath,
        DrawPictureState? state)
    {
        if (sourcePath?.Commands is not { Count: 1 } commands)
        {
            return false;
        }

        if (sourcePaint.Style != SKPaintStyle.Fill)
        {
            return false;
        }

        if (state is null || state.SaveLayerDepth > 0)
        {
            return false;
        }

        switch (commands[0])
        {
            case AddRectPathCommand addRect:
                skCanvas.DrawRect(ToSKRect(addRect.Rect), paint);
                return true;
            case AddRoundRectPathCommand addRoundRect:
                skCanvas.DrawRoundRect(ToSKRect(addRoundRect.Rect), addRoundRect.Rx, addRoundRect.Ry, paint);
                return true;
            case AddOvalPathCommand addOval:
                skCanvas.DrawOval(ToSKRect(addOval.Rect), paint);
                return true;
            case AddCirclePathCommand addCircle:
                skCanvas.DrawCircle(addCircle.X, addCircle.Y, addCircle.Radius, paint);
                return true;
            default:
                return false;
        }
    }

    private SkiaSharp.SKPaint ToWireframePaint(SKPaint? paint)
    {
        var strokeCap = paint is null ? SkiaSharp.SKStrokeCap.Butt : ToSKStrokeCap(paint.StrokeCap);
        var strokeJoin = paint is null ? SkiaSharp.SKStrokeJoin.Miter : ToSKStrokeJoin(paint.StrokeJoin);
        var colorFilter = paint is null ? null : ToSKColorFilter(paint.ColorFilter);
        var imageFilter = paint is null ? null : ToSKImageFilter(paint.ImageFilter);
        var pathEffect = paint is null ? null : ToSKPathEffect(paint.PathEffect);
        var blendMode = paint is null ? SkiaSharp.SKBlendMode.SrcOver : ToSKBlendMode(paint.BlendMode);
        return new SkiaSharp.SKPaint
        {
            Style = SkiaSharp.SKPaintStyle.Stroke,
            IsAntialias = paint?.IsAntialias ?? false,
            StrokeWidth = 0,
            StrokeCap = strokeCap,
            StrokeJoin = strokeJoin,
            StrokeMiter = paint?.StrokeMiter ?? 4,
            Color = new SkiaSharp.SKColor(128, 128, 128, 255),
            ColorFilter = colorFilter,
            ImageFilter = imageFilter,
            PathEffect = pathEffect,
            BlendMode = blendMode
        };
    }

    public void DrawWireframe(SKPicture picture, SkiaSharp.SKCanvas skCanvas)
    {
        Draw(picture, skCanvas, true);
    }
}

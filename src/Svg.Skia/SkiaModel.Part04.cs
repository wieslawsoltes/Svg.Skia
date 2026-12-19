using System;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.Skia.TypefaceProviders;

namespace Svg.Skia;

public partial class SkiaModel
{

    private bool ShouldCacheRepeatedPictureObjects(SKPicture picture)
    {
        lock (_pictureCacheLock)
        {
            if (ReferenceEquals(_lastConvertedPicture, picture))
            {
                return true;
            }

            if (ReferenceEquals(_previousConvertedPicture, picture))
            {
                // Promote on hit so the window tracks the two most recently converted pictures.
                _previousConvertedPicture = _lastConvertedPicture;
                _lastConvertedPicture = picture;
                return true;
            }

            _previousConvertedPicture = _lastConvertedPicture;
            _lastConvertedPicture = picture;
            return false;
        }
    }

    public SkiaSharp.SKPicture? ToWireframePicture(SKPicture? picture)
    {
        if (picture is null)
        {
            return null;
        }

        var skRect = ToSKRect(picture.CullRect);
        var commands = picture.Commands;
        using var skPictureRecorder = new SkiaSharp.SKPictureRecorder();
        using var skCanvas = skPictureRecorder.BeginRecording(skRect);

        if (commands is { Count: > 0 })
        {
            DrawPictureCommandsCore(picture, skCanvas, true);
        }
        else
        {
            PreserveCullRect(skCanvas, skRect);
        }

        return skPictureRecorder.EndRecording();
    }

    private static void PreserveCullRect(SkiaSharp.SKCanvas skCanvas, SkiaSharp.SKRect skRect)
    {
        using var paint = new SkiaSharp.SKPaint
        {
            Color = new SkiaSharp.SKColor(0, 0, 0, 0),
            IsAntialias = false,
            Style = SkiaSharp.SKPaintStyle.Fill
        };

        skCanvas.DrawRect(skRect, paint);
    }

    private void DrawPositionedTextRun(
        DrawPositionedTextRunCanvasCommand command,
        SkiaSharp.SKCanvas skCanvas,
        bool wireframe)
    {
        if (command.Fragments is not { Count: > 0 } || command.Paint is not { })
        {
            return;
        }

        using var paint = wireframe
            ? ToWireframePaint(command.Paint)
            : ToSKTextPaint(command.Paint);
        if (paint is null)
        {
            return;
        }

        var textAlign = ToSKTextAlign(command.TextAlign ?? command.Paint.TextAlign);
        using var font = command.Font is { } textFont
            ? ToSKFont(textFont)
            : ToSKFont(command.Paint);
        if (font is null)
        {
            return;
        }

        DrawPositionedTextRunFragments(command.Fragments, skCanvas, paint, font, textAlign);
    }

    private void DrawPositionedTextRunFragments(
        IReadOnlyList<PositionedTextRunFragment> fragments,
        SkiaSharp.SKCanvas skCanvas,
        SkiaSharp.SKPaint paint,
        SkiaSharp.SKFont font,
        SkiaSharp.SKTextAlign textAlign)
    {
        if (TryDrawRotationScalePositionedTextRunBlob(fragments, skCanvas, paint, font, textAlign))
        {
            return;
        }

        var hasTransformedFragment = false;
        for (var i = 0; i < fragments.Count; i++)
        {
            var fragment = fragments[i];
            if (fragment.RotationDegrees != 0f || fragment.ScaleX != 1f)
            {
                hasTransformedFragment = true;
                break;
            }
        }

        if (!hasTransformedFragment)
        {
            for (var i = 0; i < fragments.Count; i++)
            {
                var fragment = fragments[i];
                skCanvas.DrawText(fragment.Text, fragment.Point.X, fragment.Point.Y, textAlign, font, paint);
            }

            return;
        }

        var entryMatrix = skCanvas.TotalMatrix;
        try
        {
            for (var i = 0; i < fragments.Count; i++)
            {
                DrawPositionedTextRunFragment(fragments[i], skCanvas, paint, font, textAlign, entryMatrix);
            }
        }
        finally
        {
            skCanvas.SetMatrix(entryMatrix);
        }
    }

    private void DrawPositionedTextRunFragment(
        PositionedTextRunFragment fragment,
        SkiaSharp.SKCanvas skCanvas,
        SkiaSharp.SKPaint paint,
        SkiaSharp.SKFont font,
        SkiaSharp.SKTextAlign textAlign,
        SkiaSharp.SKMatrix entryMatrix)
    {
        if (fragment.RotationDegrees == 0f && fragment.ScaleX == 1f)
        {
            skCanvas.SetMatrix(entryMatrix);
            skCanvas.DrawText(fragment.Text, fragment.Point.X, fragment.Point.Y, textAlign, font, paint);
            return;
        }

        skCanvas.SetMatrix(entryMatrix);
        if (fragment.RotationDegrees != 0f)
        {
            var matrix = ToSKMatrix(SKMatrix.CreateRotationDegrees(
                fragment.RotationDegrees,
                fragment.Point.X,
                fragment.Point.Y));
            skCanvas.Concat(ref matrix);
        }

        if (fragment.ScaleX != 1f)
        {
            var matrix = ToSKMatrix(SKMatrix.CreateScale(
                fragment.ScaleX,
                1f,
                fragment.ScaleOriginX,
                fragment.Point.Y));
            skCanvas.Concat(ref matrix);
        }

        skCanvas.DrawText(fragment.Text, fragment.Point.X, fragment.Point.Y, textAlign, font, paint);
    }

    private static bool TryDrawRotationScalePositionedTextRunBlob(
        IReadOnlyList<PositionedTextRunFragment> fragments,
        SkiaSharp.SKCanvas skCanvas,
        SkiaSharp.SKPaint paint,
        SkiaSharp.SKFont font,
        SkiaSharp.SKTextAlign textAlign)
    {
        if (textAlign != SkiaSharp.SKTextAlign.Left)
        {
            return false;
        }

        var count = fragments.Count;
        for (var i = 0; i < count; i++)
        {
            var fragment = fragments[i];
            if (fragment.Text.Length != 1 ||
                fragment.Text[0] > '\u007F' ||
                fragment.ScaleX != 1f)
            {
                return false;
            }
        }

        var text = new char[count];
        var positions = new SkiaSharp.SKRotationScaleMatrix[count];
        for (var i = 0; i < count; i++)
        {
            var fragment = fragments[i];
            text[i] = fragment.Text[0];
            positions[i] = SkiaSharp.SKRotationScaleMatrix.CreateDegrees(
                scale: 1f,
                degrees: fragment.RotationDegrees,
                tx: fragment.Point.X,
                ty: fragment.Point.Y,
                anchorX: 0f,
                anchorY: 0f);
        }

        using var textBlob = SkiaSharp.SKTextBlob.CreateRotationScale(text.AsSpan(), font, positions);
        if (textBlob is null)
        {
            return false;
        }

        skCanvas.DrawText(textBlob, 0f, 0f, paint);
        return true;
    }

    public void Draw(CanvasCommand canvasCommand, SkiaSharp.SKCanvas skCanvas, bool wireframe = false)
    {
        Draw(canvasCommand, skCanvas, wireframe, null);
    }

    private void Draw(
        CanvasCommand canvasCommand,
        SkiaSharp.SKCanvas skCanvas,
        bool wireframe,
        DrawPictureState? state)
    {
        switch (canvasCommand)
        {
            case ClipPathCanvasCommand clipPathCanvasCommand:
                {
                    if (clipPathCanvasCommand.ClipPath is { })
                    {
                        var path = ToSKPath(clipPathCanvasCommand.ClipPath);
                        var operation = ToSKClipOperation(clipPathCanvasCommand.Operation);
                        var antialias = clipPathCanvasCommand.Antialias;
                        skCanvas.ClipPath(path, operation, antialias);
                    }
                    break;
                }
            case ClipRectCanvasCommand clipRectCanvasCommand:
                {
                    var rect = ToSKRect(clipRectCanvasCommand.Rect);
                    var operation = ToSKClipOperation(clipRectCanvasCommand.Operation);
                    var antialias = clipRectCanvasCommand.Antialias;
                    skCanvas.ClipRect(rect, operation, antialias);
                    break;
                }
            case SaveCanvasCommand _:
                {
                    skCanvas.Save();
                    state?.Save(isLayer: false);
                    break;
                }
            case RestoreCanvasCommand _:
                {
                    // A picture may not restore past the state it was drawn with (#588).
                    if (skCanvas.SaveCount > _pictureRestoreFloor)
                    {
                        skCanvas.Restore();
                        state?.Restore();
                    }

                    break;
                }
            case SetMatrixCanvasCommand setMatrixCanvasCommand:
                {
                    var matrix = ToSKMatrix(setMatrixCanvasCommand.DeltaMatrix);
                    skCanvas.Concat(ref matrix);
                    break;
                }
            case SaveLayerCanvasCommand saveLayerCanvasCommand:
                {
                    if (saveLayerCanvasCommand.Paint is { })
                    {
                        var paint = wireframe
                            ? ToWireframePaint(saveLayerCanvasCommand.Paint)
                            : GetRenderPaint(saveLayerCanvasCommand.Paint);
                        if (saveLayerCanvasCommand.Bounds is { } bounds)
                        {
                            skCanvas.SaveLayer(ToSKRect(bounds), paint);
                        }
                        else
                        {
                            skCanvas.SaveLayer(paint);
                        }
                    }
                    else if (saveLayerCanvasCommand.Bounds is { } bounds)
                    {
                        skCanvas.SaveLayer(ToSKRect(bounds), null);
                    }
                    else
                    {
                        skCanvas.SaveLayer();
                    }
                    state?.Save(isLayer: true);
                    break;
                }
            case DrawImageCanvasCommand drawImageCanvasCommand:
                {
                    if (drawImageCanvasCommand.Image is { })
                    {
                        if (wireframe)
                        {
                            var rectPath = new SkiaSharp.SKPath();
                            rectPath.AddRect(ToSKRect(drawImageCanvasCommand.Dest));
                            skCanvas.DrawPath(rectPath, ToWireframePaint(null));
                        }
                        else
                        {
                            var image = GetRenderImage(drawImageCanvasCommand.Image);
                            if (image is null)
                            {
                                break;
                            }

                            var source = ToSKRect(drawImageCanvasCommand.Source);
                            var dest = ToSKRect(drawImageCanvasCommand.Dest);
                            var paint = GetRenderPaint(drawImageCanvasCommand.Paint);
                            var samplingOptions = drawImageCanvasCommand.Sampling.HasValue
                                ? ToSKSamplingOptions(drawImageCanvasCommand.Sampling.Value)
                                : ToSKSamplingOptions(drawImageCanvasCommand.Paint?.FilterQuality ?? SKFilterQuality.None);
                            skCanvas.DrawImage(image, source, dest, samplingOptions, paint);
                        }
                    }
                    break;
                }
            case DrawPictureCanvasCommand drawPictureCanvasCommand:
                {
                    if (drawPictureCanvasCommand.Picture is { } picture)
                    {
                        if (!wireframe &&
                            TryGetReusableRenderPicture(picture, _cacheComplexRenderPaintsForCurrentPicture, out var cachedPicture))
                        {
                            skCanvas.DrawPicture(cachedPicture);
                        }
                        else
                        {
                            DrawPictureCommandsCore(picture, skCanvas, wireframe, state);
                        }
                    }
                    break;
                }
            case DrawPathCanvasCommand drawPathCanvasCommand:
                {
                    if (drawPathCanvasCommand.Path is { } && drawPathCanvasCommand.Paint is { })
                    {
                        var paint = wireframe
                            ? ToWireframePaint(drawPathCanvasCommand.Paint)
                            : GetRenderPaint(drawPathCanvasCommand.Paint);
                        if (paint is null)
                        {
                            break;
                        }

                        if (TryDrawDirectFilledPrimitivePath(skCanvas, paint, drawPathCanvasCommand.Paint, drawPathCanvasCommand.Path, state))
                        {
                            break;
                        }

                        var path = GetRenderPath(drawPathCanvasCommand.Path);
                        if (path is null)
                        {
                            break;
                        }

                        DrawPath(skCanvas, path, paint, drawPathCanvasCommand.Paint);
                    }
                    break;
                }
            case DrawPositionedTextRunCanvasCommand drawPositionedTextRunCanvasCommand:
                {
                    DrawPositionedTextRun(drawPositionedTextRunCanvasCommand, skCanvas, wireframe);
                    break;
                }
            case DrawTextBlobCanvasCommand drawPositionedTextCanvasCommand:
                {
                    if (drawPositionedTextCanvasCommand.TextBlob?.Points is { } && drawPositionedTextCanvasCommand.Paint is { })
                    {
                        var sourcePaint = drawPositionedTextCanvasCommand.Paint;
                        var paint = wireframe
                            ? ToWireframePaint(sourcePaint)
                            : GetRenderPaint(sourcePaint);
                        if (paint is null)
                        {
                            break;
                        }

                        using var font = drawPositionedTextCanvasCommand.TextBlob.Font is { } textBlobFont
                            ? ToSKFont(textBlobFont)
                            : ToSKFont(sourcePaint);
                        if (font is null)
                        {
                            break;
                        }

                        var textBlob = GetCachedPositionedTextBlob(drawPositionedTextCanvasCommand, font);
                        if (textBlob is not null)
                        {
                            skCanvas.DrawText(textBlob, 0, 0, paint);
                        }
                    }
                    break;
                }
            case DrawTextCanvasCommand drawTextCanvasCommand:
                {
                    if (drawTextCanvasCommand.Paint is { })
                    {
                        var text = drawTextCanvasCommand.Text;
                        var x = drawTextCanvasCommand.X;
                        var y = drawTextCanvasCommand.Y;
                        using var paint = wireframe
                            ? ToWireframePaint(drawTextCanvasCommand.Paint)
                            : ToSKTextPaint(drawTextCanvasCommand.Paint);
                        if (paint is null)
                        {
                            break;
                        }

                        var textAlign = ToSKTextAlign(drawTextCanvasCommand.TextAlign ?? drawTextCanvasCommand.Paint.TextAlign);
                        using var font = drawTextCanvasCommand.Font is { } textFont
                            ? ToSKFont(textFont)
                            : ToSKFont(drawTextCanvasCommand.Paint);
                        if (font is null)
                        {
                            break;
                        }

                        if (TryGetOrCreateShapedTextBlob(
                                drawTextCanvasCommand,
                                font,
                                drawTextCanvasCommand.Paint.FontFeatureSettings,
                                drawTextCanvasCommand.Paint.FontKerning,
                                drawTextCanvasCommand.Paint.FontVariantLigatures,
                                out var textBlob,
                                out var shapedTextWidth,
                                out var disposeTextBlobAfterUse))
                        {
                            try
                            {
                                var xOffset = textAlign switch
                                {
                                    SkiaSharp.SKTextAlign.Center => -(shapedTextWidth * 0.5f),
                                    SkiaSharp.SKTextAlign.Right => -shapedTextWidth,
                                    _ => 0f
                                };

                                skCanvas.DrawText(textBlob, xOffset, 0, paint);
                            }
                            finally
                            {
                                if (disposeTextBlobAfterUse)
                                {
                                    textBlob.Dispose();
                                }
                            }
                        }
                        else
                        {
                            skCanvas.DrawText(text, x, y, textAlign, font, paint);
                        }
                    }
                    break;
                }
            case DrawTextOnPathCanvasCommand drawTextOnPathCanvasCommand:
                {
                    if (drawTextOnPathCanvasCommand.Path is { } && drawTextOnPathCanvasCommand.Paint is { })
                    {
                        var text = drawTextOnPathCanvasCommand.Text;
                        var path = GetRenderPath(drawTextOnPathCanvasCommand.Path);
                        var hOffset = drawTextOnPathCanvasCommand.HOffset;
                        var vOffset = drawTextOnPathCanvasCommand.VOffset;
                        using var paint = wireframe
                            ? ToWireframePaint(drawTextOnPathCanvasCommand.Paint)
                            : ToSKTextPaint(drawTextOnPathCanvasCommand.Paint);
                        if (path is null || paint is null)
                        {
                            break;
                        }

                        var textAlign = ToSKTextAlign(drawTextOnPathCanvasCommand.TextAlign ?? drawTextOnPathCanvasCommand.Paint.TextAlign);
                        using var font = drawTextOnPathCanvasCommand.Font is { } textFont
                            ? ToSKFont(textFont)
                            : ToSKFont(drawTextOnPathCanvasCommand.Paint);
                        if (font is null)
                        {
                            break;
                        }

                        skCanvas.DrawTextOnPath(text, path, hOffset, vOffset, textAlign, font, paint);
                    }
                    break;
                }
        }
    }

    public void Draw(SKPicture picture, SkiaSharp.SKCanvas skCanvas, bool wireframe = false)
    {
        var commands = picture.Commands;
        if (commands is null)
        {
            return;
        }

        if (wireframe)
        {
            DrawPictureCommandsCore(picture, skCanvas, wireframe: true);
            return;
        }

        var previousCacheShapedTextBlobs = _cacheShapedTextBlobsForCurrentPicture;
        var previousCacheComplexRenderPaints = _cacheComplexRenderPaintsForCurrentPicture;
        var cacheRepeatedPictureObjects = ShouldCacheRepeatedPictureObjects(picture);
        _cacheShapedTextBlobsForCurrentPicture |= cacheRepeatedPictureObjects;
        _cacheComplexRenderPaintsForCurrentPicture |= cacheRepeatedPictureObjects;
        try
        {
            DrawPictureCommandsCore(picture, skCanvas, state: new DrawPictureState());
        }
        finally
        {
            _cacheShapedTextBlobsForCurrentPicture = previousCacheShapedTextBlobs;
            _cacheComplexRenderPaintsForCurrentPicture = previousCacheComplexRenderPaints;
        }
    }

    private void DrawPictureCommandsCore(
        SKPicture picture,
        SkiaSharp.SKCanvas skCanvas,
        bool wireframe = false,
        DrawPictureState? state = null)
    {
        using var processingScope = SvgProcessingLimits.Enter("native picture conversion");
        var commands = picture.Commands;
        if (commands is null)
        {
            return;
        }

        // Inline playback is balanced like native SKCanvas.DrawPicture (#588): the picture cannot
        // restore past the host state, and unrestored saves or matrix changes do not leak out.
        var restoreCount = skCanvas.Save();
        var previousRestoreFloor = _pictureRestoreFloor;
        _pictureRestoreFloor = skCanvas.SaveCount;
        var stateDepth = state?.SaveDepth ?? 0;
        try
        {
            for (var i = 0; i < commands.Count; i++)
            {
                Draw(commands[i], skCanvas, wireframe, state);
            }
        }
        finally
        {
            _pictureRestoreFloor = previousRestoreFloor;
            while (state is not null && state.SaveDepth > stateDepth)
            {
                state.Restore();
            }

            skCanvas.RestoreToCount(restoreCount);
        }
    }

    private int _pictureRestoreFloor;

    private static void DrawPath(
        SkiaSharp.SKCanvas skCanvas,
        SkiaSharp.SKPath path,
        SkiaSharp.SKPaint? paint,
        SKPaint sourcePaint)
    {
        if (paint is null)
        {
            return;
        }

        if (!sourcePaint.IsStrokeNonScaling || sourcePaint.Style != SKPaintStyle.Stroke)
        {
            skCanvas.DrawPath(path, paint);
            return;
        }

        var currentMatrix = skCanvas.TotalMatrix;
        if (currentMatrix.IsIdentity)
        {
            skCanvas.DrawPath(path, paint);
            return;
        }

        using var transformedPath = new SkiaSharp.SKPath(path);
        transformedPath.Transform(currentMatrix);

        skCanvas.Save();
        skCanvas.ResetMatrix();
        skCanvas.DrawPath(transformedPath, paint);
        skCanvas.Restore();
    }
}

using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.Skia.TypefaceProviders;

namespace Svg.Skia;

public partial class SkiaModel
{

    private static bool TryGetPathEffectRevision(ShimSkiaSharp.SKPathEffect? pathEffect, HashSet<object> visited, out int revision)
    {
        if (pathEffect is null)
        {
            revision = 0;
            return true;
        }

        if (!visited.Add(pathEffect))
        {
            revision = 0;
            return false;
        }

        try
        {
            var hash = new RevisionBuilder();
            hash.Add(pathEffect.GetType());

            switch (pathEffect)
            {
                case DashPathEffect dashPathEffect:
                    AddValues(ref hash, dashPathEffect.Intervals);
                    hash.Add(dashPathEffect.Phase);
                    break;
                default:
                    revision = 0;
                    return false;
            }

            revision = hash.ToRevision();
            return true;
        }
        finally
        {
            visited.Remove(pathEffect);
        }
    }

    private static bool TryGetPaintRevision(ShimSkiaSharp.SKPaint paint, HashSet<object> visited, out int revision)
    {
        using var processingScope = SvgProcessingLimits.Enter("render resource traversal");
        if (!visited.Add(paint))
        {
            revision = 0;
            return false;
        }

        try
        {
            var hash = new RevisionBuilder();
            hash.Add(paint.Version);
            hash.Add(paint.Style);
            hash.Add(paint.IsAntialias);
            hash.Add(paint.IsDither);
            hash.Add(paint.StrokeWidth);
            hash.Add(paint.StrokeCap);
            hash.Add(paint.StrokeJoin);
            hash.Add(paint.StrokeMiter);
            hash.Add(paint.IsStrokeNonScaling);
            hash.Add(GetTypefaceRevision(paint.Typeface));
            hash.Add(paint.TextSize);
            hash.Add(paint.TextAlign);
            hash.Add(paint.LcdRenderText);
            hash.Add(paint.SubpixelText);
            hash.Add(paint.TextEncoding);
            hash.Add(paint.FontFeatureSettings);
            hash.Add(paint.FontKerning);
            hash.Add(paint.FontVariantLigatures);
            hash.Add(paint.Color);
            hash.Add(paint.BlendMode);
            hash.Add(paint.FilterQuality);

            if (!TryGetShaderRevision(paint.Shader, visited, out var shaderRevision) ||
                !TryGetColorFilterRevision(paint.ColorFilter, visited, out var colorFilterRevision) ||
                !TryGetImageFilterRevision(paint.ImageFilter, visited, out var imageFilterRevision) ||
                !TryGetPathEffectRevision(paint.PathEffect, visited, out var pathEffectRevision))
            {
                revision = 0;
                return false;
            }

            hash.Add(shaderRevision);
            hash.Add(colorFilterRevision);
            hash.Add(imageFilterRevision);
            hash.Add(pathEffectRevision);
            revision = hash.ToRevision();
            return true;
        }
        finally
        {
            visited.Remove(paint);
        }
    }

    private static bool TryGetImageFilterRevision(ShimSkiaSharp.SKImageFilter? imageFilter, HashSet<object> visited, out int revision)
    {
        using var processingScope = SvgProcessingLimits.Enter("render resource traversal");
        if (imageFilter is null)
        {
            revision = 0;
            return true;
        }

        if (!visited.Add(imageFilter))
        {
            revision = 0;
            return false;
        }

        try
        {
            var hash = new RevisionBuilder();
            hash.Add(imageFilter.GetType());

            switch (imageFilter)
            {
                case ArithmeticImageFilter arithmeticImageFilter:
                    hash.Add(arithmeticImageFilter.K1);
                    hash.Add(arithmeticImageFilter.K2);
                    hash.Add(arithmeticImageFilter.K3);
                    hash.Add(arithmeticImageFilter.K4);
                    hash.Add(arithmeticImageFilter.EforcePMColor);
                    hash.Add(arithmeticImageFilter.Clip);
                    if (!TryGetImageFilterRevision(arithmeticImageFilter.Background, visited, out var arithmeticBackgroundRevision) ||
                        !TryGetImageFilterRevision(arithmeticImageFilter.Foreground, visited, out var arithmeticForegroundRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(arithmeticBackgroundRevision);
                    hash.Add(arithmeticForegroundRevision);
                    break;
                case BlendModeImageFilter blendModeImageFilter:
                    hash.Add(blendModeImageFilter.Mode);
                    hash.Add(blendModeImageFilter.Clip);
                    if (!TryGetImageFilterRevision(blendModeImageFilter.Background, visited, out var blendBackgroundRevision) ||
                        !TryGetImageFilterRevision(blendModeImageFilter.Foreground, visited, out var blendForegroundRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(blendBackgroundRevision);
                    hash.Add(blendForegroundRevision);
                    break;
                case BlurImageFilter blurImageFilter:
                    hash.Add(blurImageFilter.SigmaX);
                    hash.Add(blurImageFilter.SigmaY);
                    hash.Add(blurImageFilter.Clip);
                    if (!TryGetImageFilterRevision(blurImageFilter.Input, visited, out var blurInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(blurInputRevision);
                    break;
                case ColorFilterImageFilter colorFilterImageFilter:
                    hash.Add(colorFilterImageFilter.Clip);
                    if (!TryGetColorFilterRevision(colorFilterImageFilter.ColorFilter, visited, out var imageColorFilterRevision) ||
                        !TryGetImageFilterRevision(colorFilterImageFilter.Input, visited, out var colorFilterInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(imageColorFilterRevision);
                    hash.Add(colorFilterInputRevision);
                    break;
                case DilateImageFilter dilateImageFilter:
                    hash.Add(dilateImageFilter.RadiusX);
                    hash.Add(dilateImageFilter.RadiusY);
                    hash.Add(dilateImageFilter.Clip);
                    if (!TryGetImageFilterRevision(dilateImageFilter.Input, visited, out var dilateInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(dilateInputRevision);
                    break;
                case DisplacementMapEffectImageFilter displacementMapEffectImageFilter:
                    hash.Add(displacementMapEffectImageFilter.XChannelSelector);
                    hash.Add(displacementMapEffectImageFilter.YChannelSelector);
                    hash.Add(displacementMapEffectImageFilter.Scale);
                    hash.Add(displacementMapEffectImageFilter.Clip);
                    if (!TryGetImageFilterRevision(displacementMapEffectImageFilter.Displacement, visited, out var displacementRevision) ||
                        !TryGetImageFilterRevision(displacementMapEffectImageFilter.Input, visited, out var displacementInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(displacementRevision);
                    hash.Add(displacementInputRevision);
                    break;
                case DistantLitDiffuseImageFilter distantLitDiffuseImageFilter:
                    hash.Add(distantLitDiffuseImageFilter.Direction);
                    hash.Add(distantLitDiffuseImageFilter.LightColor);
                    hash.Add(distantLitDiffuseImageFilter.SurfaceScale);
                    hash.Add(distantLitDiffuseImageFilter.Kd);
                    hash.Add(distantLitDiffuseImageFilter.Clip);
                    if (!TryGetImageFilterRevision(distantLitDiffuseImageFilter.Input, visited, out var distantDiffuseInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(distantDiffuseInputRevision);
                    break;
                case DistantLitSpecularImageFilter distantLitSpecularImageFilter:
                    hash.Add(distantLitSpecularImageFilter.Direction);
                    hash.Add(distantLitSpecularImageFilter.LightColor);
                    hash.Add(distantLitSpecularImageFilter.SurfaceScale);
                    hash.Add(distantLitSpecularImageFilter.Ks);
                    hash.Add(distantLitSpecularImageFilter.Shininess);
                    hash.Add(distantLitSpecularImageFilter.Clip);
                    if (!TryGetImageFilterRevision(distantLitSpecularImageFilter.Input, visited, out var distantSpecularInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(distantSpecularInputRevision);
                    break;
                case ErodeImageFilter erodeImageFilter:
                    hash.Add(erodeImageFilter.RadiusX);
                    hash.Add(erodeImageFilter.RadiusY);
                    hash.Add(erodeImageFilter.Clip);
                    if (!TryGetImageFilterRevision(erodeImageFilter.Input, visited, out var erodeInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(erodeInputRevision);
                    break;
                case ImageImageFilter imageImageFilter:
                    hash.Add(imageImageFilter.Image is null ? 0 : GetImageRevision(imageImageFilter.Image));
                    hash.Add(imageImageFilter.Src);
                    hash.Add(imageImageFilter.Dst);
                    hash.Add(imageImageFilter.FilterQuality);
                    break;
                case MatrixConvolutionImageFilter matrixConvolutionImageFilter:
                    hash.Add(matrixConvolutionImageFilter.KernelSize);
                    AddValues(ref hash, matrixConvolutionImageFilter.Kernel);
                    hash.Add(matrixConvolutionImageFilter.Gain);
                    hash.Add(matrixConvolutionImageFilter.Bias);
                    hash.Add(matrixConvolutionImageFilter.KernelOffset);
                    hash.Add(matrixConvolutionImageFilter.TileMode);
                    hash.Add(matrixConvolutionImageFilter.ConvolveAlpha);
                    hash.Add(matrixConvolutionImageFilter.Clip);
                    if (!TryGetImageFilterRevision(matrixConvolutionImageFilter.Input, visited, out var matrixInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(matrixInputRevision);
                    break;
                case MergeImageFilter mergeImageFilter:
                    hash.Add(mergeImageFilter.Clip);
                    if (mergeImageFilter.Filters is null)
                    {
                        hash.Add(0);
                        break;
                    }
                    hash.Add(mergeImageFilter.Filters.Length);
                    for (var i = 0; i < mergeImageFilter.Filters.Length; i++)
                    {
                        if (!TryGetImageFilterRevision(mergeImageFilter.Filters[i], visited, out var mergeFilterRevision))
                        {
                            revision = 0;
                            return false;
                        }
                        hash.Add(mergeFilterRevision);
                    }
                    break;
                case OffsetImageFilter offsetImageFilter:
                    hash.Add(offsetImageFilter.Dx);
                    hash.Add(offsetImageFilter.Dy);
                    hash.Add(offsetImageFilter.Clip);
                    if (!TryGetImageFilterRevision(offsetImageFilter.Input, visited, out var offsetInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(offsetInputRevision);
                    break;
                case PaintImageFilter paintImageFilter:
                    hash.Add(paintImageFilter.Clip);
                    if (paintImageFilter.Paint is not { } nestedPaint ||
                        !TryGetPaintRevision(nestedPaint, visited, out var nestedPaintRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(nestedPaintRevision);
                    break;
                case ShaderImageFilter shaderImageFilter:
                    hash.Add(shaderImageFilter.Dither);
                    hash.Add(shaderImageFilter.Clip);
                    if (!TryGetShaderRevision(shaderImageFilter.Shader, visited, out var shaderImageFilterRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(shaderImageFilterRevision);
                    break;
                case PictureImageFilter pictureImageFilter:
                    hash.Add(pictureImageFilter.Clip);
                    if (!TryGetPictureRevision(pictureImageFilter.Picture, visited, out var filterPictureRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(filterPictureRevision);
                    break;
                case PointLitDiffuseImageFilter pointLitDiffuseImageFilter:
                    hash.Add(pointLitDiffuseImageFilter.Location);
                    hash.Add(pointLitDiffuseImageFilter.LightColor);
                    hash.Add(pointLitDiffuseImageFilter.SurfaceScale);
                    hash.Add(pointLitDiffuseImageFilter.Kd);
                    hash.Add(pointLitDiffuseImageFilter.Clip);
                    if (!TryGetImageFilterRevision(pointLitDiffuseImageFilter.Input, visited, out var pointDiffuseInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(pointDiffuseInputRevision);
                    break;
                case PointLitSpecularImageFilter pointLitSpecularImageFilter:
                    hash.Add(pointLitSpecularImageFilter.Location);
                    hash.Add(pointLitSpecularImageFilter.LightColor);
                    hash.Add(pointLitSpecularImageFilter.SurfaceScale);
                    hash.Add(pointLitSpecularImageFilter.Ks);
                    hash.Add(pointLitSpecularImageFilter.Shininess);
                    hash.Add(pointLitSpecularImageFilter.Clip);
                    if (!TryGetImageFilterRevision(pointLitSpecularImageFilter.Input, visited, out var pointSpecularInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(pointSpecularInputRevision);
                    break;
                case SpotLitDiffuseImageFilter spotLitDiffuseImageFilter:
                    hash.Add(spotLitDiffuseImageFilter.Location);
                    hash.Add(spotLitDiffuseImageFilter.Target);
                    hash.Add(spotLitDiffuseImageFilter.SpecularExponent);
                    hash.Add(spotLitDiffuseImageFilter.CutoffAngle);
                    hash.Add(spotLitDiffuseImageFilter.LightColor);
                    hash.Add(spotLitDiffuseImageFilter.SurfaceScale);
                    hash.Add(spotLitDiffuseImageFilter.Kd);
                    hash.Add(spotLitDiffuseImageFilter.Clip);
                    if (!TryGetImageFilterRevision(spotLitDiffuseImageFilter.Input, visited, out var spotDiffuseInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(spotDiffuseInputRevision);
                    break;
                case SpotLitSpecularImageFilter spotLitSpecularImageFilter:
                    hash.Add(spotLitSpecularImageFilter.Location);
                    hash.Add(spotLitSpecularImageFilter.Target);
                    hash.Add(spotLitSpecularImageFilter.SpecularExponent);
                    hash.Add(spotLitSpecularImageFilter.CutoffAngle);
                    hash.Add(spotLitSpecularImageFilter.LightColor);
                    hash.Add(spotLitSpecularImageFilter.SurfaceScale);
                    hash.Add(spotLitSpecularImageFilter.Ks);
                    hash.Add(spotLitSpecularImageFilter.Shininess);
                    hash.Add(spotLitSpecularImageFilter.Clip);
                    if (!TryGetImageFilterRevision(spotLitSpecularImageFilter.Input, visited, out var spotSpecularInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(spotSpecularInputRevision);
                    break;
                case TileImageFilter tileImageFilter:
                    hash.Add(tileImageFilter.Src);
                    hash.Add(tileImageFilter.Dst);
                    if (!TryGetImageFilterRevision(tileImageFilter.Input, visited, out var tileInputRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(tileInputRevision);
                    break;
                default:
                    revision = 0;
                    return false;
            }

            revision = hash.ToRevision();
            return true;
        }
        finally
        {
            visited.Remove(imageFilter);
        }
    }

    private static bool TryGetPictureRevision(ShimSkiaSharp.SKPicture? picture, HashSet<object> visited, out int revision)
    {
        using var processingScope = SvgProcessingLimits.Enter("render resource traversal");
        if (picture is null)
        {
            revision = 0;
            return true;
        }

        if (!visited.Add(picture))
        {
            revision = 0;
            return false;
        }

        try
        {
            var hash = new RevisionBuilder();
            hash.Add(picture.CullRect);

            if (picture.Commands is null)
            {
                hash.Add(0);
            }
            else
            {
                hash.Add(picture.Commands.Count);
                for (var i = 0; i < picture.Commands.Count; i++)
                {
                    if (!TryGetCanvasCommandRevision(picture.Commands[i], visited, out var commandRevision))
                    {
                        revision = 0;
                        return false;
                    }

                    hash.Add(commandRevision);
                }
            }

            revision = hash.ToRevision();
            return true;
        }
        finally
        {
            visited.Remove(picture);
        }
    }

    private static bool TryGetCanvasCommandRevision(CanvasCommand command, HashSet<object> visited, out int revision)
    {
        var hash = new RevisionBuilder();
        hash.Add(command.GetType());

        switch (command)
        {
            case ClipPathCanvasCommand clipPathCanvasCommand:
                hash.Add(clipPathCanvasCommand.Operation);
                hash.Add(clipPathCanvasCommand.Antialias);
                if (!TryGetClipPathRevision(clipPathCanvasCommand.ClipPath, visited, out var clipPathRevision))
                {
                    revision = 0;
                    return false;
                }
                hash.Add(clipPathRevision);
                break;
            case ClipRectCanvasCommand clipRectCanvasCommand:
                hash.Add(clipRectCanvasCommand.Rect);
                hash.Add(clipRectCanvasCommand.Operation);
                hash.Add(clipRectCanvasCommand.Antialias);
                break;
            case DrawImageCanvasCommand drawImageCanvasCommand:
                hash.Add(drawImageCanvasCommand.Image is null ? 0 : GetImageRevision(drawImageCanvasCommand.Image));
                hash.Add(drawImageCanvasCommand.Source);
                hash.Add(drawImageCanvasCommand.Dest);
                hash.Add(drawImageCanvasCommand.Sampling);
                if (!TryAddPaintRevision(ref hash, drawImageCanvasCommand.Paint, visited))
                {
                    revision = 0;
                    return false;
                }
                break;
            case DrawPictureCanvasCommand drawPictureCanvasCommand:
                if (!TryGetPictureRevision(drawPictureCanvasCommand.Picture, visited, out var nestedPictureRevision))
                {
                    revision = 0;
                    return false;
                }
                hash.Add(nestedPictureRevision);
                break;
            case DrawPathCanvasCommand drawPathCanvasCommand:
                hash.Add(drawPathCanvasCommand.Path is null ? 0 : GetPathRevision(drawPathCanvasCommand.Path));
                if (!TryAddPaintRevision(ref hash, drawPathCanvasCommand.Paint, visited))
                {
                    revision = 0;
                    return false;
                }
                break;
            case DrawPositionedTextRunCanvasCommand drawPositionedTextRunCanvasCommand:
                hash.Add(drawPositionedTextRunCanvasCommand.Fragments?.Count ?? 0);
                if (drawPositionedTextRunCanvasCommand.Fragments is { } fragments)
                {
                    for (var i = 0; i < fragments.Count; i++)
                    {
                        var fragment = fragments[i];
                        hash.Add(fragment.Text);
                        hash.Add(fragment.Point);
                        hash.Add(fragment.RotationDegrees);
                        hash.Add(fragment.ScaleX);
                        hash.Add(fragment.ScaleOriginX);
                    }
                }

                hash.Add(drawPositionedTextRunCanvasCommand.TextAlign);
                if (!TryAddPaintRevision(ref hash, drawPositionedTextRunCanvasCommand.Paint, visited) ||
                    !TryGetFontRevision(drawPositionedTextRunCanvasCommand.Font, visited, out var drawPositionedTextRunFontRevision))
                {
                    revision = 0;
                    return false;
                }
                hash.Add(drawPositionedTextRunFontRevision);
                break;
            case DrawTextBlobCanvasCommand drawTextBlobCanvasCommand:
                hash.Add(drawTextBlobCanvasCommand.X);
                hash.Add(drawTextBlobCanvasCommand.Y);
                if (!TryGetTextBlobRevision(drawTextBlobCanvasCommand.TextBlob, visited, out var textBlobRevision) ||
                    !TryAddPaintRevision(ref hash, drawTextBlobCanvasCommand.Paint, visited))
                {
                    revision = 0;
                    return false;
                }
                hash.Add(textBlobRevision);
                break;
            case DrawTextCanvasCommand drawTextCanvasCommand:
                hash.Add(drawTextCanvasCommand.Text);
                hash.Add(drawTextCanvasCommand.X);
                hash.Add(drawTextCanvasCommand.Y);
                hash.Add(drawTextCanvasCommand.TextAlign);
                if (!TryAddPaintRevision(ref hash, drawTextCanvasCommand.Paint, visited) ||
                    !TryGetFontRevision(drawTextCanvasCommand.Font, visited, out var drawTextFontRevision))
                {
                    revision = 0;
                    return false;
                }
                hash.Add(drawTextFontRevision);
                break;
            case DrawTextOnPathCanvasCommand drawTextOnPathCanvasCommand:
                hash.Add(drawTextOnPathCanvasCommand.Text);
                hash.Add(drawTextOnPathCanvasCommand.Path is null ? 0 : GetPathRevision(drawTextOnPathCanvasCommand.Path));
                hash.Add(drawTextOnPathCanvasCommand.HOffset);
                hash.Add(drawTextOnPathCanvasCommand.VOffset);
                hash.Add(drawTextOnPathCanvasCommand.TextAlign);
                if (!TryAddPaintRevision(ref hash, drawTextOnPathCanvasCommand.Paint, visited) ||
                    !TryGetFontRevision(drawTextOnPathCanvasCommand.Font, visited, out var drawTextOnPathFontRevision))
                {
                    revision = 0;
                    return false;
                }
                hash.Add(drawTextOnPathFontRevision);
                break;
            case RestoreCanvasCommand restoreCanvasCommand:
                hash.Add(restoreCanvasCommand.Count);
                break;
            case SaveCanvasCommand saveCanvasCommand:
                hash.Add(saveCanvasCommand.Count);
                break;
            case SaveLayerCanvasCommand saveLayerCanvasCommand:
                hash.Add(saveLayerCanvasCommand.Count);
                hash.Add(saveLayerCanvasCommand.Bounds);
                if (!TryAddPaintRevision(ref hash, saveLayerCanvasCommand.Paint, visited))
                {
                    revision = 0;
                    return false;
                }
                break;
            case SetMatrixCanvasCommand setMatrixCanvasCommand:
                hash.Add(setMatrixCanvasCommand.DeltaMatrix);
                hash.Add(setMatrixCanvasCommand.TotalMatrix);
                break;
            default:
                revision = 0;
                return false;
        }

        revision = hash.ToRevision();
        return true;
    }
}

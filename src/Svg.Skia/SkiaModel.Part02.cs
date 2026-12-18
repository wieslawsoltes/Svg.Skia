using System;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.Skia.TypefaceProviders;

namespace Svg.Skia;

public partial class SkiaModel
{

    private SkiaSharp.SKImageFilter? CreatePaint(SKPaint skPaint, SKRect? skCropRect = null)
    {
        if (skPaint.Shader is null && skPaint.Color is null)
        {
            return null;
        }

        var skShader = skPaint.Shader is null
            ? SkiaSharp.SKShader.CreateColor(ToSKColor(skPaint.Color!.Value), Settings.Srgb)
            : GetRenderShader(skPaint.Shader);

        if (skShader is null)
        {
            return null;
        }

        if (skCropRect == null)
        {
            var skImageFilter = SkiaSharp.SKImageFilter.CreateShader(skShader, skPaint.IsDither);
            return skImageFilter;
        }
        else
        {
            var skImageFilter = SkiaSharp.SKImageFilter.CreateShader(skShader, skPaint.IsDither, ToSKRect(skCropRect.Value));
            return skImageFilter;
        }
    }

    public SkiaSharp.SKImageFilter? ToSKImageFilter(SKImageFilter? imageFilter)
    {
        using var processingScope = SvgProcessingLimits.Enter("native picture conversion");
        switch (imageFilter)
        {
            case ArithmeticImageFilter arithmeticImageFilter:
                {
                    if (arithmeticImageFilter.Background is null)
                    {
                        return null;
                    }

                    return arithmeticImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateArithmetic(
                            arithmeticImageFilter.K1,
                            arithmeticImageFilter.K2,
                            arithmeticImageFilter.K3,
                            arithmeticImageFilter.K4,
                            arithmeticImageFilter.EforcePMColor,
                            GetRenderImageFilter(arithmeticImageFilter.Background),
                            GetRenderImageFilter(arithmeticImageFilter.Foreground),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateArithmetic(
                            arithmeticImageFilter.K1,
                            arithmeticImageFilter.K2,
                            arithmeticImageFilter.K3,
                            arithmeticImageFilter.K4,
                            arithmeticImageFilter.EforcePMColor,
                            GetRenderImageFilter(arithmeticImageFilter.Background),
                            GetRenderImageFilter(arithmeticImageFilter.Foreground));
                }
            case BlendModeImageFilter blendModeImageFilter:
                {
                    if (blendModeImageFilter.Background is null)
                    {
                        return null;
                    }

                    return blendModeImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateBlendMode(
                            ToSKBlendMode(blendModeImageFilter.Mode),
                            GetRenderImageFilter(blendModeImageFilter.Background),
                            GetRenderImageFilter(blendModeImageFilter.Foreground),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateBlendMode(
                            ToSKBlendMode(blendModeImageFilter.Mode),
                            GetRenderImageFilter(blendModeImageFilter.Background),
                            GetRenderImageFilter(blendModeImageFilter.Foreground));
                }
            case BlurImageFilter blurImageFilter:
                {
                    return blurImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateBlur(
                            blurImageFilter.SigmaX,
                            blurImageFilter.SigmaY,
                            SkiaSharp.SKShaderTileMode.Decal,
                            GetRenderImageFilter(blurImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateBlur(
                            blurImageFilter.SigmaX,
                            blurImageFilter.SigmaY,
                            SkiaSharp.SKShaderTileMode.Decal,
                            GetRenderImageFilter(blurImageFilter.Input));
                }
            case ColorFilterImageFilter colorFilterImageFilter:
                {
                    if (colorFilterImageFilter.ColorFilter is null ||
                        GetRenderColorFilter(colorFilterImageFilter.ColorFilter) is not { } colorFilter)
                    {
                        return null;
                    }

                    return colorFilterImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateColorFilter(
                            colorFilter,
                            GetRenderImageFilter(colorFilterImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateColorFilter(
                            colorFilter,
                            GetRenderImageFilter(colorFilterImageFilter.Input));
                }
            case DilateImageFilter dilateImageFilter:
                {
                    return dilateImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateDilate(
                            dilateImageFilter.RadiusX,
                            dilateImageFilter.RadiusY,
                            GetRenderImageFilter(dilateImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateDilate(
                            dilateImageFilter.RadiusX,
                            dilateImageFilter.RadiusY,
                            GetRenderImageFilter(dilateImageFilter.Input));
                }
            case DisplacementMapEffectImageFilter displacementMapEffectImageFilter:
                {
                    if (displacementMapEffectImageFilter.Displacement is null ||
                        GetRenderImageFilter(displacementMapEffectImageFilter.Displacement) is not { } displacement)
                    {
                        return null;
                    }

                    return displacementMapEffectImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateDisplacementMapEffect(
                            ToSKColorChannel(displacementMapEffectImageFilter.XChannelSelector),
                            ToSKColorChannel(displacementMapEffectImageFilter.YChannelSelector),
                            displacementMapEffectImageFilter.Scale,
                            displacement,
                            GetRenderImageFilter(displacementMapEffectImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateDisplacementMapEffect(
                            ToSKColorChannel(displacementMapEffectImageFilter.XChannelSelector),
                            ToSKColorChannel(displacementMapEffectImageFilter.YChannelSelector),
                            displacementMapEffectImageFilter.Scale,
                            displacement,
                            GetRenderImageFilter(displacementMapEffectImageFilter.Input));
                }
            case DistantLitDiffuseImageFilter distantLitDiffuseImageFilter:
                {
                    return distantLitDiffuseImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateDistantLitDiffuse(
                            ToSKPoint3(distantLitDiffuseImageFilter.Direction),
                            ToSKColor(distantLitDiffuseImageFilter.LightColor),
                            distantLitDiffuseImageFilter.SurfaceScale,
                            distantLitDiffuseImageFilter.Kd,
                            GetRenderImageFilter(distantLitDiffuseImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateDistantLitDiffuse(
                            ToSKPoint3(distantLitDiffuseImageFilter.Direction),
                            ToSKColor(distantLitDiffuseImageFilter.LightColor),
                            distantLitDiffuseImageFilter.SurfaceScale,
                            distantLitDiffuseImageFilter.Kd,
                            GetRenderImageFilter(distantLitDiffuseImageFilter.Input));
                }
            case DistantLitSpecularImageFilter distantLitSpecularImageFilter:
                {
                    return distantLitSpecularImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateDistantLitSpecular(
                            ToSKPoint3(distantLitSpecularImageFilter.Direction),
                            ToSKColor(distantLitSpecularImageFilter.LightColor),
                            distantLitSpecularImageFilter.SurfaceScale,
                            distantLitSpecularImageFilter.Ks,
                            distantLitSpecularImageFilter.Shininess,
                            GetRenderImageFilter(distantLitSpecularImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateDistantLitSpecular(
                            ToSKPoint3(distantLitSpecularImageFilter.Direction),
                            ToSKColor(distantLitSpecularImageFilter.LightColor),
                            distantLitSpecularImageFilter.SurfaceScale,
                            distantLitSpecularImageFilter.Ks,
                            distantLitSpecularImageFilter.Shininess,
                            GetRenderImageFilter(distantLitSpecularImageFilter.Input));
                }
            case ErodeImageFilter erodeImageFilter:
                {
                    return erodeImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateErode(
                            erodeImageFilter.RadiusX,
                            erodeImageFilter.RadiusY,
                            GetRenderImageFilter(erodeImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateErode(
                            erodeImageFilter.RadiusX,
                            erodeImageFilter.RadiusY,
                            GetRenderImageFilter(erodeImageFilter.Input));
                }
            case ImageImageFilter imageImageFilter:
                {
                    if (imageImageFilter.Image is null ||
                        GetRenderImage(imageImageFilter.Image) is not { } image)
                    {
                        return null;
                    }

                    return SkiaSharp.SKImageFilter.CreateImage(
                        image,
                        ToSKRect(imageImageFilter.Src),
                        ToSKRect(imageImageFilter.Dst),
                        ToSKSamplingOptions(imageImageFilter.FilterQuality));
                }
            case MatrixConvolutionImageFilter matrixConvolutionImageFilter:
                {
                    if (matrixConvolutionImageFilter.Kernel is null)
                    {
                        return null;
                    }

                    return matrixConvolutionImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateMatrixConvolution(
                            ToSKSizeI(matrixConvolutionImageFilter.KernelSize),
                            matrixConvolutionImageFilter.Kernel,
                            matrixConvolutionImageFilter.Gain,
                            matrixConvolutionImageFilter.Bias,
                            ToSKPointI(matrixConvolutionImageFilter.KernelOffset),
                            ToSKShaderTileMode(matrixConvolutionImageFilter.TileMode),
                            matrixConvolutionImageFilter.ConvolveAlpha,
                            GetRenderImageFilter(matrixConvolutionImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateMatrixConvolution(
                            ToSKSizeI(matrixConvolutionImageFilter.KernelSize),
                            matrixConvolutionImageFilter.Kernel,
                            matrixConvolutionImageFilter.Gain,
                            matrixConvolutionImageFilter.Bias,
                            ToSKPointI(matrixConvolutionImageFilter.KernelOffset),
                            ToSKShaderTileMode(matrixConvolutionImageFilter.TileMode),
                            matrixConvolutionImageFilter.ConvolveAlpha,
                            GetRenderImageFilter(matrixConvolutionImageFilter.Input));
                }
            case MergeImageFilter mergeImageFilter:
                {
                    if (mergeImageFilter.Filters is null)
                    {
                        return null;
                    }

                    return mergeImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateMerge(
                            ToSKImageFilters(mergeImageFilter.Filters),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateMerge(
                            ToSKImageFilters(mergeImageFilter.Filters));
                }
            case OffsetImageFilter offsetImageFilter:
                {
                    return offsetImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateOffset(
                            offsetImageFilter.Dx,
                            offsetImageFilter.Dy,
                            GetRenderImageFilter(offsetImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateOffset(
                            offsetImageFilter.Dx,
                            offsetImageFilter.Dy,
                            GetRenderImageFilter(offsetImageFilter.Input));
                }
            case PaintImageFilter paintImageFilter:
                {
                    if (paintImageFilter.Paint is null)
                    {
                        return null;
                    }

                    return paintImageFilter.Clip is { } clip
                        ? CreatePaint(paintImageFilter.Paint, clip)
                        : CreatePaint(paintImageFilter.Paint);
                }
            case ShaderImageFilter shaderImageFilter:
                {
                    if (shaderImageFilter.Shader is null ||
                        GetRenderShader(shaderImageFilter.Shader) is not { } shader)
                    {
                        return null;
                    }

                    return shaderImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateShader(
                            shader,
                            shaderImageFilter.Dither,
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateShader(
                            shader,
                            shaderImageFilter.Dither);
                }
            case PictureImageFilter pictureImageFilter:
                {
                    if (pictureImageFilter.Picture is null ||
                        GetRenderPicture(pictureImageFilter.Picture) is not { } picture)
                    {
                        return null;
                    }

                    return SkiaSharp.SKImageFilter.CreatePicture(
                        picture,
                        ToSKRect(pictureImageFilter.Clip ?? pictureImageFilter.Picture.CullRect));
                }
            case PointLitDiffuseImageFilter pointLitDiffuseImageFilter:
                {
                    return pointLitDiffuseImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreatePointLitDiffuse(
                            ToSKPoint3(pointLitDiffuseImageFilter.Location),
                            ToSKColor(pointLitDiffuseImageFilter.LightColor),
                            pointLitDiffuseImageFilter.SurfaceScale,
                            pointLitDiffuseImageFilter.Kd,
                            GetRenderImageFilter(pointLitDiffuseImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreatePointLitDiffuse(
                            ToSKPoint3(pointLitDiffuseImageFilter.Location),
                            ToSKColor(pointLitDiffuseImageFilter.LightColor),
                            pointLitDiffuseImageFilter.SurfaceScale,
                            pointLitDiffuseImageFilter.Kd,
                            GetRenderImageFilter(pointLitDiffuseImageFilter.Input));
                }
            case PointLitSpecularImageFilter pointLitSpecularImageFilter:
                {
                    return pointLitSpecularImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreatePointLitSpecular(
                            ToSKPoint3(pointLitSpecularImageFilter.Location),
                            ToSKColor(pointLitSpecularImageFilter.LightColor),
                            pointLitSpecularImageFilter.SurfaceScale,
                            pointLitSpecularImageFilter.Ks,
                            pointLitSpecularImageFilter.Shininess,
                            GetRenderImageFilter(pointLitSpecularImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreatePointLitSpecular(
                            ToSKPoint3(pointLitSpecularImageFilter.Location),
                            ToSKColor(pointLitSpecularImageFilter.LightColor),
                            pointLitSpecularImageFilter.SurfaceScale,
                            pointLitSpecularImageFilter.Ks,
                            pointLitSpecularImageFilter.Shininess,
                            GetRenderImageFilter(pointLitSpecularImageFilter.Input));
                }
            case SpotLitDiffuseImageFilter spotLitDiffuseImageFilter:
                {
                    return spotLitDiffuseImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateSpotLitDiffuse(
                            ToSKPoint3(spotLitDiffuseImageFilter.Location),
                            ToSKPoint3(spotLitDiffuseImageFilter.Target),
                            spotLitDiffuseImageFilter.SpecularExponent,
                            spotLitDiffuseImageFilter.CutoffAngle,
                            ToSKColor(spotLitDiffuseImageFilter.LightColor),
                            spotLitDiffuseImageFilter.SurfaceScale,
                            spotLitDiffuseImageFilter.Kd,
                            GetRenderImageFilter(spotLitDiffuseImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateSpotLitDiffuse(
                            ToSKPoint3(spotLitDiffuseImageFilter.Location),
                            ToSKPoint3(spotLitDiffuseImageFilter.Target),
                            spotLitDiffuseImageFilter.SpecularExponent,
                            spotLitDiffuseImageFilter.CutoffAngle,
                            ToSKColor(spotLitDiffuseImageFilter.LightColor),
                            spotLitDiffuseImageFilter.SurfaceScale,
                            spotLitDiffuseImageFilter.Kd,
                            GetRenderImageFilter(spotLitDiffuseImageFilter.Input));
                }
            case SpotLitSpecularImageFilter spotLitSpecularImageFilter:
                {
                    return spotLitSpecularImageFilter.Clip is { } clip
                        ? SkiaSharp.SKImageFilter.CreateSpotLitSpecular(
                            ToSKPoint3(spotLitSpecularImageFilter.Location),
                            ToSKPoint3(spotLitSpecularImageFilter.Target),
                            spotLitSpecularImageFilter.SpecularExponent,
                            spotLitSpecularImageFilter.CutoffAngle,
                            ToSKColor(spotLitSpecularImageFilter.LightColor),
                            spotLitSpecularImageFilter.SurfaceScale,
                            spotLitSpecularImageFilter.Ks,
                            spotLitSpecularImageFilter.Shininess,
                            GetRenderImageFilter(spotLitSpecularImageFilter.Input),
                            ToSKRect(clip))
                        : SkiaSharp.SKImageFilter.CreateSpotLitSpecular(
                            ToSKPoint3(spotLitSpecularImageFilter.Location),
                            ToSKPoint3(spotLitSpecularImageFilter.Target),
                            spotLitSpecularImageFilter.SpecularExponent,
                            spotLitSpecularImageFilter.CutoffAngle,
                            ToSKColor(spotLitSpecularImageFilter.LightColor),
                            spotLitSpecularImageFilter.SurfaceScale,
                            spotLitSpecularImageFilter.Ks,
                            spotLitSpecularImageFilter.Shininess,
                            GetRenderImageFilter(spotLitSpecularImageFilter.Input));
                }
            case TileImageFilter tileImageFilter:
                {
                    return SkiaSharp.SKImageFilter.CreateTile(
                        ToSKRect(tileImageFilter.Src),
                        ToSKRect(tileImageFilter.Dst),
                        GetRenderImageFilter(tileImageFilter.Input));
                }
            default:
                {
                    return null;
                }
        }
    }

    public SkiaSharp.SKImageFilter[]? ToSKImageFilters(SKImageFilter[]? imageFilters)
    {
        if (imageFilters is null)
        {
            return null;
        }

        var skImageFilters = new SkiaSharp.SKImageFilter[imageFilters.Length];

        for (var i = 0; i < imageFilters.Length; i++)
        {
            var imageFilter = imageFilters[i];
            var skImageFilter = GetRenderImageFilter(imageFilter);
            if (skImageFilter is { })
            {
                skImageFilters[i] = skImageFilter;
            }
        }

        return skImageFilters;
    }

    public SkiaSharp.SKPathEffect? ToSKPathEffect(SKPathEffect? pathEffect)
    {
        switch (pathEffect)
        {
            case DashPathEffect dashPathEffect:
                {
                    return SkiaSharp.SKPathEffect.CreateDash(
                        dashPathEffect.Intervals,
                        dashPathEffect.Phase);
                }
            default:
                {
                    return null;
                }
        }
    }

    public SkiaSharp.SKBlendMode ToSKBlendMode(SKBlendMode blendMode)
    {
        return blendMode switch
        {
            SKBlendMode.Clear => SkiaSharp.SKBlendMode.Clear,
            SKBlendMode.Src => SkiaSharp.SKBlendMode.Src,
            SKBlendMode.Dst => SkiaSharp.SKBlendMode.Dst,
            SKBlendMode.SrcOver => SkiaSharp.SKBlendMode.SrcOver,
            SKBlendMode.DstOver => SkiaSharp.SKBlendMode.DstOver,
            SKBlendMode.SrcIn => SkiaSharp.SKBlendMode.SrcIn,
            SKBlendMode.DstIn => SkiaSharp.SKBlendMode.DstIn,
            SKBlendMode.SrcOut => SkiaSharp.SKBlendMode.SrcOut,
            SKBlendMode.DstOut => SkiaSharp.SKBlendMode.DstOut,
            SKBlendMode.SrcATop => SkiaSharp.SKBlendMode.SrcATop,
            SKBlendMode.DstATop => SkiaSharp.SKBlendMode.DstATop,
            SKBlendMode.Xor => SkiaSharp.SKBlendMode.Xor,
            SKBlendMode.Plus => SkiaSharp.SKBlendMode.Plus,
            SKBlendMode.Modulate => SkiaSharp.SKBlendMode.Modulate,
            SKBlendMode.Screen => SkiaSharp.SKBlendMode.Screen,
            SKBlendMode.Overlay => SkiaSharp.SKBlendMode.Overlay,
            SKBlendMode.Darken => SkiaSharp.SKBlendMode.Darken,
            SKBlendMode.Lighten => SkiaSharp.SKBlendMode.Lighten,
            SKBlendMode.ColorDodge => SkiaSharp.SKBlendMode.ColorDodge,
            SKBlendMode.ColorBurn => SkiaSharp.SKBlendMode.ColorBurn,
            SKBlendMode.HardLight => SkiaSharp.SKBlendMode.HardLight,
            SKBlendMode.SoftLight => SkiaSharp.SKBlendMode.SoftLight,
            SKBlendMode.Difference => SkiaSharp.SKBlendMode.Difference,
            SKBlendMode.Exclusion => SkiaSharp.SKBlendMode.Exclusion,
            SKBlendMode.Multiply => SkiaSharp.SKBlendMode.Multiply,
            SKBlendMode.Hue => SkiaSharp.SKBlendMode.Hue,
            SKBlendMode.Saturation => SkiaSharp.SKBlendMode.Saturation,
            SKBlendMode.Color => SkiaSharp.SKBlendMode.Color,
            SKBlendMode.Luminosity => SkiaSharp.SKBlendMode.Luminosity,
            _ => SkiaSharp.SKBlendMode.SrcOver
        };
    }

    public SkiaSharp.SKSamplingOptions ToSKSamplingOptions(SKFilterQuality filterQuality)
    {
        return filterQuality switch
        {
            SKFilterQuality.None => new SkiaSharp.SKSamplingOptions(SkiaSharp.SKFilterMode.Nearest, SkiaSharp.SKMipmapMode.None),
            SKFilterQuality.Low => new SkiaSharp.SKSamplingOptions(SkiaSharp.SKFilterMode.Linear, SkiaSharp.SKMipmapMode.None),
            SKFilterQuality.Medium => new SkiaSharp.SKSamplingOptions(SkiaSharp.SKFilterMode.Linear, SkiaSharp.SKMipmapMode.Linear),
            SKFilterQuality.High => new SkiaSharp.SKSamplingOptions(SkiaSharp.SKCubicResampler.Mitchell),
            _ => SkiaSharp.SKSamplingOptions.Default
        };
    }

    private static SkiaSharp.SKSamplingOptions ToSKSamplingOptions(SKSamplingOptions samplingOptions)
    {
        if (samplingOptions.UseCubic)
        {
            return new SkiaSharp.SKSamplingOptions(
                new SkiaSharp.SKCubicResampler(
                    samplingOptions.Cubic.B,
                    samplingOptions.Cubic.C));
        }

        return new SkiaSharp.SKSamplingOptions(
            (SkiaSharp.SKFilterMode)(int)samplingOptions.Filter,
            (SkiaSharp.SKMipmapMode)(int)samplingOptions.Mipmap);
    }

    public SkiaSharp.SKFont ToSKFont(SKPaint paint)
    {
        var typefaceResolution = ResolveSKTypeface(paint.Typeface);
        var skFont = new SkiaSharp.SKFont(typefaceResolution.Typeface, paint.TextSize)
        {
            Edging = ToSKFontEdging(paint),
            Subpixel = paint.SubpixelText
        };

        ApplyTypefaceAdjustments(paint.Typeface, skFont, typefaceResolution.SuppressSyntheticBold);
        return skFont;
    }

    public SkiaSharp.SKFont? ToSKFont(SKFont? font)
    {
        if (font is null)
        {
            return null;
        }

        var typefaceResolution = ResolveSKTypeface(font.Typeface);
        var skFont = new SkiaSharp.SKFont(typefaceResolution.Typeface, font.Size, font.ScaleX, font.SkewX)
        {
            Edging = ToSKFontEdging(font.Edging),
            Subpixel = font.Subpixel,
            Embolden = font.Embolden
        };

        ApplyTypefaceAdjustments(font.Typeface, skFont, typefaceResolution.SuppressSyntheticBold);
        return skFont;
    }

    public SkiaSharp.SKPaint? ToSKPaint(SKPaint? paint)
    {
        using var processingScope = SvgProcessingLimits.Enter("native picture conversion");
        if (paint is null)
        {
            return null;
        }

        var style = ToSKPaintStyle(paint.Style);
        var strokeCap = ToSKStrokeCap(paint.StrokeCap);
        var strokeJoin = ToSKStrokeJoin(paint.StrokeJoin);
        var color = paint.Color is null
            ? SkiaSharp.SKColor.Empty :
            ToSKColor(paint.Color.Value);
        var shader = ToSKShader(paint.Shader);
        var colorFilter = ToSKColorFilter(paint.ColorFilter);
        var imageFilter = ToSKImageFilter(paint.ImageFilter);
        var pathEffect = ToSKPathEffect(paint.PathEffect);
        var blendMode = ToSKBlendMode(paint.BlendMode);
        var skPaint = new SkiaSharp.SKPaint
        {
            Style = style,
            IsAntialias = paint.IsAntialias,
            StrokeWidth = paint.StrokeWidth,
            StrokeCap = strokeCap,
            StrokeJoin = strokeJoin,
            StrokeMiter = paint.StrokeMiter,
            Color = color,
            Shader = shader,
            ColorFilter = colorFilter,
            ImageFilter = imageFilter,
            PathEffect = pathEffect,
            BlendMode = blendMode
        };

        return skPaint;
    }
}

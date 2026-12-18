using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using ShimSkiaSharp;

namespace Svg.CodeGen.Skia;

public static partial class SkiaCSharpModelExtensions
{

    public static void ToSKImageFilter(this SKImageFilter? imageFilter, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterImageFilter = counter.ImageFilter;

        switch (imageFilter)
        {
            case ArithmeticImageFilter arithmeticImageFilter:
                {
                    if (arithmeticImageFilter.Background is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                        return;
                    }

                    var counterImageFilterBackground = ++counter.ImageFilter;
                    if (arithmeticImageFilter.Background is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterBackground} = default(SKImageFilter);");
                    }
                    else
                    {
                        arithmeticImageFilter.Background.ToSKImageFilter(counter, sb, indent);
                    }

                    var counterImageFilterForeground = ++counter.ImageFilter;
                    if (arithmeticImageFilter.Foreground is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterBackground} = default(SKImageFilter);");
                    }
                    else
                    {
                        arithmeticImageFilter.Foreground.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateArithmetic(");
                    sb.AppendLine($"{indent}    {arithmeticImageFilter.K1.ToFloatString()},");
                    sb.AppendLine($"{indent}    {arithmeticImageFilter.K2.ToFloatString()},");
                    sb.AppendLine($"{indent}    {arithmeticImageFilter.K3.ToFloatString()},");
                    sb.AppendLine($"{indent}    {arithmeticImageFilter.K4.ToFloatString()},");
                    sb.AppendLine($"{indent}    {arithmeticImageFilter.EforcePMColor.ToBoolString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterBackground},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterForeground},");
                    sb.AppendLine($"{indent}    {arithmeticImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case BlendModeImageFilter blendModeImageFilter:
                {
                    if (blendModeImageFilter.Background is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                        return;
                    }

                    var counterImageFilterBackground = ++counter.ImageFilter;
                    if (blendModeImageFilter.Background is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterBackground} = default(SKImageFilter);");
                    }
                    else
                    {
                        blendModeImageFilter.Background.ToSKImageFilter(counter, sb, indent);
                    }

                    var counterImageFilterForeground = ++counter.ImageFilter;
                    if (blendModeImageFilter.Foreground is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterBackground} = default(SKImageFilter);");
                    }
                    else
                    {
                        blendModeImageFilter.Foreground.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateBlendMode(");
                    sb.AppendLine($"{indent}    {blendModeImageFilter.Mode.ToSKBlendMode()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterBackground},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterForeground},");
                    sb.AppendLine($"{indent}    {blendModeImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case BlurImageFilter blurImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (blurImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        blurImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateBlur(");
                    sb.AppendLine($"{indent}    {blurImageFilter.SigmaX.ToFloatString()},");
                    sb.AppendLine($"{indent}    {blurImageFilter.SigmaY.ToFloatString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {blurImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case ColorFilterImageFilter colorFilterImageFilter:
                {
                    if (colorFilterImageFilter.ColorFilter is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                        return;
                    }

                    var counterColorFilter = ++counter.ColorFilter;
                    colorFilterImageFilter.ColorFilter.ToSKColorFilter(counter, sb, indent);

                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (colorFilterImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        colorFilterImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateColorFilter(");
                    sb.AppendLine($"{indent}    {counter.ColorFilterVarName}{counterColorFilter},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {colorFilterImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case DilateImageFilter dilateImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (dilateImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        dilateImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateDilate(");
                    sb.AppendLine($"{indent}    {dilateImageFilter.RadiusX.ToIntString()},");
                    sb.AppendLine($"{indent}    {dilateImageFilter.RadiusY.ToIntString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {dilateImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case DisplacementMapEffectImageFilter displacementMapEffectImageFilter:
                {
                    if (displacementMapEffectImageFilter.Displacement is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                        return;
                    }

                    var counterImageFilterDisplacement = ++counter.ImageFilter;
                    displacementMapEffectImageFilter.Displacement.ToSKImageFilter(counter, sb, indent);

                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (displacementMapEffectImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        displacementMapEffectImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateDisplacementMapEffect(");
                    sb.AppendLine($"{indent}    {displacementMapEffectImageFilter.XChannelSelector.ToSKColorChannel()},");
                    sb.AppendLine($"{indent}    {displacementMapEffectImageFilter.YChannelSelector.ToSKColorChannel()},");
                    sb.AppendLine($"{indent}    {displacementMapEffectImageFilter.Scale.ToFloatString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterDisplacement},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {displacementMapEffectImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case DistantLitDiffuseImageFilter distantLitDiffuseImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (distantLitDiffuseImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        distantLitDiffuseImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateDistantLitDiffuse(");
                    sb.AppendLine($"{indent}    {distantLitDiffuseImageFilter.Direction.ToSKPoint3()},");
                    sb.AppendLine($"{indent}    {distantLitDiffuseImageFilter.LightColor.ToSKColor()},");
                    sb.AppendLine($"{indent}    {distantLitDiffuseImageFilter.SurfaceScale.ToFloatString()},");
                    sb.AppendLine($"{indent}    {distantLitDiffuseImageFilter.Kd.ToFloatString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {distantLitDiffuseImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case DistantLitSpecularImageFilter distantLitSpecularImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (distantLitSpecularImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        distantLitSpecularImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateDistantLitSpecular(");
                    sb.AppendLine($"{indent}    {distantLitSpecularImageFilter.Direction.ToSKPoint3()},");
                    sb.AppendLine($"{indent}    {distantLitSpecularImageFilter.LightColor.ToSKColor()},");
                    sb.AppendLine($"{indent}    {distantLitSpecularImageFilter.SurfaceScale.ToFloatString()},");
                    sb.AppendLine($"{indent}    {distantLitSpecularImageFilter.Ks.ToFloatString()},");
                    sb.AppendLine($"{indent}    {distantLitSpecularImageFilter.Shininess.ToFloatString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {distantLitSpecularImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case ErodeImageFilter erodeImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (erodeImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        erodeImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateErode(");
                    sb.AppendLine($"{indent}    {erodeImageFilter.RadiusX.ToIntString()},");
                    sb.AppendLine($"{indent}    {erodeImageFilter.RadiusY.ToIntString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {erodeImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case ImageImageFilter imageImageFilter:
                {
                    if (imageImageFilter.Image is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                        return;
                    }

                    var counterImage = ++counter.Image;
                    imageImageFilter.Image.ToSKImage(counter, sb, indent);

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateImage(");
                    sb.AppendLine($"{indent}    {counter.ImageVarName}{counterImage},");
                    sb.AppendLine($"{indent}    {imageImageFilter.Src.ToSKRect()},");
                    sb.AppendLine($"{indent}    {imageImageFilter.Dst.ToSKRect()},");
                    sb.AppendLine($"{indent}    {imageImageFilter.FilterQuality.ToSKSamplingOptions()});");
                    return;
                }
            case MatrixConvolutionImageFilter matrixConvolutionImageFilter:
                {
                    if (matrixConvolutionImageFilter.Kernel is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                        return;
                    }

                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (matrixConvolutionImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        matrixConvolutionImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateMatrixConvolution(");
                    sb.AppendLine($"{indent}    {matrixConvolutionImageFilter.KernelSize.ToSKSizeI()},");
                    sb.AppendLine($"{indent}    {matrixConvolutionImageFilter.Kernel.ToFloatArray()},");
                    sb.AppendLine($"{indent}    {matrixConvolutionImageFilter.Gain.ToFloatString()},");
                    sb.AppendLine($"{indent}    {matrixConvolutionImageFilter.Bias.ToFloatString()},");
                    sb.AppendLine($"{indent}    {matrixConvolutionImageFilter.KernelOffset.ToSKPointI()},");
                    sb.AppendLine($"{indent}    {matrixConvolutionImageFilter.TileMode.ToSKShaderTileMode()},");
                    sb.AppendLine($"{indent}    {matrixConvolutionImageFilter.ConvolveAlpha.ToBoolString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {matrixConvolutionImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case MergeImageFilter mergeImageFilter:
                {
                    if (mergeImageFilter.Filters is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                        return;
                    }

                    var imageFilters = mergeImageFilter.Filters;

                    sb.AppendLine($"{indent}var {counter.ImageFilterVarName}s{counterImageFilter} = new SKImageFilter[{imageFilters.Length}];");

                    for (int i = 0; i < imageFilters.Length; i++)
                    {
                        var imageFilterItem = imageFilters[i];
                        var counterImageFilterItem = ++counter.ImageFilter;
                        if (imageFilterItem is null)
                        {
                            sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterItem} = default(SKImageFilter);");
                        }
                        else
                        {
                            imageFilterItem.ToSKImageFilter(counter, sb, indent);
                        }
                        sb.AppendLine($"{indent}{counter.ImageFilterVarName}s{counterImageFilter}[{i}] = {counter.ImageFilterVarName}{counterImageFilterItem};");
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateMerge(");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}s{counterImageFilter},");
                    sb.AppendLine($"{indent}    {mergeImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case OffsetImageFilter offsetImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (offsetImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        offsetImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateOffset(");
                    sb.AppendLine($"{indent}    {offsetImageFilter.Dx.ToFloatString()},");
                    sb.AppendLine($"{indent}    {offsetImageFilter.Dy.ToFloatString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {offsetImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case PaintImageFilter paintImageFilter:
                {
                    if (paintImageFilter.Paint is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                        return;
                    }

                    var counterPaint = ++counter.Paint;
                    paintImageFilter.Paint.ToSKPaint(counter, sb, indent);

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreatePaint(");
                    sb.AppendLine($"{indent}    {counter.PaintVarName}{counterPaint},");
                    sb.AppendLine($"{indent}    {paintImageFilter.Clip?.ToSKRect() ?? "null"});");

                    // NOTE: Do not dispose created SKTypeface by font manager.
#if USE_DISPOSE_TYPEFACE
                        if (paintImageFilter.Paint.Typeface is { })
                        {
                            sb.AppendLine($"{indent}if ({counter.PaintVarName}{counterPaint}.Typeface != SKTypeface.Default)");
                            sb.AppendLine($"{indent}{{");
                            sb.AppendLine($"{indent}    {counter.PaintVarName}{counterPaint}.Typeface?.Dispose();");
                            sb.AppendLine($"{indent}}}");
                        } 
#endif
                    if (paintImageFilter.Paint.Shader is { })
                    {
                        sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Shader?.Dispose();");
                    }
                    if (paintImageFilter.Paint.ColorFilter is { })
                    {
                        sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ColorFilter.Dispose()");
                    }
                    if (paintImageFilter.Paint.ImageFilter is { })
                    {
                        sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ImageFilter?.Dispose();");
                    }
                    if (paintImageFilter.Paint.PathEffect is { })
                    {
                        sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.PathEffect?.Dispose();");
                    }

                    sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Dispose();");
                    return;
                }
            case ShaderImageFilter shaderImageFilter:
                {
                    if (shaderImageFilter.Shader is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                        return;
                    }

                    var counterShader = ++counter.Shader;
                    shaderImageFilter.Shader.ToSKShader(counter, sb, indent);

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateShader(");
                    sb.AppendLine($"{indent}    {counter.ShaderVarName}{counterShader},");
                    sb.AppendLine($"{indent}    {shaderImageFilter.Dither.ToBoolString()},");
                    sb.AppendLine($"{indent}    {shaderImageFilter.Clip?.ToSKRect() ?? "null"});");

                    sb.AppendLine($"{indent}{counter.ShaderVarName}{counterShader}?.Dispose();");
                    return;
                }
            case PictureImageFilter pictureImageFilter:
                {
                    if (pictureImageFilter.Picture is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                        return;
                    }

                    var counterPicture = ++counter.Picture;
                    pictureImageFilter.Picture.ToSKPicture(counter, sb, indent);

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreatePicture(");
                    sb.AppendLine($"{indent}    {counter.PictureVarName}{counterPicture},");
                    sb.AppendLine($"{indent}    {pictureImageFilter.Picture.CullRect.ToSKRect()});");
                    return;
                }
            case PointLitDiffuseImageFilter pointLitDiffuseImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (pointLitDiffuseImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        pointLitDiffuseImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreatePointLitDiffuse(");
                    sb.AppendLine($"{indent}    {pointLitDiffuseImageFilter.Location.ToSKPoint3()},");
                    sb.AppendLine($"{indent}    {pointLitDiffuseImageFilter.LightColor.ToSKColor()},");
                    sb.AppendLine($"{indent}    {pointLitDiffuseImageFilter.SurfaceScale.ToFloatString()},");
                    sb.AppendLine($"{indent}    {pointLitDiffuseImageFilter.Kd.ToFloatString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {pointLitDiffuseImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case PointLitSpecularImageFilter pointLitSpecularImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (pointLitSpecularImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        pointLitSpecularImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreatePointLitSpecular(");
                    sb.AppendLine($"{indent}    {pointLitSpecularImageFilter.Location.ToSKPoint3()},");
                    sb.AppendLine($"{indent}    {pointLitSpecularImageFilter.LightColor.ToSKColor()},");
                    sb.AppendLine($"{indent}    {pointLitSpecularImageFilter.SurfaceScale.ToFloatString()},");
                    sb.AppendLine($"{indent}    {pointLitSpecularImageFilter.Ks.ToFloatString()},");
                    sb.AppendLine($"{indent}    {pointLitSpecularImageFilter.Shininess.ToFloatString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {pointLitSpecularImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case SpotLitDiffuseImageFilter spotLitDiffuseImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (spotLitDiffuseImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        spotLitDiffuseImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateSpotLitDiffuse(");
                    sb.AppendLine($"{indent}    {spotLitDiffuseImageFilter.Location.ToSKPoint3()},");
                    sb.AppendLine($"{indent}    {spotLitDiffuseImageFilter.Target.ToSKPoint3()},");
                    sb.AppendLine($"{indent}    {spotLitDiffuseImageFilter.SpecularExponent.ToFloatString()},");
                    sb.AppendLine($"{indent}    {spotLitDiffuseImageFilter.CutoffAngle.ToFloatString()},");
                    sb.AppendLine($"{indent}    {spotLitDiffuseImageFilter.LightColor.ToSKColor()},");
                    sb.AppendLine($"{indent}    {spotLitDiffuseImageFilter.SurfaceScale.ToFloatString()},");
                    sb.AppendLine($"{indent}    {spotLitDiffuseImageFilter.Kd.ToFloatString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {spotLitDiffuseImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case SpotLitSpecularImageFilter spotLitSpecularImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (spotLitSpecularImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        spotLitSpecularImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateSpotLitSpecular(");
                    sb.AppendLine($"{indent}    {spotLitSpecularImageFilter.Location.ToSKPoint3()},");
                    sb.AppendLine($"{indent}    {spotLitSpecularImageFilter.Target.ToSKPoint3()},");
                    sb.AppendLine($"{indent}    {spotLitSpecularImageFilter.SpecularExponent.ToFloatString()},");
                    sb.AppendLine($"{indent}    {spotLitSpecularImageFilter.CutoffAngle.ToFloatString()},");
                    sb.AppendLine($"{indent}    {spotLitSpecularImageFilter.LightColor.ToSKColor()},");
                    sb.AppendLine($"{indent}    {spotLitSpecularImageFilter.SurfaceScale.ToFloatString()},");
                    sb.AppendLine($"{indent}    {spotLitSpecularImageFilter.Ks.ToFloatString()},");
                    sb.AppendLine($"{indent}    {spotLitSpecularImageFilter.Shininess.ToFloatString()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput},");
                    sb.AppendLine($"{indent}    {spotLitSpecularImageFilter.Clip?.ToSKRect() ?? "null"});");
                    return;
                }
            case TileImageFilter tileImageFilter:
                {
                    var counterImageFilterInput = ++counter.ImageFilter;
                    if (tileImageFilter.Input is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilterInput} = default(SKImageFilter);");
                    }
                    else
                    {
                        tileImageFilter.Input.ToSKImageFilter(counter, sb, indent);
                    }

                    sb.Append($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = ");
                    sb.AppendLine($"SKImageFilter.CreateTile(");
                    sb.AppendLine($"{indent}    {tileImageFilter.Src.ToSKRect()},");
                    sb.AppendLine($"{indent}    {tileImageFilter.Dst.ToSKRect()},");
                    sb.AppendLine($"{indent}    {counter.ImageFilterVarName}{counterImageFilterInput});");
                    return;
                }
            default:
                {
                    sb.AppendLine($"{indent}var {counter.ImageFilterVarName}{counterImageFilter} = default(SKImageFilter);");
                    return;
                }
        }
    }

    public static void ToSKPathEffect(this SKPathEffect? pathEffect, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterPathEffect = counter.PathEffect;

        switch (pathEffect)
        {
            case DashPathEffect dashPathEffect:
                {
                    if (dashPathEffect.Intervals is null)
                    {
                        sb.AppendLine($"{indent}var {counter.PathEffectVarName}{counterPathEffect} = default(SKPathEffect);");
                        return;
                    }

                    sb.Append($"{indent}var {counter.PathEffectVarName}{counterPathEffect} = ");
                    sb.AppendLine($"SKPathEffect.CreateDash(");
                    sb.AppendLine($"{indent}    {dashPathEffect.Intervals.ToFloatArray()},");
                    sb.AppendLine($"{indent}    {dashPathEffect.Phase.ToFloatString()});");
                    return;
                }
            default:
                {
                    sb.AppendLine($"{indent}var {counter.PathEffectVarName}{counterPathEffect} = default(SKPathEffect);");
                    return;
                }
        }
    }
}

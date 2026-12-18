using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using ShimSkiaSharp;

namespace Svg.CodeGen.Skia;

public static partial class SkiaCSharpModelExtensions
{

    public static void ToSKShader(this SKShader? shader, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterShader = counter.Shader;

        switch (shader)
        {
            case ColorShader colorShader:
                {
                    sb.Append($"{indent}var {counter.ShaderVarName}{counterShader} = ");
                    sb.AppendLine($"SKShader.CreateColor(");
                    sb.AppendLine($"{indent}    {colorShader.Color.ToSKColor()},");
                    sb.AppendLine($"{indent}    {(colorShader.ColorSpace == SKColorSpace.Srgb ? s_srgb : s_srgbLinear)});");
                    return;
                }
            case LinearGradientShader linearGradientShader:
                {
                    if (linearGradientShader.Colors is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ShaderVarName}{counterShader} = default(SKShader);");
                        return;
                    }

                    var colorPos = ToGradientColorPositions(linearGradientShader.ColorPos);
                    if (linearGradientShader.LocalMatrix is { })
                    {
                        sb.Append($"{indent}var {counter.ShaderVarName}{counterShader} = ");
                        sb.AppendLine($"SKShader.CreateLinearGradient(");
                        sb.AppendLine($"{indent}    {linearGradientShader.Start.ToSKPoint()},");
                        sb.AppendLine($"{indent}    {linearGradientShader.End.ToSKPoint()},");
                        sb.AppendLine($"{indent}    {linearGradientShader.Colors.ToSKColors()},");
                        sb.AppendLine($"{indent}    {(linearGradientShader.ColorSpace == SKColorSpace.Srgb ? s_srgb : s_srgbLinear)},");
                        sb.AppendLine($"{indent}    {colorPos},");
                        sb.AppendLine($"{indent}    {linearGradientShader.Mode.ToSKShaderTileMode()},");
                        sb.AppendLine($"{indent}    {linearGradientShader.LocalMatrix.Value.ToSKMatrix()});");
                        return;
                    }
                    else
                    {
                        sb.Append($"{indent}var {counter.ShaderVarName}{counterShader} = ");
                        sb.AppendLine($"SKShader.CreateLinearGradient(");
                        sb.AppendLine($"{indent}    {linearGradientShader.Start.ToSKPoint()},");
                        sb.AppendLine($"{indent}    {linearGradientShader.End.ToSKPoint()},");
                        sb.AppendLine($"{indent}    {linearGradientShader.Colors.ToSKColors()},");
                        sb.AppendLine($"{indent}    {(linearGradientShader.ColorSpace == SKColorSpace.Srgb ? s_srgb : s_srgbLinear)},");
                        sb.AppendLine($"{indent}    {colorPos},");
                        sb.AppendLine($"{indent}    {linearGradientShader.Mode.ToSKShaderTileMode()});");
                        return;
                    }
                }
            case RadialGradientShader radialGradientShader:
                {
                    if (radialGradientShader.Colors is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ShaderVarName}{counterShader} = default(SKShader);");
                        return;
                    }

                    var colorPos = ToGradientColorPositions(radialGradientShader.ColorPos);
                    if (radialGradientShader.LocalMatrix is { })
                    {
                        sb.Append($"{indent}var {counter.ShaderVarName}{counterShader} = ");
                        sb.AppendLine($"SKShader.CreateRadialGradient(");
                        sb.AppendLine($"{indent}    {radialGradientShader.Center.ToSKPoint()},");
                        sb.AppendLine($"{indent}    {radialGradientShader.Radius.ToFloatString()},");
                        sb.AppendLine($"{indent}    {radialGradientShader.Colors.ToSKColors()},");
                        sb.AppendLine($"{indent}    {(radialGradientShader.ColorSpace == SKColorSpace.Srgb ? s_srgb : s_srgbLinear)},");
                        sb.AppendLine($"{indent}    {colorPos},");
                        sb.AppendLine($"{indent}    {radialGradientShader.Mode.ToSKShaderTileMode()},");
                        sb.AppendLine($"{indent}    {radialGradientShader.LocalMatrix.Value.ToSKMatrix()});");
                        return;
                    }
                    else
                    {
                        sb.Append($"{indent}var {counter.ShaderVarName}{counterShader} = ");
                        sb.AppendLine($"SKShader.CreateRadialGradient(");
                        sb.AppendLine($"{indent}    {radialGradientShader.Center.ToSKPoint()},");
                        sb.AppendLine($"{indent}    {radialGradientShader.Radius.ToFloatString()},");
                        sb.AppendLine($"{indent}    {radialGradientShader.Colors.ToSKColors()},");
                        sb.AppendLine($"{indent}    {(radialGradientShader.ColorSpace == SKColorSpace.Srgb ? s_srgb : s_srgbLinear)},");
                        sb.AppendLine($"{indent}    {colorPos},");
                        sb.AppendLine($"{indent}    {radialGradientShader.Mode.ToSKShaderTileMode()});");
                        return;
                    }
                }
            case TwoPointConicalGradientShader twoPointConicalGradientShader:
                {
                    if (twoPointConicalGradientShader.Colors is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ShaderVarName}{counterShader} = default(SKShader);");
                        return;
                    }

                    var colorPos = ToGradientColorPositions(twoPointConicalGradientShader.ColorPos);
                    if (twoPointConicalGradientShader.LocalMatrix is { })
                    {
                        sb.Append($"{indent}var {counter.ShaderVarName}{counterShader} = ");
                        sb.AppendLine($"SKShader.CreateTwoPointConicalGradient(");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.Start.ToSKPoint()},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.StartRadius.ToFloatString()},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.End.ToSKPoint()},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.EndRadius.ToFloatString()},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.Colors.ToSKColors()},");
                        sb.AppendLine($"{indent}    {(twoPointConicalGradientShader.ColorSpace == SKColorSpace.Srgb ? s_srgb : s_srgbLinear)},");
                        sb.AppendLine($"{indent}    {colorPos},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.Mode.ToSKShaderTileMode()},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.LocalMatrix.Value.ToSKMatrix()});");
                        return;
                    }
                    else
                    {
                        sb.Append($"{indent}var {counter.ShaderVarName}{counterShader} = ");
                        sb.AppendLine($"SKShader.CreateTwoPointConicalGradient(");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.Start.ToSKPoint()},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.StartRadius.ToFloatString()},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.End.ToSKPoint()},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.EndRadius.ToFloatString()},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.Colors.ToSKColors()},");
                        sb.AppendLine($"{indent}    {(twoPointConicalGradientShader.ColorSpace == SKColorSpace.Srgb ? s_srgb : s_srgbLinear)},");
                        sb.AppendLine($"{indent}    {colorPos},");
                        sb.AppendLine($"{indent}    {twoPointConicalGradientShader.Mode.ToSKShaderTileMode()});");
                        return;
                    }
                }
            case PictureShader pictureShader:
                {
                    if (pictureShader.Src is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ShaderVarName}{counterShader} = default(SKShader);");
                        return;
                    }

                    var counterPicture = ++counter.Picture;
                    pictureShader.Src.ToSKPicture(counter, sb, indent);

                    sb.Append($"{indent}var {counter.ShaderVarName}{counterShader} = ");
                    sb.AppendLine($"SKShader.CreatePicture(");
                    sb.AppendLine($"{indent}    {counter.PictureVarName}{counterPicture},");
                    sb.AppendLine($"{indent}    SKShaderTileMode.Repeat,");
                    sb.AppendLine($"{indent}    SKShaderTileMode.Repeat,");
                    sb.AppendLine($"{indent}    {pictureShader.LocalMatrix.ToSKMatrix()},");
                    sb.AppendLine($"{indent}    {pictureShader.Tile.ToSKRect()});");
                    sb.AppendLine($"{indent}{counter.PictureVarName}{counterPicture}?.Dispose();");
                    return;
                }
            case PerlinNoiseFractalNoiseShader perlinNoiseFractalNoiseShader:
                {
                    sb.Append($"{indent}var {counter.ShaderVarName}{counterShader} = ");
                    sb.AppendLine($"SKShader.CreatePerlinNoiseFractalNoise(");
                    sb.AppendLine($"{indent}    {perlinNoiseFractalNoiseShader.BaseFrequencyX.ToFloatString()},");
                    sb.AppendLine($"{indent}    {perlinNoiseFractalNoiseShader.BaseFrequencyY.ToFloatString()},");
                    sb.AppendLine($"{indent}    {perlinNoiseFractalNoiseShader.NumOctaves.ToIntString()},");
                    sb.AppendLine($"{indent}    {perlinNoiseFractalNoiseShader.Seed.ToFloatString()},");
                    sb.AppendLine($"{indent}    {perlinNoiseFractalNoiseShader.TileSize.ToSKPointI()});");
                    return;
                }
            case PerlinNoiseTurbulenceShader perlinNoiseTurbulenceShader:
                {
                    sb.Append($"{indent}var {counter.ShaderVarName}{counterShader} = ");
                    sb.AppendLine($"SKShader.CreatePerlinNoiseTurbulence(");
                    sb.AppendLine($"{indent}    {perlinNoiseTurbulenceShader.BaseFrequencyX.ToFloatString()},");
                    sb.AppendLine($"{indent}    {perlinNoiseTurbulenceShader.BaseFrequencyY.ToFloatString()},");
                    sb.AppendLine($"{indent}    {perlinNoiseTurbulenceShader.NumOctaves.ToIntString()},");
                    sb.AppendLine($"{indent}    {perlinNoiseTurbulenceShader.Seed.ToFloatString()},");
                    sb.AppendLine($"{indent}    {perlinNoiseTurbulenceShader.TileSize.ToSKPointI()});");
                    return;
                }
            default:
                {
                    sb.AppendLine($"{indent}var {counter.ShaderVarName}{counterShader} = default(SKShader);");
                    return;
                }
        }
    }

    public static void ToSKColorFilter(this SKColorFilter? colorFilter, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterColorFilter = counter.ColorFilter;

        switch (colorFilter)
        {
            case BlendModeColorFilter blendModeColorFilter:
                {
                    sb.Append($"{indent}var {counter.ColorFilterVarName}{counterColorFilter} = ");
                    sb.AppendLine($"SKColorFilter.CreateBlendMode(");
                    sb.AppendLine($"{indent}    {blendModeColorFilter.Color.ToSKColor()},");
                    sb.AppendLine($"{indent}    {blendModeColorFilter.Mode.ToSKBlendMode()});");
                    return;
                }
            case ColorMatrixColorFilter colorMatrixColorFilter:
                {
                    if (colorMatrixColorFilter.Matrix is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ColorFilterVarName}{counterColorFilter} = default(SKColorFilter);");
                        return;
                    }

                    sb.Append($"{indent}var {counter.ColorFilterVarName}{counterColorFilter} = ");
                    sb.AppendLine($"SKColorFilter.CreateColorMatrix(");
                    sb.AppendLine($"{indent}    {colorMatrixColorFilter.Matrix.ToFloatArray()});");
                    return;
                }
            case LumaColorColorFilter _:
                {
                    sb.Append($"{indent}var {counter.ColorFilterVarName}{counterColorFilter} = ");
                    sb.AppendLine($"SKColorFilter.CreateLumaColor();");
                    return;
                }
            case GammaColorFilter gammaColorFilter:
                {
                    sb.Append($"{indent}var {counter.ColorFilterVarName}{counterColorFilter} = ");
                    sb.AppendLine(gammaColorFilter.SrgbToLinear
                        ? "SKColorFilter.CreateSrgbToLinearGamma();"
                        : "SKColorFilter.CreateLinearToSrgbGamma();");
                    return;
                }
            case TableColorFilter tableColorFilter:
                {
                    if (tableColorFilter.TableA is null
                        || tableColorFilter.TableR is null
                        || tableColorFilter.TableG is null
                        || tableColorFilter.TableB is null)
                    {
                        sb.AppendLine($"{indent}var {counter.ColorFilterVarName}{counterColorFilter} = default(SKColorFilter);");
                        return;
                    }

                    sb.Append($"{indent}var {counter.ColorFilterVarName}{counterColorFilter} = ");
                    sb.AppendLine($"SKColorFilter.CreateTable(");
                    sb.AppendLine($"{indent}    {tableColorFilter.TableA.ToByteArray()},");
                    sb.AppendLine($"{indent}    {tableColorFilter.TableR.ToByteArray()},");
                    sb.AppendLine($"{indent}    {tableColorFilter.TableG.ToByteArray()},");
                    sb.AppendLine($"{indent}    {tableColorFilter.TableB.ToByteArray()});");
                    return;
                }
            default:
                {
                    sb.AppendLine($"{indent}var {counter.ColorFilterVarName}{counterColorFilter} = default(SKColorFilter);");
                    return;
                }
        }
    }

    public static string ToSKColorChannel(this SKColorChannel colorChannel)
    {
        switch (colorChannel)
        {
            default:
            case SKColorChannel.R:
                return "SKColorChannel.R";
            case SKColorChannel.G:
                return "SKColorChannel.G";
            case SKColorChannel.B:
                return "SKColorChannel.B";
            case SKColorChannel.A:
                return "SKColorChannel.A";
        }
    }
}

using System;
using System.Collections.Generic;
using System.Globalization;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.DataTypes;
using Svg.FilterEffects;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal sealed partial class SvgSceneFilterContext
{

    private SKImageFilter? CreateColorMatrix(SvgColourMatrix svgColourMatrix, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        SKColorFilter skColorFilter;

        switch (svgColourMatrix.Type)
        {
            case SvgColourMatrixType.HueRotate:
                {
                    var value = TryParseFiniteSingle(svgColourMatrix.Values, 0f);
                    var hue = (float)SvgService.DegreeToRadian(value);
                    var cosHue = Math.Cos(hue);
                    var sinHue = Math.Sin(hue);
                    float[] matrix = {
                        (float)(0.213 + cosHue * 0.787 - sinHue * 0.213),
                        (float)(0.715 - cosHue * 0.715 - sinHue * 0.715),
                        (float)(0.072 - cosHue * 0.072 + sinHue * 0.928), 0, 0,
                        (float)(0.213 - cosHue * 0.213 + sinHue * 0.143),
                        (float)(0.715 + cosHue * 0.285 + sinHue * 0.140),
                        (float)(0.072 - cosHue * 0.072 - sinHue * 0.283), 0, 0,
                        (float)(0.213 - cosHue * 0.213 - sinHue * 0.787),
                        (float)(0.715 - cosHue * 0.715 + sinHue * 0.715),
                        (float)(0.072 + cosHue * 0.928 + sinHue * 0.072), 0, 0,
                        0, 0, 0, 1, 0
                    };
                    skColorFilter = SKColorFilter.CreateColorMatrix(matrix);
                }
                break;

            case SvgColourMatrixType.LuminanceToAlpha:
                {
                    float[] matrix = {
                        0, 0, 0, 0, 0,
                        0, 0, 0, 0, 0,
                        0, 0, 0, 0, 0,
                        0.2125f, 0.7154f, 0.0721f, 0, 0
                    };
                    skColorFilter = SKColorFilter.CreateColorMatrix(matrix);
                }
                break;

            case SvgColourMatrixType.Saturate:
                {
                    var value = Clamp01(TryParseFiniteSingle(svgColourMatrix.Values, 1f));
                    float[] matrix = {
                        (float)(0.213+0.787*value), (float)(0.715-0.715*value), (float)(0.072-0.072*value), 0, 0,
                        (float)(0.213-0.213*value), (float)(0.715+0.285*value), (float)(0.072-0.072*value), 0, 0,
                        (float)(0.213-0.213*value), (float)(0.715-0.715*value), (float)(0.072+0.928*value), 0, 0,
                        0, 0, 0, 1, 0
                    };
                    skColorFilter = SKColorFilter.CreateColorMatrix(matrix);
                }
                break;

            default:
            case SvgColourMatrixType.Matrix:
                {
                    float[] matrix;
                    if (string.IsNullOrEmpty(svgColourMatrix.Values))
                    {
                        matrix = CreateIdentityColorMatrixArray();
                    }
                    else
                    {
                        var parts = svgColourMatrix.Values.Split(s_colorMatrixSplitChars, StringSplitOptions.RemoveEmptyEntries);
                        if (parts.Length == 20)
                        {
                            matrix = new float[20];
                            for (var i = 0; i < 20; i++)
                            {
                                if (!TryParseFiniteSingle(parts[i], out matrix[i]))
                                {
                                    matrix = CreateIdentityColorMatrixArray();
                                    break;
                                }
                            }
                            if (matrix.Length == 20)
                            {
                                matrix[4] *= 255f;
                                matrix[9] *= 255f;
                                matrix[14] *= 255f;
                                matrix[19] *= 255f;
                            }
                        }
                        else
                        {
                            matrix = CreateIdentityColorMatrixArray();
                        }
                    }
                    skColorFilter = SKColorFilter.CreateColorMatrix(matrix);
                }
                break;
        }

        return SKImageFilter.CreateColorFilter(skColorFilter, input, cropRect);
    }

    private static float TryParseFiniteSingle(string? value, float fallback)
        => !string.IsNullOrWhiteSpace(value) &&
           TryParseFiniteSingle(value!, out var parsed)
            ? parsed
            : fallback;

    private static bool TryParseFiniteSingle(string value, out float parsed)
    {
        return float.TryParse(value, NumberStyles.Any, CultureInfo.InvariantCulture, out parsed) &&
               IsFinite(parsed);
    }

    private void Identity(byte[] values, SvgComponentTransferFunction transferFunction)
    {
    }

    private void Table(byte[] values, SvgComponentTransferFunction transferFunction)
    {
        var tableValues = transferFunction.TableValues;
        var n = tableValues.Count;
        if (n < 1)
        {
            return;
        }
        for (var i = 0; i < 256; i++)
        {
            var c = (double)i / 255.0;
            var k = (byte)(c * (n - 1));
            double v1 = tableValues[k];
            double v2 = tableValues[Math.Min(k + 1, n - 1)];
            var val = 255.0 * (v1 + (c * (n - 1) - k) * (v2 - v1));
            val = Math.Max(0.0, Math.Min(255.0, val));
            values[i] = (byte)val;
        }
    }

    private void Discrete(byte[] values, SvgComponentTransferFunction transferFunction)
    {
        var tableValues = transferFunction.TableValues;

        var n = tableValues.Count;
        if (n < 1)
        {
            return;
        }

        for (var i = 0; i < 256; i++)
        {
            var c = (double)i / 255.0;
            var k = (byte)(c * (double)n);
            k = (byte)Math.Min(k, n - 1);
            double val = 255 * tableValues[k];
            val = Math.Max(0.0, Math.Min(255.0, val));
            values[i] = (byte)val;
        }
    }

    private void Linear(byte[] values, SvgComponentTransferFunction transferFunction)
    {
        var slope = transferFunction.Slope;
        var intercept = transferFunction.Intercept;

        for (var i = 0; i < 256; i++)
        {
            double val = slope * i + 255 * intercept;
            val = Math.Max(0.0, Math.Min(255.0, val));
            values[i] = (byte)val;
        }
    }

    private void Gamma(byte[] values, SvgComponentTransferFunction transferFunction)
    {
        var amplitude = transferFunction.Amplitude;
        var offset = transferFunction.Offset;
        var exponent = transferFunction.Exponent;

        for (var i = 0; i < 256; i++)
        {
            var c = (double)i / 255.0;
            var val = 255.0 * (amplitude * Math.Pow(c, exponent) + offset);
            val = Math.Max(0.0, Math.Min(255.0, val));
            values[i] = (byte)val;
        }
    }

    private void Apply(byte[] values, SvgComponentTransferFunction transferFunction)
    {
        switch (transferFunction.Type)
        {
            case SvgComponentTransferType.Identity:
                Identity(values, transferFunction);
                break;

            case SvgComponentTransferType.Table:
                Table(values, transferFunction);
                break;

            case SvgComponentTransferType.Discrete:
                Discrete(values, transferFunction);
                break;

            case SvgComponentTransferType.Linear:
                Linear(values, transferFunction);
                break;

            case SvgComponentTransferType.Gamma:
                Gamma(values, transferFunction);
                break;
        }
    }

    private SKImageFilter? CreateComponentTransfer(SvgComponentTransfer svgComponentTransfer, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        var svgFuncA = s_identitySvgFuncA;
        var svgFuncR = s_identitySvgFuncR;
        var svgFuncG = s_identitySvgFuncG;
        var svgFuncB = s_identitySvgFuncB;

        foreach (var child in svgComponentTransfer.Children)
        {
            switch (child)
            {
                case SvgFuncA a:
                    svgFuncA = a;
                    break;

                case SvgFuncR r:
                    svgFuncR = r;
                    break;

                case SvgFuncG g:
                    svgFuncG = g;
                    break;

                case SvgFuncB b:
                    svgFuncB = b;
                    break;
            }
        }

        byte[] tableA = new byte[256];
        byte[] tableR = new byte[256];
        byte[] tableG = new byte[256];
        byte[] tableB = new byte[256];

        for (var i = 0; i < 256; i++)
        {
            tableA[i] = tableR[i] = tableG[i] = tableB[i] = (byte)i;
        }

        Apply(tableA, svgFuncA);
        Apply(tableR, svgFuncR);
        Apply(tableG, svgFuncG);
        Apply(tableB, svgFuncB);

        var cf = SKColorFilter.CreateTable(tableA, tableR, tableG, tableB);

        return SKImageFilter.CreateColorFilter(cf, input, cropRect);
    }

    private SKImageFilter? CreateComposite(SvgComposite svgComposite, SKImageFilter background, SKImageFilter? foreground = default, SKRect? cropRect = default)
    {
        var oper = svgComposite.Operator;
        if (oper == SvgCompositeOperator.Arithmetic)
        {
            var k1 = svgComposite.K1;
            var k2 = svgComposite.K2;
            var k3 = svgComposite.K3;
            var k4 = svgComposite.K4;
            return SKImageFilter.CreateArithmetic(k1, k2, k3, k4, false, background, foreground, cropRect);
        }
        else
        {
            var mode = oper switch
            {
                SvgCompositeOperator.Over => SKBlendMode.SrcOver,
                SvgCompositeOperator.In => SKBlendMode.SrcIn,
                SvgCompositeOperator.Out => SKBlendMode.SrcOut,
                SvgCompositeOperator.Atop => SKBlendMode.SrcATop,
                SvgCompositeOperator.Xor => SKBlendMode.Xor,
                _ => SKBlendMode.SrcOver,
            };
            return SKImageFilter.CreateBlendMode(mode, background, foreground, cropRect);
        }
    }

    private SKImageFilter? CreateConvolveMatrix(SvgConvolveMatrix svgConvolveMatrix, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        TransformsService.GetOptionalNumbers(svgConvolveMatrix.Order, 3f, 3f, out var orderX, out var orderY);

        // SVG 1.1 15.13 (filters.feConvolveMatrixElement#3): order values must be integers > 0.
        if (!IsValidConvolveOrder(orderX) || !IsValidConvolveOrder(orderY))
        {
            return default;
        }

        var kernelSize = new SKSizeI((int)orderX, (int)orderY);
        var kernelMatrix = svgConvolveMatrix.KernelMatrix;

        if (kernelMatrix is null)
        {
            return default;
        }

        if (kernelSize.Width * kernelSize.Height != kernelMatrix.Count)
        {
            return default;
        }

        float[] kernel = new float[kernelMatrix.Count];

        var count = kernelMatrix.Count;
        for (var i = 0; i < count; i++)
        {
            kernel[i] = kernelMatrix[count - 1 - i];
        }

        var divisor = svgConvolveMatrix.Divisor;
        if (svgConvolveMatrix.ContainsAttribute("divisor") && Math.Abs(divisor) <= float.Epsilon)
        {
            return default;
        }

        if (divisor == 0f)
        {
            foreach (var value in kernel)
            {
                divisor += value;
            }
            if (divisor == 0f)
            {
                divisor = 1f;
            }
        }

        var gain = 1f / divisor;
        var bias = svgConvolveMatrix.Bias * 255f;
        var targetX = svgConvolveMatrix.TargetX;
        var targetY = svgConvolveMatrix.TargetY;
        if (!svgConvolveMatrix.ContainsAttribute("targetX"))
        {
            targetX = (int)Math.Floor(orderX / 2f);
        }
        if (!svgConvolveMatrix.ContainsAttribute("targetY"))
        {
            targetY = (int)Math.Floor(orderY / 2f);
        }
        // SVG 1.1 15.13 (filters.feConvolveMatrixElement#6, #7): 0 <= targetX < orderX and
        // 0 <= targetY < orderY; any other value puts the primitive in error.
        if (!IsValidConvolveTarget(targetX, kernelSize.Width) || !IsValidConvolveTarget(targetY, kernelSize.Height))
        {
            return default;
        }
        var kernelOffset = new SKPointI(targetX, targetY);
        var tileMode = svgConvolveMatrix.EdgeMode switch
        {
            SvgEdgeMode.Duplicate => SKShaderTileMode.Clamp,
            SvgEdgeMode.Wrap => SKShaderTileMode.Repeat,
            SvgEdgeMode.None => SKShaderTileMode.Decal,
            _ => SKShaderTileMode.Clamp
        };
        var convolveAlpha = !svgConvolveMatrix.PreserveAlpha;

        return SKImageFilter.CreateMatrixConvolution(kernelSize, kernel, gain, bias, kernelOffset, tileMode, convolveAlpha, input, cropRect);
    }

    internal static bool IsValidConvolveOrder(float order)
        => order > 0f && order <= int.MaxValue && Math.Floor(order) == order;

    internal static bool IsValidConvolveTarget(int target, int order)
        => target >= 0 && target < order;

    private SKPoint3 GetDirection(SvgDistantLight svgDistantLight)
    {
        var azimuth = svgDistantLight.Azimuth;
        var elevation = svgDistantLight.Elevation;
        var azimuthRad = SvgService.DegreeToRadian(azimuth);
        var elevationRad = SvgService.DegreeToRadian(elevation);
        var x = (float)(Math.Cos(azimuthRad) * Math.Cos(elevationRad));
        var y = (float)(Math.Sin(azimuthRad) * Math.Cos(elevationRad));
        var z = (float)Math.Sin(elevationRad);
        return new SKPoint3(x, y, z);
    }

    private SKPoint3 GetPoint3(float x, float y, float z)
    {
        if (_primitiveUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            x = _skBounds.Left + x * _skBounds.Width;
            y = _skBounds.Top + y * _skBounds.Height;
            z *= TransformsService.CalculateOtherPercentageValue(_skBounds);
        }
        return new SKPoint3(x, y, z);
    }

    private SKImageFilter? CreateDiffuseLighting(SvgDiffuseLighting svgDiffuseLighting, SvgVisualElement svgVisualElement, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        var lightColor = GetFilterPrimitiveColor(svgDiffuseLighting, svgDiffuseLighting.LightingColor);
        if (lightColor is null)
        {
            return default;
        }

        var surfaceScale = svgDiffuseLighting.SurfaceScale;
        var diffuseConstant = svgDiffuseLighting.DiffuseConstant;
        // TODO: svgDiffuseLighting.KernelUnitLength

        if (diffuseConstant < 0f)
        {
            diffuseConstant = 0f;
        }

        switch (svgDiffuseLighting.LightSource)
        {
            case SvgDistantLight svgDistantLight:
                {
                    var direction = GetDirection(svgDistantLight);
                    return SKImageFilter.CreateDistantLitDiffuse(direction, lightColor.Value, surfaceScale, diffuseConstant, input, cropRect);
                }
            case SvgPointLight svgPointLight:
                {
                    var location = GetPoint3(svgPointLight.X, svgPointLight.Y, svgPointLight.Z);
                    return SKImageFilter.CreatePointLitDiffuse(location, lightColor.Value, surfaceScale, diffuseConstant, input, cropRect);
                }
            case SvgSpotLight svgSpotLight:
                {
                    var location = GetPoint3(svgSpotLight.X, svgSpotLight.Y, svgSpotLight.Z);
                    var target = GetPoint3(svgSpotLight.PointsAtX, svgSpotLight.PointsAtY, svgSpotLight.PointsAtZ);
                    var specularExponentSpotLight = svgSpotLight.SpecularExponent;
                    if (specularExponentSpotLight < 1f)
                    {
                        specularExponentSpotLight = 1f;
                    }
                    else if (specularExponentSpotLight > 128f)
                    {
                        specularExponentSpotLight = 128f;
                    }
                    var limitingConeAngle = svgSpotLight.LimitingConeAngle;
                    if (float.IsNaN(limitingConeAngle) || limitingConeAngle > 90f || limitingConeAngle < -90f)
                    {
                        limitingConeAngle = 90f;
                    }
                    return SKImageFilter.CreateSpotLitDiffuse(location, target, specularExponentSpotLight, limitingConeAngle, lightColor.Value, surfaceScale, diffuseConstant, input, cropRect);
                }
        }
        return default;
    }

    private SKColorChannel GetColorChannel(SvgChannelSelector svgChannelSelector)
    {
        return svgChannelSelector switch
        {
            SvgChannelSelector.R => SKColorChannel.R,
            SvgChannelSelector.G => SKColorChannel.G,
            SvgChannelSelector.B => SKColorChannel.B,
            SvgChannelSelector.A => SKColorChannel.A,
            _ => SKColorChannel.A
        };
    }

    private SKImageFilter? CreateDisplacementMap(SvgDisplacementMap svgDisplacementMap, SKImageFilter displacement, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        var xChannelSelector = GetColorChannel(svgDisplacementMap.XChannelSelector);
        var yChannelSelector = GetColorChannel(svgDisplacementMap.YChannelSelector);
        var scale = svgDisplacementMap.Scale;

        if (_primitiveUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            scale *= TransformsService.CalculateOtherPercentageValue(_skBounds);
        }

        if (!IsFinite(scale))
        {
            return default;
        }

        return SKImageFilter.CreateDisplacementMapEffect(xChannelSelector, yChannelSelector, scale, displacement, input, cropRect);
    }

    private static SKColor ConvertToFilterColorSpace(SKColor color, SvgColourInterpolation colorSpace)
    {
        if (colorSpace != SvgColourInterpolation.LinearRGB)
        {
            return color;
        }

        return new SKColor(
            ToByte(FilterEffectsService.SRGBToLinear(color.Red / 255f)),
            ToByte(FilterEffectsService.SRGBToLinear(color.Green / 255f)),
            ToByte(FilterEffectsService.SRGBToLinear(color.Blue / 255f)),
            color.Alpha);

        static byte ToByte(float value)
        {
            return (byte)Math.Round(Math.Min(Math.Max(value, 0f), 1f) * 255f);
        }
    }

    private static SKColor? GetFilterPrimitiveColor(SvgElement svgElement, SvgPaintServer server)
    {
        if (server is SvgDeferredPaintServer svgDeferredPaintServer)
        {
            server = SvgDeferredPaintServer.TryGet<SvgPaintServer>(svgDeferredPaintServer, svgElement);
        }

        if (server is SvgColourServer svgColourServer)
        {
            return PaintingService.GetColor(svgColourServer, 1f, DrawAttributes.None);
        }

        return new SKColor(0x00, 0x00, 0x00, 0xFF);
    }

    private SKImageFilter? CreateDropShadow(SvgDropShadow svgDropShadow, SvgColourInterpolation colorInterpolationFilters, SKImageFilter? input = default, SKImageFilter? mergeInput = default, SKRect? cropRect = default)
    {
        TransformsService.GetOptionalNumbers(svgDropShadow.StdDeviation, 2f, 2f, out var sigmaX, out var sigmaY);
        if (_primitiveUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            var value = TransformsService.CalculateOtherPercentageValue(_skBounds);
            sigmaX *= value;
            sigmaY *= value;
        }

        if (!IsFinite(sigmaX) || !IsFinite(sigmaY) || sigmaX < 0f || sigmaY < 0f)
        {
            return default;
        }

        var floodColor = GetFilterPrimitiveColor(svgDropShadow, svgDropShadow.FloodColor);
        if (floodColor is null)
        {
            return default;
        }

        var floodAlpha = PaintingService.CombineWithOpacity(floodColor.Value.Alpha, svgDropShadow.FloodOpacity);
        var filterFloodColor = ConvertToFilterColorSpace(floodColor.Value, colorInterpolationFilters);
        var dx = CalculateHorizontalNumber(svgDropShadow, svgDropShadow.Dx, 2f);
        var dy = CalculateVerticalNumber(svgDropShadow, svgDropShadow.Dy, 2f);
        if (!IsFinite(dx) || !IsFinite(dy))
        {
            return default;
        }

        var alphaMatrix = new float[]
        {
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 1f, 0f
        };
        var alpha = SKImageFilter.CreateColorFilter(SKColorFilter.CreateColorMatrix(alphaMatrix), input);
        var blurredAlpha = SKImageFilter.CreateBlur(sigmaX, sigmaY, alpha, cropRect);
        var offsetAlpha = SKImageFilter.CreateOffset(dx, dy, blurredAlpha, cropRect);

        var colorizeMatrix = new float[]
        {
            0f, 0f, 0f, filterFloodColor.Red / 255f, 0f,
            0f, 0f, 0f, filterFloodColor.Green / 255f, 0f,
            0f, 0f, 0f, filterFloodColor.Blue / 255f, 0f,
            0f, 0f, 0f, floodAlpha / 255f, 0f
        };
        var shadow = SKImageFilter.CreateColorFilter(SKColorFilter.CreateColorMatrix(colorizeMatrix), offsetAlpha, cropRect);

        return mergeInput is null
            ? shadow
            : SKImageFilter.CreateMerge(new[] { shadow, mergeInput }, cropRect);
    }
}

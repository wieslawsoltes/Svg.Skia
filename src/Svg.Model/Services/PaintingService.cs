// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg.DataTypes;

namespace Svg.Model.Services;

internal static partial class PaintingService
{
    private static readonly ConcurrentDictionary<string, SvgUnit> s_fontSizeUnitCache = new(StringComparer.Ordinal);
    private const int FontSizeUnitCacheLimit = 512;

    internal static float AdjustSvgOpacity(float opacity)
    {
        return Math.Min(Math.Max(opacity, 0), 1);
    }

    internal static byte CombineWithOpacity(byte alpha, float opacity)
    {
        return (byte)Math.Round(opacity * (alpha / 255.0) * 255);
    }

    internal static SKColor GetColor(SvgColourServer svgColourServer, float opacity, DrawAttributes ignoreAttributes)
    {
        var colour = svgColourServer.Colour;
        var alpha = ignoreAttributes.Has(DrawAttributes.Opacity) ?
            svgColourServer.Colour.A :
            CombineWithOpacity(svgColourServer.Colour.A, opacity);

        return new SKColor(colour.R, colour.G, colour.B, alpha);
    }

    internal static SKColor? GetColor(SvgVisualElement svgVisualElement, SvgPaintServer server)
    {
        if (server is SvgDeferredPaintServer svgDeferredPaintServer)
        {
            server = SvgDeferredPaintServer.TryGet<SvgPaintServer>(svgDeferredPaintServer, svgVisualElement);
        }

        if (server is SvgColourServer stopColorSvgColourServer)
        {
            return GetColor(stopColorSvgColourServer, 1f, DrawAttributes.None);
        }

        return new SKColor(0x00, 0x00, 0x00, 0xFF);
    }

    internal static SKPathEffect? CreateDash(SvgElement svgElement, SKRect skBounds, SKPath? geometryPath = null)
    {
        var strokeDashArray = svgElement.StrokeDashArray;
        var strokeDashOffset = svgElement.StrokeDashOffset;
        var count = strokeDashArray.Count;

        if (strokeDashArray is { } && count > 0)
        {
            var isOdd = count % 2 != 0;
            var sum = 0f;
            var intervals = new float[isOdd ? count * 2 : count];
            if (geometryPath is null)
            {
                _ = SvgGeometryService.TryCreateEquivalentPath(svgElement, skBounds, out geometryPath);
            }

            var normalization = SvgGeometryService.CreatePathLengthNormalization(svgElement, geometryPath);
            for (var i = 0; i < count; i++)
            {
                var dash = normalization.ToActualDistance(strokeDashArray[i].ToDeviceValue(UnitRenderingType.Other, svgElement, skBounds));
                if (dash < 0f)
                {
                    return default;
                }

                intervals[i] = dash;

                if (isOdd)
                {
                    intervals[i + count] = intervals[i];
                }

                sum += dash;
            }

            if (sum <= 0f)
            {
                return default;
            }

            var phase = normalization.ToActualDistance(strokeDashOffset.ToDeviceValue(UnitRenderingType.Other, svgElement, skBounds));

            return SKPathEffect.CreateDash(intervals, phase);
        }

        return default;
    }

    private static List<SvgGradientServer> GetLinkedGradientServer(SvgGradientServer svgGradientServer, SvgVisualElement svgVisualElement)
    {
        var svgGradientServers = new List<SvgGradientServer>();
        var visited = new HashSet<SvgGradientServer>();
        var currentGradientServer = svgGradientServer;
        do
        {
            if (!visited.Add(currentGradientServer))
            {
                break;
            }

            SvgProcessingLimits.CheckDepth(svgGradientServers.Count + 1, SvgProcessingLimits.MaximumReferenceDepth, "gradient reference nesting");
            svgGradientServers.Add(currentGradientServer);
            currentGradientServer = SvgDeferredPaintServer.TryGet<SvgGradientServer>(currentGradientServer.InheritGradient, svgVisualElement);
        } while (currentGradientServer is { });
        return svgGradientServers;
    }

    private static void GetStopsImpl(
        SvgGradientServer svgGradientServer,
        SKRect skBounds,
        List<SKColor> colors,
        List<float> colorPos,
        SvgVisualElement svgVisualElement,
        float opacity,
        DrawAttributes ignoreAttributes,
        bool isLinearRgb)
    {
        foreach (var child in svgGradientServer.Children)
        {
            if (child is SvgGradientStop svgGradientStop)
            {
                var server = svgGradientStop.StopColor;
                if (server is SvgDeferredPaintServer svgDeferredPaintServer)
                {
                    // Gradient stop paint servers resolve in the gradient definition context, not
                    // on the consuming element. This matters for currentColor/inherit cases like
                    // W3C pservers-grad-18-b where the gradient is defined under one color scope
                    // and referenced from another.
                    server = SvgDeferredPaintServer.TryGet<SvgPaintServer>(svgDeferredPaintServer, svgGradientStop);
                    if (server is null)
                    {
                        // TODO: server is sometimes null with currentColor
                    }
                }

                if (server is SvgColourServer stopColorSvgColourServer)
                {
                    var stopOpacity = AdjustSvgOpacity(svgGradientStop.StopOpacity);
                    var stopColor = GetColor(stopColorSvgColourServer, opacity * stopOpacity, ignoreAttributes);
                    if (isLinearRgb)
                    {
                        stopColor = ToLinear(stopColor);
                    }
                    colors.Add(stopColor);
                    colorPos.Add(GetGradientStopOffset(svgGradientStop));
                }
            }
        }
    }

    internal static void GetStops(
        List<SvgGradientServer> svgReferencedGradientServers,
        SKRect skBounds,
        List<SKColor> colors,
        List<float> colorPos,
        SvgVisualElement svgVisualElement,
        float opacity,
        DrawAttributes ignoreAttributes,
        bool isLinearRgb)
    {
        foreach (var svgReferencedGradientServer in svgReferencedGradientServers)
        {
            if (colors.Count == 0)
            {
                GetStopsImpl(svgReferencedGradientServer, skBounds, colors, colorPos, svgVisualElement, opacity, ignoreAttributes, isLinearRgb);
                if (colors.Count > 0)
                {
                    return;
                }
            }
        }
    }

    private static void AdjustStopColorPos(List<float> colorPos)
    {
        var maxPos = float.MinValue;
        for (var i = 0; i < colorPos.Count; i++)
        {
            var pos = colorPos[i];
            if (pos > maxPos)
            {
                maxPos = pos;
            }
            else if (pos < maxPos)
            {
                colorPos[i] = maxPos;
            }
        }
    }

    private static float GetGradientStopOffset(SvgGradientStop svgGradientStop)
    {
        var offset = svgGradientStop.Offset;
        var value = offset.Type == SvgUnitType.Percentage ? offset.Value / 100f : offset.Value;
        if (float.IsNaN(value) || float.IsNegativeInfinity(value))
        {
            return 0f;
        }

        if (float.IsPositiveInfinity(value))
        {
            return 1f;
        }

        return Math.Min(Math.Max(value, 0f), 1f);
    }

    internal static SKColorF[] ToSkColorF(this SKColor[] skColors)
    {
        var skColorsF = new SKColorF[skColors.Length];

        for (var i = 0; i < skColors.Length; i++)
        {
            skColorsF[i] = skColors[i];
        }

        return skColorsF;
    }

    private static SKColor ToLinear(SKColor color)
    {
        byte r = (byte)Math.Round(FilterEffectsService.SRGBToLinear(color.Red / 255f) * 255f);
        byte g = (byte)Math.Round(FilterEffectsService.SRGBToLinear(color.Green / 255f) * 255f);
        byte b = (byte)Math.Round(FilterEffectsService.SRGBToLinear(color.Blue / 255f) * 255f);
        return new SKColor(r, g, b, color.Alpha);
    }

    internal static SvgColourInterpolation GetColorInterpolation(SvgElement svgElement)
    {
        return svgElement.ColorInterpolation switch
        {
            SvgColourInterpolation.Auto => SvgColourInterpolation.SRGB,
            SvgColourInterpolation.SRGB => SvgColourInterpolation.SRGB,
            SvgColourInterpolation.LinearRGB => SvgColourInterpolation.LinearRGB,
            _ => SvgColourInterpolation.SRGB,
        };
    }

    internal static SKShader CreateLinearGradient(SvgLinearGradientServer svgLinearGradientServer, SKRect skBounds, SvgVisualElement svgVisualElement, float opacity, DrawAttributes ignoreAttributes, SKColorSpace skColorSpace)
    {
        var svgReferencedGradientServers = GetLinkedGradientServer(svgLinearGradientServer, svgVisualElement);

        SvgGradientServer? firstSpreadMethod = default;
        SvgGradientServer? firstGradientTransform = default;
        SvgGradientServer? firstGradientUnits = default;
        SvgLinearGradientServer? firstX1 = default;
        SvgLinearGradientServer? firstY1 = default;
        SvgLinearGradientServer? firstX2 = default;
        SvgLinearGradientServer? firstY2 = default;

        foreach (var p in svgReferencedGradientServers)
        {
            if (firstSpreadMethod is null)
            {
                if (SvgService.TryGetAttribute(p, "spreadMethod", out _))
                {
                    firstSpreadMethod = p;
                }
            }
            if (firstGradientTransform is null)
            {
                var pGradientTransform = p.GradientTransform;
                if (pGradientTransform is { } && pGradientTransform.Count > 0)
                {
                    firstGradientTransform = p;
                }
            }
            if (firstGradientUnits is null)
            {
                if (SvgService.TryGetAttribute(p, "gradientUnits", out _))
                {
                    firstGradientUnits = p;
                }
            }

            if (p is SvgLinearGradientServer svgLinearGradientServerHref)
            {
                if (firstX1 is null)
                {
                    var pX1 = svgLinearGradientServerHref.X1;
                    if (pX1 != SvgUnit.None && SvgService.TryGetAttribute(svgLinearGradientServerHref, "x1", out _))
                    {
                        firstX1 = svgLinearGradientServerHref;
                    }
                }
                if (firstY1 is null)
                {
                    var pY1 = svgLinearGradientServerHref.Y1;
                    if (pY1 != SvgUnit.None && SvgService.TryGetAttribute(svgLinearGradientServerHref, "y1", out _))
                    {
                        firstY1 = svgLinearGradientServerHref;
                    }
                }
                if (firstX2 is null)
                {
                    if (svgLinearGradientServerHref.X2 is { } pX2 && pX2 != SvgUnit.None && SvgService.TryGetAttribute(svgLinearGradientServerHref, "x2", out _))
                    {
                        firstX2 = svgLinearGradientServerHref;
                    }
                }
                if (firstY2 is null)
                {
                    var pY2 = svgLinearGradientServerHref.Y2;
                    if (pY2 != SvgUnit.None && SvgService.TryGetAttribute(svgLinearGradientServerHref, "y2", out _))
                    {
                        firstY2 = svgLinearGradientServerHref;
                    }
                }
            }
        }

        var svgSpreadMethod = firstSpreadMethod?.SpreadMethod ?? SvgGradientSpreadMethod.Pad;
        var svgGradientTransform = firstGradientTransform?.GradientTransform;
        var svgGradientUnits = firstGradientUnits?.GradientUnits ?? SvgCoordinateUnits.ObjectBoundingBox;
        var x1Unit = firstX1?.X1 ?? new SvgUnit(SvgUnitType.Percentage, 0f);
        var y1Unit = firstY1?.Y1 ?? new SvgUnit(SvgUnitType.Percentage, 0f);
        var x2Unit = firstX2?.X2 ?? new SvgUnit(SvgUnitType.Percentage, 100f);
        var y2Unit = firstY2?.Y2 ?? new SvgUnit(SvgUnitType.Percentage, 0f);

        var normalizedX1 = x1Unit.Normalize(svgGradientUnits);
        var normalizedY1 = y1Unit.Normalize(svgGradientUnits);
        var normalizedX2 = x2Unit.Normalize(svgGradientUnits);
        var normalizedY2 = y2Unit.Normalize(svgGradientUnits);

        var x1 = normalizedX1.ToDeviceValue(UnitRenderingType.Horizontal, svgLinearGradientServer, skBounds);
        var y1 = normalizedY1.ToDeviceValue(UnitRenderingType.Vertical, svgLinearGradientServer, skBounds);
        var x2 = normalizedX2.ToDeviceValue(UnitRenderingType.Horizontal, svgLinearGradientServer, skBounds);
        var y2 = normalizedY2.ToDeviceValue(UnitRenderingType.Vertical, svgLinearGradientServer, skBounds);

        if (!IsFinite(x1) || !IsFinite(y1) || !IsFinite(x2) || !IsFinite(y2))
        {
            return SKShader.CreateColor(new SKColor(0xFF, 0xFF, 0xFF, 0x00), skColorSpace);
        }

        var skStart = new SKPoint(x1, y1);
        var skEnd = new SKPoint(x2, y2);
        var colors = new List<SKColor>();
        var colorPos = new List<float>();

        var isLinearRgb = skColorSpace == SKColorSpace.SrgbLinear;
        GetStops(svgReferencedGradientServers, skBounds, colors, colorPos, svgVisualElement, opacity, ignoreAttributes, isLinearRgb);
        AdjustStopColorPos(colorPos);

        var shaderTileMode = svgSpreadMethod switch
        {
            SvgGradientSpreadMethod.Reflect => SKShaderTileMode.Mirror,
            SvgGradientSpreadMethod.Repeat => SKShaderTileMode.Repeat,
            _ => SKShaderTileMode.Clamp,
        };
        var skColors = colors.ToArray();
        float[] skColorPos = colorPos.ToArray();

        if (skColors.Length == 0)
        {
            return SKShader.CreateColor(new SKColor(0xFF, 0xFF, 0xFF, 0x00), skColorSpace);
        }
        else if (skColors.Length == 1)
        {
            return SKShader.CreateColor(skColors[0], skColorSpace);
        }

        if (svgGradientUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            var skBoundingBoxTransform = new SKMatrix
            {
                ScaleX = skBounds.Width,
                SkewY = 0f,
                SkewX = 0f,
                ScaleY = skBounds.Height,
                TransX = skBounds.Left,
                TransY = skBounds.Top,
                Persp0 = 0,
                Persp1 = 0,
                Persp2 = 1
            };

            if (svgGradientTransform is { } && svgGradientTransform.Count > 0)
            {
                var gradientTransform = TransformsService.ToMatrix(svgGradientTransform);
                skBoundingBoxTransform = skBoundingBoxTransform.PreConcat(gradientTransform);
            }

            var skColorsF = ToSkColorF(skColors);
            return SKShader.CreateLinearGradient(skStart, skEnd, skColorsF, skColorSpace, skColorPos, shaderTileMode, skBoundingBoxTransform);
        }
        else
        {
            if (svgGradientTransform is { } && svgGradientTransform.Count > 0)
            {
                var gradientTransform = TransformsService.ToMatrix(svgGradientTransform);
                var skColorsF = ToSkColorF(skColors);
                return SKShader.CreateLinearGradient(skStart, skEnd, skColorsF, skColorSpace, skColorPos, shaderTileMode, gradientTransform);
            }
            else
            {
                var skColorsF = ToSkColorF(skColors);
                return SKShader.CreateLinearGradient(skStart, skEnd, skColorsF, skColorSpace, skColorPos, shaderTileMode);
            }
        }
    }
}

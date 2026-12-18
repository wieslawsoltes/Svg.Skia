using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg.DataTypes;

namespace Svg.Model.Services;

internal static partial class PaintingService
{

    internal static SKShader CreateTwoPointConicalGradient(SvgRadialGradientServer svgRadialGradientServer, SKRect skBounds, SvgVisualElement svgVisualElement, float opacity, DrawAttributes ignoreAttributes, SKColorSpace skColorSpace)
    {
        var svgReferencedGradientServers = GetLinkedGradientServer(svgRadialGradientServer, svgVisualElement);

        SvgGradientServer? firstSpreadMethod = default;
        SvgGradientServer? firstGradientTransform = default;
        SvgGradientServer? firstGradientUnits = default;
        SvgRadialGradientServer? firstCenterX = default;
        SvgRadialGradientServer? firstCenterY = default;
        SvgRadialGradientServer? firstRadius = default;
        SvgRadialGradientServer? firstFocalX = default;
        SvgRadialGradientServer? firstFocalY = default;
        SvgRadialGradientServer? firstFocalRadius = default;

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

            if (p is SvgRadialGradientServer svgRadialGradientServerHref)
            {
                if (firstCenterX is null)
                {
                    var pCenterX = svgRadialGradientServerHref.CenterX;
                    if (pCenterX != SvgUnit.None && SvgService.TryGetAttribute(svgRadialGradientServerHref, "cx", out _))
                    {
                        firstCenterX = svgRadialGradientServerHref;
                    }
                }
                if (firstCenterY is null)
                {
                    if (svgRadialGradientServerHref.CenterY is { } pCenterY && pCenterY != SvgUnit.None && SvgService.TryGetAttribute(svgRadialGradientServerHref, "cy", out _))
                    {
                        firstCenterY = svgRadialGradientServerHref;
                    }
                }
                if (firstRadius is null)
                {
                    var pRadius = svgRadialGradientServerHref.Radius;
                    if (pRadius != SvgUnit.None && SvgService.TryGetAttribute(svgRadialGradientServerHref, "r", out _))
                    {
                        firstRadius = svgRadialGradientServerHref;
                    }
                }
                if (firstFocalX is null)
                {
                    var pFocalX = svgRadialGradientServerHref.FocalX;
                    if (pFocalX != SvgUnit.None && SvgService.TryGetAttribute(svgRadialGradientServerHref, "fx", out _))
                    {
                        firstFocalX = svgRadialGradientServerHref;
                    }
                }
                if (firstFocalY is null)
                {
                    var pFocalY = svgRadialGradientServerHref.FocalY;
                    if (pFocalY != SvgUnit.None && SvgService.TryGetAttribute(svgRadialGradientServerHref, "fy", out _))
                    {
                        firstFocalY = svgRadialGradientServerHref;
                    }
                }
                if (firstFocalRadius is null)
                {
                    var pFocalRadius = svgRadialGradientServerHref.FocalRadius;
                    if (pFocalRadius != SvgUnit.None && SvgService.TryGetAttribute(svgRadialGradientServerHref, "fr", out _))
                    {
                        firstFocalRadius = svgRadialGradientServerHref;
                    }
                }
            }
        }

        var svgSpreadMethod = firstSpreadMethod?.SpreadMethod ?? SvgGradientSpreadMethod.Pad;
        var svgGradientTransform = firstGradientTransform?.GradientTransform;
        var svgGradientUnits = firstGradientUnits?.GradientUnits ?? SvgCoordinateUnits.ObjectBoundingBox;
        var centerXUnit = firstCenterX?.CenterX ?? new SvgUnit(SvgUnitType.Percentage, 50f);
        var centerYUnit = firstCenterY?.CenterY ?? new SvgUnit(SvgUnitType.Percentage, 50f);
        var radiusUnit = firstRadius?.Radius ?? new SvgUnit(SvgUnitType.Percentage, 50f);
        var focalXUnit = firstFocalX?.FocalX ?? centerXUnit;
        var focalYUnit = firstFocalY?.FocalY ?? centerYUnit;
        var focalRadiusUnit = firstFocalRadius?.FocalRadius ?? new SvgUnit(SvgUnitType.Percentage, 0f);

        var normalizedCenterX = centerXUnit.Normalize(svgGradientUnits);
        var normalizedCenterY = centerYUnit.Normalize(svgGradientUnits);
        var normalizedRadius = radiusUnit.Normalize(svgGradientUnits);
        var normalizedFocalX = focalXUnit.Normalize(svgGradientUnits);
        var normalizedFocalY = focalYUnit.Normalize(svgGradientUnits);

        var centerX = normalizedCenterX.ToDeviceValue(UnitRenderingType.Horizontal, svgRadialGradientServer, skBounds);
        var centerY = normalizedCenterY.ToDeviceValue(UnitRenderingType.Vertical, svgRadialGradientServer, skBounds);

        var radius = normalizedRadius.ToDeviceValue(UnitRenderingType.Other, svgRadialGradientServer, skBounds);
        if (radius < 0f)
        {
            return SKShader.CreateColor(new SKColor(0xFF, 0xFF, 0xFF, 0x00), skColorSpace);
        }

        var focalX = normalizedFocalX.ToDeviceValue(UnitRenderingType.Horizontal, svgRadialGradientServer, skBounds);
        var focalY = normalizedFocalY.ToDeviceValue(UnitRenderingType.Vertical, svgRadialGradientServer, skBounds);
        var focalRadius = focalRadiusUnit.Normalize(svgGradientUnits).ToDeviceValue(UnitRenderingType.Other, svgRadialGradientServer, skBounds);

        if (!IsFinite(centerX) || !IsFinite(centerY) || !IsFinite(radius) ||
            !IsFinite(focalX) || !IsFinite(focalY) || !IsFinite(focalRadius))
        {
            return SKShader.CreateColor(new SKColor(0xFF, 0xFF, 0xFF, 0x00), skColorSpace);
        }

        var skCenter = new SKPoint(centerX, centerY);
        var skFocal = new SKPoint(focalX, focalY);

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

        if (radius == 0.0)
        {
            return SKShader.CreateColor(
                skColors.Length > 0 ? skColors[skColors.Length - 1] : new SKColor(0x00, 0x00, 0x00, 0xFF),
                skColorSpace);
        }

        focalRadius = Math.Max(0f, focalRadius);
        if (svgGradientUnits != SvgCoordinateUnits.ObjectBoundingBox)
        {
            skFocal = CorrectRadialGradientFocalPoint(skCenter, radius, skFocal, focalRadius);
        }

        var isRadialGradient = focalRadius == 0f && skCenter.X == skFocal.X && skCenter.Y == skFocal.Y;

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

            if (isRadialGradient)
            {
                return SKShader.CreateRadialGradient(
                    skCenter, radius,
                    skColorsF, skColorSpace, skColorPos,
                    shaderTileMode,
                    skBoundingBoxTransform);
            }
            else
            {
                return SKShader.CreateTwoPointConicalGradient(
                    skFocal, focalRadius,
                    skCenter, radius,
                    skColorsF, skColorSpace, skColorPos,
                    shaderTileMode,
                    skBoundingBoxTransform);
            }
        }
        else
        {
            if (svgGradientTransform is { } && svgGradientTransform.Count > 0)
            {
                var gradientTransform = TransformsService.ToMatrix(svgGradientTransform);
                var skColorsF = ToSkColorF(skColors);
                if (isRadialGradient)
                {
                    return SKShader.CreateRadialGradient(
                        skCenter, radius,
                        skColorsF, skColorSpace, skColorPos,
                        shaderTileMode,
                        gradientTransform);
                }
                else
                {
                    return SKShader.CreateTwoPointConicalGradient(
                        skFocal, focalRadius,
                        skCenter, radius,
                        skColorsF, skColorSpace, skColorPos,
                        shaderTileMode, gradientTransform);
                }
            }
            else
            {
                var skColorsF = ToSkColorF(skColors);
                if (isRadialGradient)
                {
                    return SKShader.CreateRadialGradient(
                        skCenter, radius,
                        skColorsF, skColorSpace, skColorPos,
                        shaderTileMode);
                }
                else
                {
                    return SKShader.CreateTwoPointConicalGradient(
                        skFocal, focalRadius,
                        skCenter, radius,
                        skColorsF, skColorSpace, skColorPos,
                        shaderTileMode);
                }
            }
        }
    }

    internal static bool IsAntialias(SvgElement svgElement)
    {
        return svgElement.ShapeRendering switch
        {
            SvgShapeRendering.Inherit => true,
            SvgShapeRendering.Auto => true,
            SvgShapeRendering.GeometricPrecision => true,
            SvgShapeRendering.OptimizeSpeed => false,
            SvgShapeRendering.CrispEdges => false,
            _ => true
        };
    }

    internal static SKPoint CorrectRadialGradientFocalPoint(SKPoint center, float radius, SKPoint focal, float focalRadius)
    {
        if (radius <= 0f)
        {
            return focal;
        }

        var maxDistance = Math.Max(0f, radius - Math.Max(0f, focalRadius));
        var dx = focal.X - center.X;
        var dy = focal.Y - center.Y;
        var distance = (float)Math.Sqrt((dx * dx) + (dy * dy));
        if (distance <= maxDistance || distance <= 0f)
        {
            return focal;
        }

        var scale = maxDistance / distance;
        return new SKPoint(center.X + (dx * scale), center.Y + (dy * scale));
    }

    internal static bool IsValidFill(SvgElement svgElement)
    {
        var fill = svgElement.Fill;
        return fill is { }
            && fill != SvgPaintServer.None;
    }

    internal static bool IsValidStroke(SvgElement svgElement, SKRect skBounds)
    {
        var stroke = svgElement.Stroke;
        var strokeWidth = svgElement.StrokeWidth;
        return stroke is { }
            && stroke != SvgPaintServer.None
            && strokeWidth.ToDeviceValue(UnitRenderingType.Other, svgElement, skBounds) > 0f;
    }

    internal static SKPaint? GetOpacityPaint(float opacity)
    {
        if (opacity < 1f)
        {
            return new SKPaint
            {
                IsAntialias = true,
                Color = new SKColor(255, 255, 255, (byte)Math.Round(opacity * 255)),
                Style = SKPaintStyle.StrokeAndFill
            };
        }
        return default;
    }

    internal static SKFontStyleWeight ToFontStyleWeight(SvgFontWeight svgFontWeight)
    {
        var fontWeight = SKFontStyleWeight.Normal;

        switch (svgFontWeight)
        {
            case SvgFontWeight.Inherit:
                // TODO: Implement SvgFontWeight.Inherit
                break;

            case SvgFontWeight.Bolder:
                // TODO: Implement SvgFontWeight.Bolder
                break;

            case SvgFontWeight.Lighter:
                // TODO: Implement SvgFontWeight.Lighter
                break;

            case SvgFontWeight.W100:
                fontWeight = SKFontStyleWeight.Thin;
                break;

            case SvgFontWeight.W200:
                fontWeight = SKFontStyleWeight.ExtraLight;
                break;

            case SvgFontWeight.W300:
                fontWeight = SKFontStyleWeight.Light;
                break;

            case SvgFontWeight.Normal:
            case SvgFontWeight.W400:
                fontWeight = SKFontStyleWeight.Normal;
                break;

            case SvgFontWeight.W500:
                fontWeight = SKFontStyleWeight.Medium;
                break;

            case SvgFontWeight.W600:
                fontWeight = SKFontStyleWeight.SemiBold;
                break;

            case SvgFontWeight.Bold:
            case SvgFontWeight.W700:
                fontWeight = SKFontStyleWeight.Bold;
                break;

            case SvgFontWeight.W800:
                fontWeight = SKFontStyleWeight.ExtraBold;
                break;

            case SvgFontWeight.W900:
                fontWeight = SKFontStyleWeight.Black;
                break;
        }

        return fontWeight;
    }

    internal static SvgFontWeight ResolveFontWeight(SvgElement svgElement, SvgFontWeight requestedWeight)
    {
        if (requestedWeight == SvgFontWeight.Inherit)
        {
            return GetComputedFontWeight(svgElement.Parent);
        }

        if (requestedWeight == SvgFontWeight.Bolder)
        {
            return NormalizeRelativeFontWeight(GetComputedFontWeight(svgElement.Parent)) switch
            {
                SvgFontWeight.W100 => SvgFontWeight.Normal,
                SvgFontWeight.W200 => SvgFontWeight.Normal,
                SvgFontWeight.W300 => SvgFontWeight.Normal,
                SvgFontWeight.W400 => SvgFontWeight.Bold,
                SvgFontWeight.W500 => SvgFontWeight.Bold,
                SvgFontWeight.W600 => SvgFontWeight.W900,
                SvgFontWeight.W700 => SvgFontWeight.W900,
                SvgFontWeight.W800 => SvgFontWeight.W900,
                SvgFontWeight.W900 => SvgFontWeight.W900,
                _ => SvgFontWeight.Bold
            };
        }

        if (requestedWeight == SvgFontWeight.Lighter)
        {
            return NormalizeRelativeFontWeight(GetComputedFontWeight(svgElement.Parent)) switch
            {
                SvgFontWeight.W100 => SvgFontWeight.W100,
                SvgFontWeight.W200 => SvgFontWeight.W100,
                SvgFontWeight.W300 => SvgFontWeight.W100,
                SvgFontWeight.W400 => SvgFontWeight.W100,
                SvgFontWeight.W500 => SvgFontWeight.W100,
                SvgFontWeight.W600 => SvgFontWeight.Normal,
                SvgFontWeight.W700 => SvgFontWeight.Normal,
                SvgFontWeight.W800 => SvgFontWeight.Bold,
                SvgFontWeight.W900 => SvgFontWeight.Bold,
                _ => SvgFontWeight.Normal
            };
        }

        return requestedWeight;
    }

    private static SvgFontWeight GetComputedFontWeight(SvgElement? svgElement)
    {
        if (svgElement is null)
        {
            return SvgFontWeight.Normal;
        }

        return NormalizeRelativeFontWeight(ResolveFontWeight(svgElement, svgElement.FontWeight));
    }

    private static SvgFontWeight NormalizeRelativeFontWeight(SvgFontWeight fontWeight)
    {
        return fontWeight switch
        {
            SvgFontWeight.Normal => SvgFontWeight.W400,
            SvgFontWeight.Bold => SvgFontWeight.W700,
            _ => fontWeight
        };
    }

    internal static SKFontStyleWidth ToFontStyleWidth(SvgFontStretch svgFontStretch)
    {
        var fontWidth = SKFontStyleWidth.Normal;

        switch (svgFontStretch)
        {
            // TODO: Implement SvgFontStretch.Inherit
            case SvgFontStretch.Inherit:
                break;

            case SvgFontStretch.Normal:
                fontWidth = SKFontStyleWidth.Normal;
                break;

            // TODO: Implement SvgFontStretch.Wider
            case SvgFontStretch.Wider:
                break;

            // TODO: Implement SvgFontStretch.Narrower
            case SvgFontStretch.Narrower:
                break;

            case SvgFontStretch.UltraCondensed:
                fontWidth = SKFontStyleWidth.UltraCondensed;
                break;

            case SvgFontStretch.ExtraCondensed:
                fontWidth = SKFontStyleWidth.ExtraCondensed;
                break;

            case SvgFontStretch.Condensed:
                fontWidth = SKFontStyleWidth.Condensed;
                break;

            case SvgFontStretch.SemiCondensed:
                fontWidth = SKFontStyleWidth.SemiCondensed;
                break;

            case SvgFontStretch.SemiExpanded:
                fontWidth = SKFontStyleWidth.SemiExpanded;
                break;

            case SvgFontStretch.Expanded:
                fontWidth = SKFontStyleWidth.Expanded;
                break;

            case SvgFontStretch.ExtraExpanded:
                fontWidth = SKFontStyleWidth.ExtraExpanded;
                break;

            case SvgFontStretch.UltraExpanded:
                fontWidth = SKFontStyleWidth.UltraExpanded;
                break;
        }

        return fontWidth;
    }

    internal static bool IsRightToLeft(SvgTextBase svgText)
    {
        for (SvgElement? current = svgText; current is not null; current = current.Parent)
        {
            if (current.TryGetOwnCascadedStyleValue("direction", out var direction) &&
                !string.IsNullOrWhiteSpace(direction) &&
                TryResolveDeclaredDirection(direction, out var isRightToLeft))
            {
                return isRightToLeft;
            }

            if (current is SvgTextSpan &&
                current.TryGetAttribute("writing-mode", out _))
            {
                continue;
            }

            if (current.TryGetAttribute("writing-mode", out var writingMode) &&
                !string.IsNullOrWhiteSpace(writingMode))
            {
                if (IsRightToLeftWritingModeValue(writingMode))
                {
                    return true;
                }
            }
        }

        return false;
    }

    internal static bool IsVerticalWritingMode(SvgTextBase svgText)
    {
        for (SvgElement? current = svgText; current is not null; current = current.Parent)
        {
            if (current is SvgTextSpan &&
                current.TryGetAttribute("writing-mode", out _))
            {
                continue;
            }

            if (!current.TryGetAttribute("writing-mode", out var writingMode) ||
                string.IsNullOrWhiteSpace(writingMode))
            {
                continue;
            }

            return IsVerticalWritingModeValue(writingMode);
        }

        return false;
    }

    private static bool TryResolveDeclaredDirection(string direction, out bool isRightToLeft)
    {
        var normalized = direction.AsSpan().Trim();
        if (normalized.Equals("rtl".AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            isRightToLeft = true;
            return true;
        }

        if (normalized.Equals("ltr".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
            normalized.Equals("initial".AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            isRightToLeft = false;
            return true;
        }

        isRightToLeft = false;
        return false;
    }

    private static bool IsRightToLeftWritingModeValue(string writingMode)
    {
        var normalized = writingMode.AsSpan().Trim();
        return normalized.Equals("rl".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
               normalized.Equals("rl-tb".AsSpan(), StringComparison.OrdinalIgnoreCase);
    }
}

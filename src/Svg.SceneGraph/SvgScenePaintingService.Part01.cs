using System;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg;
using Svg.DataTypes;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal static partial class SvgScenePaintingService
{

    private static bool TryApplyContextPaintServer(
        SvgVisualElement svgVisualElement,
        SvgContextPaintServer svgContextPaintServer,
        float opacity,
        SKRect skBounds,
        SKPaint skPaint,
        bool forStroke,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgSceneContextPaint? contextPaint,
        GradientPaintCache? gradientPaintCache,
        int contextPaintDepth)
    {
        if (contextPaint is null ||
            ReferenceEquals(svgVisualElement, contextPaint.Element) ||
            contextPaintDepth >= 8)
        {
            return false;
        }

        var contextServer = svgContextPaintServer.Kind == SvgContextPaintKind.Stroke
            ? contextPaint.Element.Stroke
            : contextPaint.Element.Fill;
        var resolvedContextServer = SvgDeferredPaintServer.TryGet<SvgPaintServer>(contextServer, contextPaint.Element);
        var contextServerBounds = resolvedContextServer is SvgPatternServer
            ? SKRect.Create(0f, 0f, contextPaint.Bounds.Width, contextPaint.Bounds.Height)
            : contextPaint.Bounds;

        return TryApplyPaintServer(
            svgVisualElement,
            contextServer,
            opacity,
            contextServerBounds,
            skPaint,
            forStroke,
            assetLoader,
            ignoreAttributes,
            contextPaint.Parent,
            gradientPaintCache,
            contextPaintDepth + 1);
    }

    private static bool TryApplyColor(
        SvgVisualElement svgVisualElement,
        SvgColourServer svgColourServer,
        float opacity,
        SKPaint skPaint,
        DrawAttributes ignoreAttributes)
    {
        var skColor = GetColor(svgColourServer, opacity, ignoreAttributes);
        var colorInterpolation = GetColorInterpolation(svgVisualElement);
        var isLinearRgb = colorInterpolation == SvgColourInterpolation.LinearRGB;

        if (colorInterpolation == SvgColourInterpolation.SRGB)
        {
            skPaint.Color = skColor;
            skPaint.Shader = null;
            return true;
        }

        var skColorSpace = isLinearRgb ? SKColorSpace.SrgbLinear : SKColorSpace.Srgb;
        if (isLinearRgb)
        {
            skColor = ToLinear(skColor);
        }

        var shader = SKShader.CreateColor(skColor, skColorSpace);
        if (shader is null)
        {
            return false;
        }

        skPaint.Shader = shader;
        return true;
    }

    private static bool TryApplyFallbackColor(
        SvgPaintServer? fallbackServer,
        float opacity,
        SKPaint skPaint,
        DrawAttributes ignoreAttributes,
        SKColorSpace skColorSpace)
    {
        if (fallbackServer is not SvgColourServer svgColourServerFallback)
        {
            return false;
        }

        var skColor = GetColor(svgColourServerFallback, opacity, ignoreAttributes);
        if (skColorSpace == SKColorSpace.Srgb)
        {
            skPaint.Color = skColor;
            skPaint.Shader = null;
            return true;
        }

        if (skColorSpace == SKColorSpace.SrgbLinear)
        {
            skColor = ToLinear(skColor);
        }

        var shader = SKShader.CreateColor(skColor, skColorSpace);
        if (shader is null)
        {
            return false;
        }

        skPaint.Shader = shader;
        return true;
    }

    private static bool TryApplyFallbackPaintServer(
        SvgVisualElement svgVisualElement,
        SvgPaintServer? fallbackServer,
        float opacity,
        SKRect skBounds,
        SKPaint skPaint,
        bool forStroke,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgSceneContextPaint? contextPaint,
        GradientPaintCache? gradientPaintCache,
        int contextPaintDepth,
        SKColorSpace skColorSpace)
    {
        if (fallbackServer is null || fallbackServer == SvgPaintServer.None || fallbackServer == SvgPaintServer.NotSet)
        {
            return false;
        }

        if (fallbackServer is SvgColourServer)
        {
            return TryApplyFallbackColor(fallbackServer, opacity, skPaint, ignoreAttributes, skColorSpace);
        }

        return TryApplyPaintServer(
            svgVisualElement,
            fallbackServer,
            opacity,
            skBounds,
            skPaint,
            forStroke,
            assetLoader,
            ignoreAttributes,
            contextPaint,
            gradientPaintCache,
            contextPaintDepth + 1);
    }

    private static SKColor GetColor(SvgColourServer svgColourServer, float opacity, DrawAttributes ignoreAttributes)
    {
        var colour = svgColourServer.Colour;
        var alpha = ignoreAttributes.Has(DrawAttributes.Opacity)
            ? svgColourServer.Colour.A
            : CombineWithOpacity(svgColourServer.Colour.A, opacity);

        return new SKColor(colour.R, colour.G, colour.B, alpha);
    }

    private static byte CombineWithOpacity(byte alpha, float opacity)
    {
        return (byte)Math.Round(opacity * (alpha / 255.0) * 255.0);
    }

    private static SKColor ToLinear(SKColor color)
    {
        var r = (byte)Math.Round(FilterEffectsService.SRGBToLinear(color.Red / 255f) * 255f);
        var g = (byte)Math.Round(FilterEffectsService.SRGBToLinear(color.Green / 255f) * 255f);
        var b = (byte)Math.Round(FilterEffectsService.SRGBToLinear(color.Blue / 255f) * 255f);
        return new SKColor(r, g, b, color.Alpha);
    }

    private static SvgColourInterpolation GetColorInterpolation(SvgElement svgElement)
    {
        return svgElement.ColorInterpolation switch
        {
            SvgColourInterpolation.Auto => SvgColourInterpolation.SRGB,
            SvgColourInterpolation.LinearRGB => SvgColourInterpolation.LinearRGB,
            _ => SvgColourInterpolation.SRGB,
        };
    }

    private static SKPathEffect? CreateDash(SvgElement svgElement, SKRect skBounds, SKPath? geometryPath)
    {
        var strokeDashArray = svgElement.StrokeDashArray;
        var strokeDashOffset = svgElement.StrokeDashOffset;
        var count = strokeDashArray.Count;

        if (strokeDashArray is null || count <= 0)
        {
            return null;
        }

        var isOdd = count % 2 != 0;
        var sum = 0f;
        var intervals = new float[isOdd ? count * 2 : count];
        var normalization = SvgGeometryService.CreatePathLengthNormalization(svgElement, geometryPath);
        for (var i = 0; i < count; i++)
        {
            var dash = normalization.ToActualDistance(strokeDashArray[i].ToDeviceValue(UnitRenderingType.Other, svgElement, skBounds));
            if (dash < 0f)
            {
                return null;
            }

            intervals[i] = dash;
            if (isOdd)
            {
                intervals[i + count] = dash;
            }

            sum += dash;
        }

        if (sum <= 0f)
        {
            return null;
        }

        var phase = normalization.ToActualDistance(strokeDashOffset.ToDeviceValue(UnitRenderingType.Other, svgElement, skBounds));
        return SKPathEffect.CreateDash(intervals, phase);
    }

    private static void SetDash(SvgVisualElement svgVisualElement, SKPaint skPaint, SKRect skBounds, SKPath? geometryPath)
    {
        if (CreateDash(svgVisualElement, skBounds, geometryPath) is { } dash)
        {
            skPaint.PathEffect = dash;
        }
    }

    internal static bool HasNoGradientStops(SvgGradientServer svgGradientServer, SvgVisualElement svgVisualElement)
    {
        var chain = GetLinkedGradientServers(svgGradientServer, svgVisualElement);
        for (var i = 0; i < chain.Count; i++)
        {
            if (chain[i].Stops.Count > 0)
            {
                return false;
            }
        }

        return true;
    }

    private static GradientServerChain GetLinkedGradientServers(SvgGradientServer svgGradientServer, SvgVisualElement svgVisualElement)
    {
        if (!svgGradientServer.PassesConditionalProcessing(DrawAttributes.None))
        {
            return default;
        }

        if (!svgGradientServer.TryGetEffectiveHrefString(out _))
        {
            return new GradientServerChain(svgGradientServer);
        }

        var gradientServers = new List<SvgGradientServer>();
        var visited = new HashSet<SvgGradientServer>();
        var currentGradientServer = svgGradientServer;
        do
        {
            if (!visited.Add(currentGradientServer))
            {
                break;
            }

            if (!currentGradientServer.PassesConditionalProcessing(DrawAttributes.None))
            {
                break;
            }

            SvgProcessingLimits.CheckDepth(gradientServers.Count + 1, SvgProcessingLimits.MaximumReferenceDepth, "gradient reference nesting");
            gradientServers.Add(currentGradientServer);
            currentGradientServer = SvgDeferredPaintServer.TryGet<SvgGradientServer>(currentGradientServer.InheritGradient, svgVisualElement);
        } while (currentGradientServer is not null);

        return new GradientServerChain(gradientServers);
    }

    private static bool TryCreateGradientStops(
        SvgGradientServer rootGradientServer,
        GradientServerChain svgReferencedGradientServers,
        float opacity,
        DrawAttributes ignoreAttributes,
        bool isLinearRgb,
        GradientPaintCache? gradientPaintCache,
        out SKColor singleColor,
        out SKColorF[]? colors,
        out float[]? colorPos)
    {
        singleColor = default;
        colors = null;
        colorPos = null;

        if (gradientPaintCache is not null &&
            gradientPaintCache.TryGetStops(rootGradientServer, opacity, ignoreAttributes, isLinearRgb, out var cachedEntry))
        {
            return TryGetCachedGradientStops(cachedEntry, out singleColor, out colors, out colorPos);
        }

        for (var i = 0; i < svgReferencedGradientServers.Count; i++)
        {
            var svgReferencedGradientServer = svgReferencedGradientServers[i];
            var stops = svgReferencedGradientServer.Stops;
            if (stops.Count == 0)
            {
                continue;
            }

            if (stops.Count == 1)
            {
                if (TryGetGradientStopColor(stops[0], opacity, ignoreAttributes, isLinearRgb, out singleColor))
                {
                    gradientPaintCache?.SetStops(
                        rootGradientServer,
                        opacity,
                        ignoreAttributes,
                        isLinearRgb,
                        new GradientStopCacheEntry(singleColor));
                    return true;
                }

                continue;
            }

            colors = new SKColorF[stops.Count];
            colorPos = new float[stops.Count];
            var stopCount = FillGradientStops(stops, opacity, ignoreAttributes, isLinearRgb, colors, colorPos);
            if (stopCount == 0)
            {
                colors = null;
                colorPos = null;
                continue;
            }

            if (stopCount == 1)
            {
                singleColor = (SKColor)colors[0];
                colors = null;
                colorPos = null;
                gradientPaintCache?.SetStops(
                    rootGradientServer,
                    opacity,
                    ignoreAttributes,
                    isLinearRgb,
                    new GradientStopCacheEntry(singleColor));
                return true;
            }

            if (stopCount != stops.Count)
            {
                Array.Resize(ref colors, stopCount);
                Array.Resize(ref colorPos, stopCount);
            }

            AdjustStopColorPos(colorPos);
            gradientPaintCache?.SetStops(
                rootGradientServer,
                opacity,
                ignoreAttributes,
                isLinearRgb,
                new GradientStopCacheEntry(colors, colorPos));
            return true;
        }

        gradientPaintCache?.SetStops(
            rootGradientServer,
            opacity,
            ignoreAttributes,
            isLinearRgb,
            GradientStopCacheEntry.Empty);
        return false;
    }

    private static bool TryGetCachedGradientStops(
        GradientStopCacheEntry entry,
        out SKColor singleColor,
        out SKColorF[]? colors,
        out float[]? colorPos)
    {
        singleColor = entry.SingleColor;
        colors = entry.Colors;
        colorPos = entry.ColorPos;
        return entry.HasStops;
    }

    private static int FillGradientStops(
        List<SvgGradientStop> stops,
        float opacity,
        DrawAttributes ignoreAttributes,
        bool isLinearRgb,
        SKColorF[] colors,
        float[] colorPos)
    {
        var index = 0;
        for (var i = 0; i < stops.Count; i++)
        {
            var svgGradientStop = stops[i];
            if (!TryGetGradientStopColor(svgGradientStop, opacity, ignoreAttributes, isLinearRgb, out var stopColor))
            {
                continue;
            }

            colors[index] = stopColor;
            colorPos[index] = GetGradientStopOffset(svgGradientStop);
            index++;
        }

        return index;
    }

    private static bool TryGetGradientStopColor(
        SvgGradientStop svgGradientStop,
        float opacity,
        DrawAttributes ignoreAttributes,
        bool isLinearRgb,
        out SKColor color)
    {
        color = default;
        if (!TryGetGradientStopColorServer(svgGradientStop, ignoreAttributes, out var stopColorSvgColourServer))
        {
            return false;
        }

        color = CreateGradientStopColor(svgGradientStop, stopColorSvgColourServer, opacity, ignoreAttributes, isLinearRgb);
        return true;
    }

    private static bool TryGetGradientStopColorServer(
        SvgGradientStop svgGradientStop,
        DrawAttributes ignoreAttributes,
        out SvgColourServer stopColorSvgColourServer)
    {
        stopColorSvgColourServer = null!;

        if (!svgGradientStop.PassesConditionalProcessing(ignoreAttributes))
        {
            return false;
        }

        var server = svgGradientStop.StopColor;
        if (server is SvgDeferredPaintServer svgDeferredPaintServer)
        {
            // Match the model-path behavior: stop-level currentColor/inherit must resolve
            // against the gradient definition tree rather than the referencing element.
            server = SvgDeferredPaintServer.TryGet<SvgPaintServer>(svgDeferredPaintServer, svgGradientStop);
        }

        if (server is not SvgColourServer colorServer)
        {
            return false;
        }

        stopColorSvgColourServer = colorServer;
        return true;
    }

    private static SKColor CreateGradientStopColor(
        SvgGradientStop svgGradientStop,
        SvgColourServer stopColorSvgColourServer,
        float opacity,
        DrawAttributes ignoreAttributes,
        bool isLinearRgb)
    {
        var stopOpacity = AdjustSvgOpacity(svgGradientStop.StopOpacity);
        var stopColor = GetColor(stopColorSvgColourServer, opacity * stopOpacity, ignoreAttributes);
        return isLinearRgb ? ToLinear(stopColor) : stopColor;
    }

    private static void AdjustStopColorPos(float[] colorPos)
    {
        var maxPos = float.MinValue;
        for (var i = 0; i < colorPos.Length; i++)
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
}

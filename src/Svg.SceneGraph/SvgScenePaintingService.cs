using System;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg;
using Svg.DataTypes;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal sealed class SvgSceneContextPaint
{
    public SvgSceneContextPaint(SvgVisualElement element, SKRect bounds, SvgSceneContextPaint? parent)
    {
        Element = element;
        Bounds = bounds;
        Parent = parent;
    }

    public SvgVisualElement Element { get; }

    public SKRect Bounds { get; }

    public SvgSceneContextPaint? Parent { get; }
}

internal static partial class SvgScenePaintingService
{
    internal const float InitialStrokeMiterLimit = 4f;

    /// <summary>
    /// SVG 1.1 11.4 (painting.StrokeProperties#7, #8): a stroke-miterlimit must be a number greater
    /// than or equal to 1; any other value is an error, so the declaration is ignored and the value
    /// inherited from the nearest ancestor with a valid declaration (or the initial value 4) applies.
    /// </summary>
    internal static float ResolveStrokeMiterLimit(SvgElement element)
    {
        for (var current = element; current is not null; current = current.Parent)
        {
            if (current.Attributes.TryGetValue("stroke-miterlimit", out var value)
                && value is float limit
                && IsValidStrokeMiterLimit(limit))
            {
                return limit;
            }
        }

        return InitialStrokeMiterLimit;
    }

    internal static bool IsValidStrokeMiterLimit(float value)
        => value >= 1f && !float.IsInfinity(value);

    internal readonly record struct SolidFillPaintCacheKey(bool IsAntialias, SKColor Color, bool LinearRgb);

    internal sealed class GradientPaintCache
    {
        private Dictionary<GradientStopCacheKey, GradientStopCacheEntry>? _stops;

        internal bool TryGetStops(
            SvgGradientServer root,
            float opacity,
            DrawAttributes ignoreAttributes,
            bool isLinearRgb,
            out GradientStopCacheEntry entry)
        {
            if (_stops is null)
            {
                entry = default;
                return false;
            }

            return _stops.TryGetValue(
                new GradientStopCacheKey(root, opacity, ignoreAttributes, isLinearRgb),
                out entry);
        }

        internal void SetStops(
            SvgGradientServer root,
            float opacity,
            DrawAttributes ignoreAttributes,
            bool isLinearRgb,
            GradientStopCacheEntry entry)
        {
            _stops ??= new Dictionary<GradientStopCacheKey, GradientStopCacheEntry>();
            _stops[new GradientStopCacheKey(root, opacity, ignoreAttributes, isLinearRgb)] = entry;
        }
    }

    private readonly record struct GradientStopCacheKey(
        SvgGradientServer Root,
        float Opacity,
        DrawAttributes IgnoreAttributes,
        bool IsLinearRgb);

    internal readonly struct GradientStopCacheEntry
    {
        public GradientStopCacheEntry(SKColor singleColor)
        {
            HasStops = true;
            SingleColor = singleColor;
            Colors = null;
            ColorPos = null;
        }

        public GradientStopCacheEntry(SKColorF[] colors, float[] colorPos)
        {
            HasStops = true;
            SingleColor = default;
            Colors = colors;
            ColorPos = colorPos;
        }

        public static GradientStopCacheEntry Empty { get; } = new();

        public bool HasStops { get; }

        public SKColor SingleColor { get; }

        public SKColorF[]? Colors { get; }

        public float[]? ColorPos { get; }
    }

    private readonly struct GradientServerChain
    {
        private readonly SvgGradientServer? _single;
        private readonly List<SvgGradientServer>? _servers;

        public GradientServerChain(SvgGradientServer single)
        {
            _single = single;
            _servers = null;
        }

        public GradientServerChain(List<SvgGradientServer> servers)
        {
            _single = null;
            _servers = servers;
        }

        public int Count => _servers?.Count ?? (_single is null ? 0 : 1);

        public SvgGradientServer this[int index]
        {
            get
            {
                if (_servers is not null)
                {
                    return _servers[index];
                }

                if (index == 0 && _single is not null)
                {
                    return _single;
                }

                throw new ArgumentOutOfRangeException(nameof(index));
            }
        }
    }

    private const int MaxVisiblePatternOverflowCopies = 256;

    [ThreadStatic]
    private static HashSet<SvgPatternServer>? s_activePatternServers;

    internal static float AdjustSvgOpacity(float opacity)
    {
        return Math.Min(Math.Max(opacity, 0f), 1f);
    }

    internal static SKPaint? GetOpacityPaint(float opacity)
    {
        var adjustedOpacity = AdjustSvgOpacity(opacity);
        if (adjustedOpacity >= 1f)
        {
            return null;
        }

        return new SKPaint
        {
            IsAntialias = true,
            Color = new SKColor(255, 255, 255, (byte)Math.Round(adjustedOpacity * 255f)),
            Style = SKPaintStyle.StrokeAndFill
        };
    }

    internal static bool IsValidFill(SvgElement svgElement)
    {
        return IsValidHitTestPaintServer(svgElement.Fill, svgElement);
    }

    internal static bool IsValidStroke(SvgElement svgElement, SKRect skBounds)
    {
        var stroke = svgElement.Stroke;
        var strokeWidth = svgElement.StrokeWidth;
        return IsValidHitTestPaintServer(stroke, svgElement)
            && strokeWidth.ToDeviceValue(UnitRenderingType.Other, svgElement, skBounds) > 0f;
    }

    private static bool IsValidHitTestPaintServer(SvgPaintServer? server, SvgElement owner, int depth = 0)
    {
        using var processingScope = SvgProcessingLimits.Enter("paint server resolution");
        if (server is null || server == SvgPaintServer.None || depth >= 8)
        {
            return false;
        }

        if (server is SvgDeferredPaintServer deferredServer)
        {
            var resolved = SvgDeferredPaintServer.TryGet<SvgPaintServer>(deferredServer, owner);
            if (resolved is not null)
            {
                return IsValidHitTestPaintServer(resolved, owner, depth + 1);
            }

            return IsValidHitTestPaintServer(deferredServer.FallbackServer, owner, depth + 1);
        }

        return true;
    }

    internal static SKPaint? GetFillPaint(
        SvgVisualElement svgVisualElement,
        SKRect skBounds,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgSceneContextPaint? contextPaint = null,
        GradientPaintCache? gradientPaintCache = null)
    {
        var skPaint = new SKPaint
        {
            IsAntialias = PaintingService.IsAntialias(svgVisualElement),
            Style = SKPaintStyle.Fill
        };

        var opacity = AdjustSvgOpacity(svgVisualElement.FillOpacity);
        return TryApplyPaintServer(
                svgVisualElement,
                svgVisualElement.Fill,
                opacity,
                skBounds,
                skPaint,
                forStroke: false,
                assetLoader,
                ignoreAttributes,
                contextPaint,
                gradientPaintCache)
            ? skPaint
            : null;
    }

    internal static bool TryCreateSolidFillPaintCacheKey(
        SvgVisualElement svgVisualElement,
        DrawAttributes ignoreAttributes,
        out SolidFillPaintCacheKey key)
    {
        key = default;

        if (svgVisualElement.Fill is not SvgColourServer svgColourServer)
        {
            return false;
        }

        var colorInterpolation = GetColorInterpolation(svgVisualElement);
        var isLinearRgb = colorInterpolation == SvgColourInterpolation.LinearRGB;
        var opacity = AdjustSvgOpacity(svgVisualElement.FillOpacity);
        var skColor = GetColor(svgColourServer, opacity, ignoreAttributes);
        if (isLinearRgb)
        {
            skColor = ToLinear(skColor);
        }

        key = new SolidFillPaintCacheKey(
            PaintingService.IsAntialias(svgVisualElement),
            skColor,
            isLinearRgb);
        return true;
    }

    internal static SKPaint CreateSolidFillPaint(SolidFillPaintCacheKey key)
    {
        var paint = new SKPaint
        {
            IsAntialias = key.IsAntialias,
            Style = SKPaintStyle.Fill
        };

        if (!key.LinearRgb)
        {
            paint.Color = key.Color;
            return paint;
        }

        paint.Shader = SKShader.CreateColor(key.Color, SKColorSpace.SrgbLinear);
        return paint;
    }

    internal static SKPaint? GetStrokePaint(
        SvgVisualElement svgVisualElement,
        SKRect skBounds,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgSceneContextPaint? contextPaint = null,
        SKPath? geometryPath = null,
        GradientPaintCache? gradientPaintCache = null)
    {
        var skPaint = new SKPaint
        {
            IsAntialias = PaintingService.IsAntialias(svgVisualElement),
            Style = SKPaintStyle.Stroke
        };

        var opacity = AdjustSvgOpacity(svgVisualElement.StrokeOpacity);
        if (!TryApplyPaintServer(
                svgVisualElement,
                svgVisualElement.Stroke,
                opacity,
                skBounds,
                skPaint,
                forStroke: true,
                assetLoader,
                ignoreAttributes,
                contextPaint,
                gradientPaintCache))
        {
            return null;
        }

        skPaint.StrokeCap = svgVisualElement.StrokeLineCap switch
        {
            SvgStrokeLineCap.Round => SKStrokeCap.Round,
            SvgStrokeLineCap.Square => SKStrokeCap.Square,
            _ => SKStrokeCap.Butt
        };

        skPaint.StrokeJoin = svgVisualElement.StrokeLineJoin switch
        {
            SvgStrokeLineJoin.Round => SKStrokeJoin.Round,
            SvgStrokeLineJoin.Bevel => SKStrokeJoin.Bevel,
            _ => SKStrokeJoin.Miter
        };

        skPaint.StrokeMiter = ResolveStrokeMiterLimit(svgVisualElement);
        skPaint.StrokeWidth = svgVisualElement.StrokeWidth.ToDeviceValue(UnitRenderingType.Other, svgVisualElement, skBounds);
        skPaint.IsStrokeNonScaling = svgVisualElement.VectorEffect == SvgVectorEffect.NonScalingStroke;

        if (svgVisualElement.StrokeDashArray is { })
        {
            SetDash(svgVisualElement, skPaint, skBounds, geometryPath);
        }

        return skPaint;
    }

    private static bool TryApplyPaintServer(
        SvgVisualElement svgVisualElement,
        SvgPaintServer? server,
        float opacity,
        SKRect skBounds,
        SKPaint skPaint,
        bool forStroke,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgSceneContextPaint? contextPaint,
        GradientPaintCache? gradientPaintCache,
        int contextPaintDepth = 0)
    {
        using var processingScope = SvgProcessingLimits.Enter("paint server resolution");
        if (server is null)
        {
            return false;
        }

        var fallbackServer = SvgPaintServer.None;
        if (server is SvgDeferredPaintServer deferredServer)
        {
            server = SvgDeferredPaintServer.TryGet<SvgPaintServer>(deferredServer, svgVisualElement);
            fallbackServer = deferredServer.FallbackServer;
            if (server is null)
            {
                server = fallbackServer ?? SvgPaintServer.NotSet;
                fallbackServer = null;
            }
        }

        if (server == SvgPaintServer.None)
        {
            return false;
        }

        if (server is SvgGradientServer or SvgPatternServer &&
            server is SvgElement serverElement &&
            !serverElement.PassesConditionalProcessing(ignoreAttributes))
        {
            return TryApplyFallbackPaintServer(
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
                contextPaintDepth,
                SKColorSpace.Srgb);
        }

        switch (server)
        {
            case SvgContextPaintServer svgContextPaintServer:
                return TryApplyContextPaintServer(
                    svgVisualElement,
                    svgContextPaintServer,
                    opacity,
                    skBounds,
                    skPaint,
                    forStroke,
                    assetLoader,
                    ignoreAttributes,
                    contextPaint,
                    gradientPaintCache,
                    contextPaintDepth);

            case SvgColourServer svgColourServer:
                return TryApplyColor(svgVisualElement, svgColourServer, opacity, skPaint, ignoreAttributes);

            case SvgPatternServer svgPatternServer:
                {
                    var colorInterpolation = GetColorInterpolation(svgVisualElement);
                    var isLinearRgb = colorInterpolation == SvgColourInterpolation.LinearRGB;
                    var skColorSpace = isLinearRgb ? SKColorSpace.SrgbLinear : SKColorSpace.Srgb;
                    var skPatternShader = CreatePatternShader(svgPatternServer, skBounds, svgVisualElement, opacity, assetLoader, ignoreAttributes);
                    if (skPatternShader is not null)
                    {
                        skPaint.Shader = skPatternShader;
                        return true;
                    }

                    return TryApplyFallbackPaintServer(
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
                        contextPaintDepth,
                        skColorSpace);
                }

            case SvgLinearGradientServer svgLinearGradientServer:
                {
                    var colorInterpolation = GetColorInterpolation(svgLinearGradientServer);
                    var isLinearRgb = colorInterpolation == SvgColourInterpolation.LinearRGB;
                    var skColorSpace = isLinearRgb ? SKColorSpace.SrgbLinear : SKColorSpace.Srgb;

                    // SVG 1.1 13.2.4 (pservers.GradientStops#1): no stops paints as 'none'; the
                    // url() fallback is only for references that cannot be used.
                    if (HasNoGradientStops(svgLinearGradientServer, svgVisualElement))
                    {
                        return false;
                    }

                    if (svgLinearGradientServer.GradientUnits == SvgCoordinateUnits.ObjectBoundingBox &&
                        (skBounds.Width == 0f || skBounds.Height == 0f))
                    {
                        return TryApplyFallbackPaintServer(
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
                            contextPaintDepth,
                            skColorSpace);
                    }

                    var shader = CreateLinearGradient(svgLinearGradientServer, skBounds, svgVisualElement, opacity, ignoreAttributes, skColorSpace, gradientPaintCache);
                    if (shader is null)
                    {
                        return TryApplyFallbackPaintServer(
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
                            contextPaintDepth,
                            skColorSpace);
                    }

                    skPaint.Shader = shader;
                    return true;
                }

            case SvgRadialGradientServer svgRadialGradientServer:
                {
                    var colorInterpolation = GetColorInterpolation(svgRadialGradientServer);
                    var isLinearRgb = colorInterpolation == SvgColourInterpolation.LinearRGB;
                    var skColorSpace = isLinearRgb ? SKColorSpace.SrgbLinear : SKColorSpace.Srgb;

                    // SVG 1.1 13.2.4 (pservers.GradientStops#1): no stops paints as 'none'; the
                    // url() fallback is only for references that cannot be used.
                    if (HasNoGradientStops(svgRadialGradientServer, svgVisualElement))
                    {
                        return false;
                    }

                    if (svgRadialGradientServer.GradientUnits == SvgCoordinateUnits.ObjectBoundingBox &&
                        (skBounds.Width == 0f || skBounds.Height == 0f))
                    {
                        return TryApplyFallbackPaintServer(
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
                            contextPaintDepth,
                            skColorSpace);
                    }

                    var shader = CreateTwoPointConicalGradient(svgRadialGradientServer, skBounds, svgVisualElement, opacity, ignoreAttributes, skColorSpace, gradientPaintCache);
                    if (shader is null)
                    {
                        return TryApplyFallbackPaintServer(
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
                            contextPaintDepth,
                            skColorSpace);
                    }

                    skPaint.Shader = shader;
                    return true;
                }

            case SvgDeferredPaintServer svgDeferredPaintServer:
                return TryApplyPaintServer(
                    svgVisualElement,
                    svgDeferredPaintServer,
                    opacity,
                    skBounds,
                    skPaint,
                    forStroke,
                    assetLoader,
                    ignoreAttributes,
                    contextPaint,
                    gradientPaintCache,
                    contextPaintDepth);

            default:
                return false;
        }
    }
}

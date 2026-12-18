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

    private static bool CanCacheTransparentBlackRegion(SKRect region)
        => IsFinite(region.Left) &&
           IsFinite(region.Top) &&
           IsFinite(region.Right) &&
           IsFinite(region.Bottom);

    private static SKImageFilter CreateTransparentBlackFilter(SKRect region)
    {
        var recorder = new SKPictureRecorder();
        recorder.BeginRecording(region);
        var picture = recorder.EndRecording();
        return SKImageFilter.CreatePicture(picture, region);
    }

    private static SKImageFilter CreateAlphaOnlyFilter(SKImageFilter input, SKRect? cropRect = null)
    {
        var matrix = new float[20]
        {
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 1f, 0f
        };

        var skColorFilter = SKColorFilter.CreateColorMatrix(matrix);
        return SKImageFilter.CreateColorFilter(skColorFilter, input, cropRect);
    }

    private SvgSceneFilterResult? GetInputFilter(string? inputKey, SvgColourInterpolation dstColorSpace, SKRect cullRect, bool isFirst)
    {
        if (string.IsNullOrWhiteSpace(inputKey))
        {
            if (!isFirst)
            {
                return _lastResult;
            }

            if (_results.ContainsKey(SourceGraphic))
            {
                return _results[SourceGraphic];
            }

            _usesTargetSourcePicture = true;
            var skPicture = _filterSource.SourceGraphic(cullRect);
            if (skPicture is { })
            {
                var skImageFilter = GetGraphic(skPicture, cullRect);
                if (skImageFilter is { })
                {
                    var srcColorSpace = SvgColourInterpolation.SRGB;
                    _results[SourceGraphic] = new SvgSceneFilterResult(SourceGraphic, skImageFilter, srcColorSpace);
                    return _results[SourceGraphic];
                }
            }
            return default;
        }

        if (_results.ContainsKey(inputKey!))
        {
            return _results[inputKey!];
        }

        switch (inputKey)
        {
            case SourceGraphic:
                {
                    _usesTargetSourcePicture = true;
                    var skPicture = _filterSource.SourceGraphic(cullRect);
                    if (skPicture is { })
                    {
                        var skImageFilter = GetGraphic(skPicture, cullRect);
                        if (skImageFilter is { })
                        {
                            var srcColorSpace = SvgColourInterpolation.SRGB;
                            _results[SourceGraphic] = new SvgSceneFilterResult(SourceGraphic, skImageFilter, srcColorSpace);
                            return _results[SourceGraphic];
                        }
                    }

                    break;
                }
            case SourceAlpha:
                {
                    if (_results.TryGetValue(SourceGraphic, out var sourceGraphicFilterResult))
                    {
                        var skImageFilter = CreateAlphaOnlyFilter(sourceGraphicFilterResult.Filter);
                        _results[SourceAlpha] = new SvgSceneFilterResult(SourceAlpha, skImageFilter, SvgColourInterpolation.SRGB);
                        return _results[SourceAlpha];
                    }

                    _usesTargetSourcePicture = true;
                    var skPicture = _filterSource.SourceGraphic(cullRect);
                    if (skPicture is { })
                    {
                        var skImageFilter = GetAlpha(skPicture, cullRect);
                        if (skImageFilter is { })
                        {
                            var srcColorSpace = SvgColourInterpolation.SRGB;
                            _results[SourceAlpha] = new SvgSceneFilterResult(SourceAlpha, skImageFilter, srcColorSpace);
                            return _results[SourceAlpha];
                        }
                    }

                    break;
                }
            case BackgroundImage:
                {
                    if (!IsFilterBackgroundInputEnabled(_assetLoader))
                    {
                        var skImageFilter = GetTransparentBlackImage(cullRect);
                        var srcColorSpace = SvgColourInterpolation.SRGB;
                        _results[BackgroundImage] = new SvgSceneFilterResult(BackgroundImage, skImageFilter, srcColorSpace);
                        return _results[BackgroundImage];
                    }

                    _usesTargetSourcePicture = true;
                    var skPicture = _filterSource.BackgroundImage(cullRect);
                    if (skPicture is { })
                    {
                        var skImageFilter = GetGraphic(skPicture, cullRect);
                        if (skImageFilter is { })
                        {
                            var srcColorSpace = SvgColourInterpolation.SRGB;
                            _results[BackgroundImage] = new SvgSceneFilterResult(BackgroundImage, skImageFilter, srcColorSpace);
                            return _results[BackgroundImage];
                        }
                    }
                    else
                    {
                        var skImageFilter = GetTransparentBlackImage(cullRect);
                        var srcColorSpace = SvgColourInterpolation.SRGB;
                        _results[BackgroundImage] = new SvgSceneFilterResult(BackgroundImage, skImageFilter, srcColorSpace);
                        return _results[BackgroundImage];
                    }

                    break;
                }
            case BackgroundAlpha:
                {
                    if (!IsFilterBackgroundInputEnabled(_assetLoader))
                    {
                        var skImageFilter = GetTransparentBlackAlpha(cullRect);
                        var srcColorSpace = SvgColourInterpolation.SRGB;
                        _results[BackgroundAlpha] = new SvgSceneFilterResult(BackgroundAlpha, skImageFilter, srcColorSpace);
                        return _results[BackgroundAlpha];
                    }

                    if (_results.TryGetValue(BackgroundImage, out var backgroundImageFilterResult))
                    {
                        var skImageFilter = CreateAlphaOnlyFilter(backgroundImageFilterResult.Filter);
                        _results[BackgroundAlpha] = new SvgSceneFilterResult(BackgroundAlpha, skImageFilter, SvgColourInterpolation.SRGB);
                        return _results[BackgroundAlpha];
                    }

                    _usesTargetSourcePicture = true;
                    var skPicture = _filterSource.BackgroundImage(cullRect);
                    if (skPicture is { })
                    {
                        var skImageFilter = GetAlpha(skPicture, cullRect);
                        if (skImageFilter is { })
                        {
                            var srcColorSpace = SvgColourInterpolation.SRGB;
                            _results[BackgroundAlpha] = new SvgSceneFilterResult(BackgroundAlpha, skImageFilter, srcColorSpace);
                            return _results[BackgroundAlpha];
                        }
                    }
                    else
                    {
                        var skImageFilter = GetTransparentBlackAlpha(cullRect);
                        var srcColorSpace = SvgColourInterpolation.SRGB;
                        _results[BackgroundAlpha] = new SvgSceneFilterResult(BackgroundAlpha, skImageFilter, srcColorSpace);
                        return _results[BackgroundAlpha];
                    }

                    break;
                }
            case FillPaint:
                {
                    _usesTargetSourcePicture = true;
                    var skPicture = _filterSource.FillPaint(cullRect);
                    if (skPicture is { })
                    {
                        var paintGraphic = GetGraphic(skPicture, cullRect);
                        var sourceAlpha = GetInputFilter(SourceAlpha, SvgColourInterpolation.SRGB, cullRect, false);
                        var skImageFilter = paintGraphic;
                        if (paintGraphic is { } && sourceAlpha?.Filter is { } sourceAlphaFilter)
                        {
                            skImageFilter = SKImageFilter.CreateBlendMode(SKBlendMode.SrcOver, sourceAlphaFilter, paintGraphic, cullRect);
                        }
                        if (skImageFilter is { })
                        {
                            var srcColorSpace = SvgColourInterpolation.SRGB;
                            _results[FillPaint] = new SvgSceneFilterResult(FillPaint, skImageFilter, srcColorSpace);
                            return _results[FillPaint];
                        }
                    }

                    break;
                }
            case StrokePaint:
                {
                    _usesTargetSourcePicture = true;
                    var skPicture = _filterSource.StrokePaint(cullRect);
                    if (skPicture is { })
                    {
                        var paintGraphic = GetGraphic(skPicture, cullRect);
                        var sourceAlpha = GetInputFilter(SourceAlpha, SvgColourInterpolation.SRGB, cullRect, false);
                        var skImageFilter = paintGraphic;
                        if (paintGraphic is { } && sourceAlpha?.Filter is { } sourceAlphaFilter)
                        {
                            skImageFilter = SKImageFilter.CreateBlendMode(SKBlendMode.SrcOver, sourceAlphaFilter, paintGraphic, cullRect);
                        }
                        if (skImageFilter is { })
                        {
                            var srcColorSpace = SvgColourInterpolation.SRGB;
                            _results[StrokePaint] = new SvgSceneFilterResult(StrokePaint, skImageFilter, srcColorSpace);
                            return _results[StrokePaint];
                        }
                    }

                    break;
                }
        }

        return default;
    }

    private static bool IsExplicitUnresolvedInput(string? inputKey, SvgSceneFilterResult? inputFilterResult)
    {
        return !string.IsNullOrWhiteSpace(inputKey) && inputFilterResult is null;
    }

    private SvgSceneFilterResult? GetFilterResult(SvgFilterPrimitive svgFilterPrimitive, SKImageFilter? skImageFilter, SvgColourInterpolation colorSpace)
    {
        if (skImageFilter is { })
        {
            var key = svgFilterPrimitive.Result;
            var result = new SvgSceneFilterResult(key, skImageFilter, colorSpace);
            if (!string.IsNullOrWhiteSpace(key))
            {
                _results[key] = result;
            }
            return result;
        }
        return default;
    }

    private SvgSceneFilterResult? GetFilterResultOrPassThrough(
        SvgFilterPrimitive svgFilterPrimitive,
        SKImageFilter? skImageFilter,
        SvgColourInterpolation colorSpace,
        SvgSceneFilterResult? passThrough)
    {
        if (skImageFilter is { })
        {
            return GetFilterResult(svgFilterPrimitive, skImageFilter, colorSpace);
        }

        if (passThrough is null)
        {
            return null;
        }

        var key = svgFilterPrimitive.Result;
        if (string.IsNullOrWhiteSpace(key))
        {
            return passThrough;
        }

        var result = new SvgSceneFilterResult(key, passThrough.Filter, passThrough.ColorSpace);
        _results[key] = result;
        return result;
    }

    private List<SvgFilter>? GetLinkedFilter(SvgVisualElement svgVisualElement, HashSet<Uri> uris)
        => GetLinkedFilter(svgVisualElement, svgVisualElement.Filter, uris);

    private List<SvgFilter>? GetLinkedFilter(SvgElement owner, Uri? filterUri, HashSet<Uri> uris)
    {
        var currentFilter = ResolveFilterReference(owner, filterUri);
        if (currentFilter is null)
        {
            return default;
        }

        var svgFilters = new List<SvgFilter>();
        do
        {
            if (currentFilter is { })
            {
                svgFilters.Add(currentFilter);
                if (SvgService.HasRecursiveReference(currentFilter, static e => SvgService.GetEffectiveReferenceUri(e, e.Href), uris))
                {
                    return svgFilters;
                }

                var currentFilterHref = SvgService.GetEffectiveReferenceUri(currentFilter, currentFilter.Href);
                currentFilter = ResolveFilterReference(currentFilter, currentFilterHref);
            }
        } while (currentFilter is { });

        return svgFilters;
    }

    internal static SvgFilter? ResolveFilterReference(SvgElement owner, Uri? uri)
    {
        return SvgService.GetReference<SvgFilter>(owner, NormalizeFilterReferenceUri(uri));
    }

    private static Uri? NormalizeFilterReferenceUri(Uri? uri)
    {
        if (uri is null)
        {
            return null;
        }

        var text = uri.OriginalString.Trim();
        if (text.StartsWith("url(", StringComparison.OrdinalIgnoreCase) &&
            text.EndsWith(")", StringComparison.Ordinal))
        {
            text = text.Substring(4, text.Length - 5).Trim();
            if (text.Length >= 2 &&
                ((text[0] == '"' && text[text.Length - 1] == '"') ||
                 (text[0] == '\'' && text[text.Length - 1] == '\'')))
            {
                text = text.Substring(1, text.Length - 2).Trim();
            }
        }

        return Uri.TryCreate(text, UriKind.RelativeOrAbsolute, out var normalizedUri)
            ? normalizedUri
            : uri;
    }

    private SKImageFilter? ApplyColourInterpolation(
        SvgSceneFilterResult? input,
        SvgColourInterpolation dst,
        bool allowImplicitSourceGraphic = false)
    {
        if (input is null)
        {
            return null;
        }

        var src = input.ColorSpace;
        var useImplicitSourceGraphic = allowImplicitSourceGraphic &&
                                       string.Equals(input.Key, SourceGraphic, StringComparison.Ordinal);

        if (src == dst)
        {
            return useImplicitSourceGraphic ? null : input.Filter;
        }

        if (src == SvgColourInterpolation.SRGB && dst == SvgColourInterpolation.LinearRGB)
        {
            return SKImageFilter.CreateColorFilter(
                FilterEffectsService.SRGBToLinearGamma(),
                useImplicitSourceGraphic ? null : input.Filter);
        }

        if (src == SvgColourInterpolation.LinearRGB && dst == SvgColourInterpolation.SRGB)
        {
            return SKImageFilter.CreateColorFilter(
                FilterEffectsService.LinearToSRGBGamma(),
                useImplicitSourceGraphic ? null : input.Filter);
        }

        return null;
    }

    private SKImageFilter? ApplyColourInterpolationAndClip(
        SvgSceneFilterResult? input,
        SvgColourInterpolation dst,
        SKRect clip,
        bool allowImplicitSourceGraphic = false)
    {
        if (input is null)
        {
            return null;
        }

        var inputRegion = GetFilterResultRegion(input);
        var shouldClip = IsUsableRegion(clip) && !AreSameRegion(inputRegion, clip);
        var filter = ApplyColourInterpolation(input, dst, allowImplicitSourceGraphic && !shouldClip);
        if (filter is null)
        {
            if (!shouldClip ||
                !allowImplicitSourceGraphic ||
                !string.Equals(input.Key, SourceGraphic, StringComparison.Ordinal))
            {
                return null;
            }
        }

        return shouldClip ? CreateIdentityCropFilter(filter, clip) : filter;
    }

    private SKImageFilter? ApplyDisplacementMapInterpolationAndClip(
        SvgSceneFilterResult? input,
        SvgColourInterpolation dst,
        SKRect clip)
    {
        if (input is { } &&
            dst == SvgColourInterpolation.LinearRGB &&
            input.ColorSpace == SvgColourInterpolation.SRGB &&
            _linearPngGammaImageFilters?.Contains(input.Filter) == true)
        {
            return ClipFilterInput(input, clip);
        }

        return ApplyColourInterpolationAndClip(input, dst, clip);
    }

    private SKImageFilter? ClipFilterInput(SvgSceneFilterResult? input, SKRect clip)
    {
        if (input is null)
        {
            return null;
        }

        var inputRegion = GetFilterResultRegion(input);
        return IsUsableRegion(clip) && !AreSameRegion(inputRegion, clip)
            ? CreateIdentityCropFilter(input.Filter, clip)
            : input.Filter;
    }

    private static SKImageFilter CreateIdentityCropFilter(SKImageFilter? input, SKRect clip)
    {
        return SKImageFilter.CreateColorFilter(SKColorFilter.CreateColorMatrix(CreateIdentityColorMatrix()), input, clip);
    }

    private static SKRect NormalizeFilterPrimitiveRegion(SKRect region)
    {
        return IsUsableRegion(region) ? region : SKRect.Empty;
    }

    private static bool AreSameRegion(SKRect left, SKRect right)
    {
        const float tolerance = 0.001f;
        return Math.Abs(left.Left - right.Left) <= tolerance &&
               Math.Abs(left.Top - right.Top) <= tolerance &&
               Math.Abs(left.Right - right.Right) <= tolerance &&
               Math.Abs(left.Bottom - right.Bottom) <= tolerance;
    }

    private static bool IsStandardInput(SvgSceneFilterResult? filterResult)
    {
        return filterResult?.Key switch
        {
            SourceGraphic => true,
            SourceAlpha => true,
            BackgroundImage => true,
            BackgroundAlpha => true,
            FillPaint => true,
            StrokePaint => true,
            _ => false
        };
    }

    private static bool IsFilterBackgroundInputEnabled(ISvgAssetLoader assetLoader)
    {
        return assetLoader is not ISvgFilterBackgroundInputOptions { EnableFilterBackgroundInputs: false };
    }

    private float CalculateHorizontal(SvgElement svgElement, SvgUnit unit)
    {
        var useBoundingBox = _primitiveUnits == SvgCoordinateUnits.ObjectBoundingBox;
        var type = useBoundingBox ? UnitRenderingType.Horizontal : UnitRenderingType.HorizontalOffset;
        var value = unit.ToDeviceValue(type, svgElement, useBoundingBox ? _skBounds : _skViewport);
        if (useBoundingBox)
        {
            if (unit.Type != SvgUnitType.Percentage)
            {
                value *= _skBounds.Width;
            }
        }

        return value;
    }

    private float CalculateVertical(SvgElement svgElement, SvgUnit unit)
    {
        var useBoundingBox = _primitiveUnits == SvgCoordinateUnits.ObjectBoundingBox;
        var type = useBoundingBox ? UnitRenderingType.Vertical : UnitRenderingType.VerticalOffset;
        var value = unit.ToDeviceValue(type, svgElement, useBoundingBox ? _skBounds : _skViewport);
        if (useBoundingBox)
        {
            if (unit.Type != SvgUnitType.Percentage)
            {
                value *= _skBounds.Height;
            }
        }

        return value;
    }

    private float CalculateHorizontalNumber(SvgElement svgElement, SvgUnit unit, float fallback)
        => unit.Type == SvgUnitType.Percentage ? fallback : CalculateHorizontal(svgElement, unit);

    private float CalculateVerticalNumber(SvgElement svgElement, SvgUnit unit, float fallback)
        => unit.Type == SvgUnitType.Percentage ? fallback : CalculateVertical(svgElement, unit);

    private SKBlendMode GetBlendMode(SvgBlendMode svgBlendMode)
    {
        return svgBlendMode switch
        {
            SvgBlendMode.Normal => SKBlendMode.SrcOver,
            SvgBlendMode.Multiply => SKBlendMode.Multiply,
            SvgBlendMode.Screen => SKBlendMode.Screen,
            SvgBlendMode.Overlay => SKBlendMode.Overlay,
            SvgBlendMode.Darken => SKBlendMode.Darken,
            SvgBlendMode.Lighten => SKBlendMode.Lighten,
            SvgBlendMode.ColorDodge => SKBlendMode.ColorDodge,
            SvgBlendMode.ColorBurn => SKBlendMode.ColorBurn,
            SvgBlendMode.HardLight => SKBlendMode.HardLight,
            SvgBlendMode.SoftLight => SKBlendMode.SoftLight,
            SvgBlendMode.Difference => SKBlendMode.Difference,
            SvgBlendMode.Exclusion => SKBlendMode.Exclusion,
            SvgBlendMode.Hue => SKBlendMode.Hue,
            SvgBlendMode.Saturation => SKBlendMode.Saturation,
            SvgBlendMode.Color => SKBlendMode.Color,
            SvgBlendMode.Luminosity => SKBlendMode.Luminosity,
            _ => SKBlendMode.SrcOver,
        };
    }

    private SKImageFilter? CreateBlend(SvgBlend svgBlend, SKImageFilter background, SKImageFilter? foreground = default, SKRect? cropRect = default)
    {
        var mode = GetBlendMode(svgBlend.Mode);
        return SKImageFilter.CreateBlendMode(mode, background, foreground, cropRect);
    }

    private float[] CreateIdentityColorMatrixArray()
    {
        return new float[]
        {
            1, 0, 0, 0, 0,
            0, 1, 0, 0, 0,
            0, 0, 1, 0, 0,
            0, 0, 0, 1, 0
        };
    }
}

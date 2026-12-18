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

    private void CreateFilterPrimitiveFilter(SvgSceneFilterPrimitiveContext primitiveContext, bool isFirst)
    {
        var svgFilterPrimitive = primitiveContext.FilterPrimitive;
        var colorInterpolationFilters = GetColorInterpolationFilters(svgFilterPrimitive);

        switch (svgFilterPrimitive)
        {
            case SvgBlend svgBlend:
                {
                    var input1Key = svgBlend.Input;
                    var input1FilterResult = GetInputFilter(input1Key, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var input2Key = svgBlend.Input2;
                    var input2FilterResult = GetInputFilter(input2Key, colorInterpolationFilters, _skFilterRegion, false);
                    if (input2FilterResult is null && string.IsNullOrWhiteSpace(input2Key) && input1FilterResult is { })
                    {
                        input2FilterResult = input1FilterResult;
                    }
                    if (input2FilterResult is null)
                    {
                        break;
                    }

                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, input1FilterResult, input2FilterResult, input1Key, input2Key);
                    var skCropRect = skFilterPrimitiveRegion;
                    var background = ApplyColourInterpolationAndClip(input2FilterResult, colorInterpolationFilters, skFilterPrimitiveRegion)!;
                    var foreground = ApplyColourInterpolationAndClip(input1FilterResult, colorInterpolationFilters, skFilterPrimitiveRegion, allowImplicitSourceGraphic: true);
                    var skImageFilter = CreateBlend(svgBlend, background, foreground, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgColourMatrix svgColourMatrix:
                {
                    var inputKey = svgColourMatrix.Input;
                    var inputFilterResult = GetInputFilter(inputKey, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, inputFilterResult);
                    var skCropRect = skFilterPrimitiveRegion;
                    var input = ApplyColourInterpolationAndClip(inputFilterResult, colorInterpolationFilters, skFilterPrimitiveRegion);
                    var skImageFilter = CreateColorMatrix(svgColourMatrix, input, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgComponentTransfer svgComponentTransfer:
                {
                    var inputKey = svgComponentTransfer.Input;
                    var inputFilterResult = GetInputFilter(inputKey, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, inputFilterResult);
                    var skCropRect = skFilterPrimitiveRegion;
                    var input = ApplyColourInterpolationAndClip(inputFilterResult, colorInterpolationFilters, skFilterPrimitiveRegion);
                    var skImageFilter = CreateComponentTransfer(svgComponentTransfer, input, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgComposite svgComposite:
                {
                    var input1Key = svgComposite.Input;
                    var input1FilterResult = GetInputFilter(input1Key, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var input2Key = svgComposite.Input2;
                    var input2FilterResult = GetInputFilter(input2Key, colorInterpolationFilters, _skFilterRegion, false);
                    if (input2FilterResult is null && string.IsNullOrWhiteSpace(input2Key) && input1FilterResult is { })
                    {
                        input2FilterResult = input1FilterResult;
                    }
                    if (input2FilterResult is null)
                    {
                        break;
                    }

                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, input1FilterResult, input2FilterResult, input1Key, input2Key);
                    var skCropRect = skFilterPrimitiveRegion;
                    var background = ApplyColourInterpolationAndClip(input2FilterResult, colorInterpolationFilters, skFilterPrimitiveRegion)!;
                    var foreground = ApplyColourInterpolationAndClip(input1FilterResult, colorInterpolationFilters, skFilterPrimitiveRegion, allowImplicitSourceGraphic: true);
                    var skImageFilter = CreateComposite(svgComposite, background, foreground, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgConvolveMatrix svgConvolveMatrix:
                {
                    var inputKey = svgConvolveMatrix.Input;
                    var inputFilterResult = GetInputFilter(inputKey, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, inputFilterResult);
                    var skCropRect = skFilterPrimitiveRegion;
                    var input = ApplyColourInterpolationAndClip(inputFilterResult, colorInterpolationFilters, skFilterPrimitiveRegion);
                    var skImageFilter = CreateConvolveMatrix(svgConvolveMatrix, input, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgDiffuseLighting svgDiffuseLighting:
                {
                    var inputKey = svgDiffuseLighting.Input;
                    var inputFilterResult = GetInputFilter(inputKey, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, inputFilterResult);
                    var skCropRect = skFilterPrimitiveRegion;
                    var input = ApplyColourInterpolationAndClip(inputFilterResult, colorInterpolationFilters, skFilterPrimitiveRegion);
                    var skImageFilter = CreateDiffuseLighting(svgDiffuseLighting, _svgVisualElement, input, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgDisplacementMap svgDisplacementMap:
                {
                    var input1Key = svgDisplacementMap.Input;
                    var input1FilterResult = GetInputFilter(input1Key, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var input2Key = svgDisplacementMap.Input2;
                    var input2FilterResult = GetInputFilter(input2Key, colorInterpolationFilters, _skFilterRegion, false);
                    if (input2FilterResult is null)
                    {
                        break;
                    }

                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, input1FilterResult, input2FilterResult, input1Key, input2Key);
                    var skCropRect = skFilterPrimitiveRegion;
                    var displacement = ApplyDisplacementMapInterpolationAndClip(input2FilterResult, colorInterpolationFilters, skFilterPrimitiveRegion)!;
                    // SVG 1.1 15.15 (filters.feDisplacementMapElement#1): the 'in' image must remain
                    // in its current colour space; only in2 (the map) is interpreted in the
                    // primitive's color-interpolation-filters space. As in Chrome, 'in' is passed
                    // through unconverted and the result keeps its colour space.
                    var inputColorSpace = input1FilterResult?.ColorSpace ?? SvgColourInterpolation.SRGB;
                    var input = input1FilterResult is null
                        ? ApplyColourInterpolationAndClip(input1FilterResult, colorInterpolationFilters, skFilterPrimitiveRegion)
                        : ClipFilterInput(input1FilterResult, skFilterPrimitiveRegion);
                    var skImageFilter = CreateDisplacementMap(svgDisplacementMap, displacement, input, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, input1FilterResult is null ? colorInterpolationFilters : inputColorSpace);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgDropShadow svgDropShadow:
                {
                    var inputKey = svgDropShadow.Input;
                    var inputFilterResult = GetInputFilter(inputKey, colorInterpolationFilters, _skFilterRegion, isFirst);
                    if (IsExplicitUnresolvedInput(inputKey, inputFilterResult))
                    {
                        var transparentImageFilter = GetTransparentBlackImage();
                        _lastResult = GetFilterResult(svgFilterPrimitive, transparentImageFilter, colorInterpolationFilters);
                        if (transparentImageFilter is { })
                        {
                            _regions[transparentImageFilter] = _skFilterRegion;
                        }

                        break;
                    }

                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, inputFilterResult);
                    var skCropRect = skFilterPrimitiveRegion;
                    var input = ApplyColourInterpolationAndClip(inputFilterResult, colorInterpolationFilters, skFilterPrimitiveRegion, allowImplicitSourceGraphic: true);
                    var mergeInput = ApplyColourInterpolationAndClip(inputFilterResult, colorInterpolationFilters, skFilterPrimitiveRegion);
                    var skImageFilter = CreateDropShadow(svgDropShadow, colorInterpolationFilters, input, mergeInput, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgFlood svgFlood:
                {
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, (SvgSceneFilterResult?)null);
                    var skCropRect = skFilterPrimitiveRegion;
                    var skImageFilter = CreateFlood(svgFlood, null, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, SvgColourInterpolation.SRGB);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgGaussianBlur svgGaussianBlur:
                {
                    var inputKey = svgGaussianBlur.Input;
                    var inputFilterResult = GetInputFilter(inputKey, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, inputFilterResult);
                    var skCropRect = skFilterPrimitiveRegion;
                    var input = ApplyColourInterpolationAndClip(inputFilterResult, colorInterpolationFilters, skFilterPrimitiveRegion);
                    var skImageFilter = CreateBlur(svgGaussianBlur, input, skCropRect);
                    _lastResult = GetFilterResultOrPassThrough(svgFilterPrimitive, skImageFilter, colorInterpolationFilters, inputFilterResult);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case FilterEffects.SvgImage svgImage:
                {
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, (SvgSceneFilterResult?)null);
                    var skCropRect = skFilterPrimitiveRegion;
                    var skImageFilter = CreateImage(
                        svgImage,
                        _assetLoader,
                        skFilterPrimitiveRegion,
                        out var hasLinearPngGamma,
                        skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, SvgColourInterpolation.SRGB);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                        if (hasLinearPngGamma)
                        {
                            _linearPngGammaImageFilters ??= new HashSet<SKImageFilter>(ImageFilterReferenceComparer.Instance);
                            _linearPngGammaImageFilters.Add(skImageFilter);
                        }
                    }

                    break;
                }
            case SvgMerge svgMerge:
                {
                    var mergeInputs = GetMergeInputFilters(svgMerge, colorInterpolationFilters, isFirst);
                    if (mergeInputs is null)
                    {
                        break;
                    }

                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, mergeInputs);
                    var skCropRect = skFilterPrimitiveRegion;
                    var skImageFilter = CreateMerge(mergeInputs, colorInterpolationFilters, skFilterPrimitiveRegion, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgMorphology svgMorphology:
                {
                    var inputKey = svgMorphology.Input;
                    var inputFilterResult = GetInputFilter(inputKey, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, inputFilterResult);
                    var skCropRect = skFilterPrimitiveRegion;
                    var input = ApplyColourInterpolationAndClip(inputFilterResult, colorInterpolationFilters, skFilterPrimitiveRegion);
                    var skImageFilter = CreateMorphology(svgMorphology, input, skCropRect);
                    _lastResult = GetFilterResultOrPassThrough(svgFilterPrimitive, skImageFilter, colorInterpolationFilters, inputFilterResult);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgOffset svgOffset:
                {
                    var inputKey = svgOffset.Input;
                    var inputFilterResult = GetInputFilter(inputKey, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, inputFilterResult);
                    var skCropRect = skFilterPrimitiveRegion;
                    var input = ClipFilterInput(inputFilterResult, skFilterPrimitiveRegion);
                    var skImageFilter = CreateOffset(svgOffset, input, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, inputFilterResult?.ColorSpace ?? colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgSpecularLighting svgSpecularLighting:
                {
                    var inputKey = svgSpecularLighting.Input;
                    var inputFilterResult = GetInputFilter(inputKey, colorInterpolationFilters, _skFilterRegion, isFirst);
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, inputFilterResult);
                    var skCropRect = skFilterPrimitiveRegion;
                    var input = ApplyColourInterpolationAndClip(inputFilterResult, colorInterpolationFilters, skFilterPrimitiveRegion);
                    var skImageFilter = CreateSpecularLighting(svgSpecularLighting, _svgVisualElement, input, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgTile svgTile:
                {
                    var inputKey = svgTile.Input;
                    var inputFilterResult = GetInputFilter(inputKey, colorInterpolationFilters, _skFilterRegion, isFirst);

                    if (inputFilterResult is null)
                    {
                        break;
                    }

                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, (SvgSceneFilterResult?)null);
                    var tileBounds = GetFilterResultRegion(inputFilterResult);
                    var cropBounds = skFilterPrimitiveRegion;
                    var skCropRect = cropBounds;
                    var input = inputFilterResult.Filter;
                    var skImageFilter = CreateTile(svgTile, tileBounds, skFilterPrimitiveRegion, input, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, inputFilterResult?.ColorSpace ?? colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
            case SvgTurbulence svgTurbulence:
                {
                    var skFilterPrimitiveRegion = GetFilterPrimitiveRegion(primitiveContext, (SvgSceneFilterResult?)null);
                    var skCropRect = skFilterPrimitiveRegion;
                    var skImageFilter = CreateTurbulence(svgTurbulence, skCropRect);
                    _lastResult = GetFilterResult(svgFilterPrimitive, skImageFilter, colorInterpolationFilters);
                    if (skImageFilter is { })
                    {
                        _regions[skImageFilter] = skFilterPrimitiveRegion;
                    }

                    break;
                }
        }
    }

    private SKRect GetFilterPrimitiveRegion(SvgSceneFilterPrimitiveContext primitiveContext, SvgSceneFilterResult? inputFilterResult)
    {
        var defaultSubregion = GetDefaultFilterPrimitiveSubregion(inputFilterResult);

        var skFilterPrimitiveRegion = SKRect.Create(
            primitiveContext.IsXValid ? primitiveContext.Boundaries.Left : defaultSubregion.Left,
            primitiveContext.IsYValid ? primitiveContext.Boundaries.Top : defaultSubregion.Top,
            primitiveContext.IsWidthValid ? primitiveContext.Boundaries.Width : defaultSubregion.Width,
            primitiveContext.IsHeightValid ? primitiveContext.Boundaries.Height : defaultSubregion.Height);

        return NormalizeFilterPrimitiveRegion(skFilterPrimitiveRegion);
    }

    private SKRect GetFilterPrimitiveRegion(SvgSceneFilterPrimitiveContext primitiveContext, SvgSceneFilterResult? input1FilterResult, SvgSceneFilterResult input2FilterResult, string input1Key, string input2Key)
    {
        var defaultSubregion = GetDefaultFilterPrimitiveSubregion(input1FilterResult, input2FilterResult);

        var skFilterPrimitiveRegion = SKRect.Create(
            primitiveContext.IsXValid ? primitiveContext.Boundaries.Left : defaultSubregion.Left,
            primitiveContext.IsYValid ? primitiveContext.Boundaries.Top : defaultSubregion.Top,
            primitiveContext.IsWidthValid ? primitiveContext.Boundaries.Width : defaultSubregion.Width,
            primitiveContext.IsHeightValid ? primitiveContext.Boundaries.Height : defaultSubregion.Height);

        return NormalizeFilterPrimitiveRegion(skFilterPrimitiveRegion);
    }

    private SKRect GetFilterPrimitiveRegion(SvgSceneFilterPrimitiveContext primitiveContext, IReadOnlyList<SvgSceneFilterResult> inputFilterResults)
    {
        var defaultSubregion = GetDefaultFilterPrimitiveSubregion(inputFilterResults);

        var skFilterPrimitiveRegion = SKRect.Create(
            primitiveContext.IsXValid ? primitiveContext.Boundaries.Left : defaultSubregion.Left,
            primitiveContext.IsYValid ? primitiveContext.Boundaries.Top : defaultSubregion.Top,
            primitiveContext.IsWidthValid ? primitiveContext.Boundaries.Width : defaultSubregion.Width,
            primitiveContext.IsHeightValid ? primitiveContext.Boundaries.Height : defaultSubregion.Height);

        return NormalizeFilterPrimitiveRegion(skFilterPrimitiveRegion);
    }

    private SKRect GetDefaultFilterPrimitiveSubregion(params SvgSceneFilterResult?[] inputFilterResults)
        => GetDefaultFilterPrimitiveSubregion((IReadOnlyList<SvgSceneFilterResult?>)inputFilterResults);

    private SKRect GetDefaultFilterPrimitiveSubregion(IReadOnlyList<SvgSceneFilterResult?> inputFilterResults)
    {
        if (inputFilterResults.Count == 0)
        {
            return _skFilterRegion;
        }

        var hasUnion = false;
        var union = SKRect.Empty;

        for (var i = 0; i < inputFilterResults.Count; i++)
        {
            var inputFilterResult = inputFilterResults[i];
            if (inputFilterResult is null)
            {
                return _skFilterRegion;
            }

            if (IsStandardInput(inputFilterResult))
            {
                return _skFilterRegion;
            }

            var region = GetFilterResultRegion(inputFilterResult);
            if (!IsUsableRegion(region))
            {
                continue;
            }

            union = hasUnion ? SKRect.Union(union, region) : region;
            hasUnion = true;
        }

        return hasUnion ? union : SKRect.Empty;
    }

    private SKRect GetFilterResultRegion(SvgSceneFilterResult? inputFilterResult)
    {
        if (inputFilterResult is null || IsStandardInput(inputFilterResult))
        {
            return _skFilterRegion;
        }

        return _regions.TryGetValue(inputFilterResult.Filter, out var region)
            ? region
            : _skFilterRegion;
    }

    private static SvgColourInterpolation GetColorInterpolationFilters(SvgFilterPrimitive svgFilterPrimitive)
    {
        return svgFilterPrimitive.ColorInterpolationFilters switch
        {
            // SVG filter primitives default color-interpolation-filters to linearRGB.
            SvgColourInterpolation.Auto => SvgColourInterpolation.LinearRGB,
            SvgColourInterpolation.SRGB => SvgColourInterpolation.SRGB,
            SvgColourInterpolation.LinearRGB => SvgColourInterpolation.LinearRGB,
            _ => SvgColourInterpolation.LinearRGB,
        };
    }

    internal static bool HasFilterDeclaration(SvgVisualElement visualElement)
    {
        if (TryGetCssFilterSteps(visualElement, SKRect.Empty, out var cssFilterSteps))
        {
            return cssFilterSteps.Count > 0;
        }

        var filter = GetLegacyFilterReferenceUri(visualElement);
        if (filter is { } &&
            ResolveFilterReference(visualElement, filter) is not null)
        {
            return true;
        }

        return false;
    }

    internal static Uri? GetFilterReferenceUri(SvgVisualElement visualElement)
    {
        if (TryGetCssFilterSteps(visualElement, SKRect.Empty, out var cssFilterSteps))
        {
            foreach (var step in cssFilterSteps)
            {
                if (step.Uri is { } uri)
                {
                    return uri;
                }
            }

            return null;
        }

        return GetLegacyFilterReferenceUri(visualElement);
    }

    internal static bool HasFilterReference(SvgVisualElement visualElement)
    {
        return GetFilterReferenceUri(visualElement) is not null;
    }

    internal static IEnumerable<Uri> GetFilterReferenceUris(SvgVisualElement visualElement)
    {
        if (TryGetCssFilterSteps(visualElement, SKRect.Empty, out var cssFilterSteps))
        {
            foreach (var step in cssFilterSteps)
            {
                if (step.Uri is { } uri)
                {
                    yield return uri;
                }
            }

            yield break;
        }

        if (GetLegacyFilterReferenceUri(visualElement) is { } filter)
        {
            yield return filter;
        }
    }

    private static Uri? GetLegacyFilterReferenceUri(SvgVisualElement visualElement)
    {
        if (visualElement.Filter is { } filter &&
            !FilterEffectsService.IsNone(filter) &&
            NormalizeFilterReferenceUri(filter) is { } normalizedFilter)
        {
            return normalizedFilter;
        }

        return TryGetRawFilterReferenceUri(visualElement, out var rawFilterUri)
            ? rawFilterUri
            : null;
    }

    private static bool TryGetRawFilterReferenceUri(SvgVisualElement visualElement, out Uri? filterUri)
    {
        filterUri = null;
        if (!SvgService.TryGetAttribute(visualElement, "filter", out var value) ||
            string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        value = value.Trim();
        if (string.Equals(value, "none", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var index = 0;
        if (TryConsumeCssUrl(value, ref index, out var cssUrl) &&
            cssUrl is { } &&
            IsOnlyCssWhitespace(value, index))
        {
            filterUri = NormalizeFilterReferenceUri(cssUrl);
            return filterUri is { };
        }

        if (value.IndexOf('#') < 0 ||
            value.IndexOf('(') >= 0 ||
            !Uri.TryCreate(value, UriKind.RelativeOrAbsolute, out var rawUri))
        {
            return false;
        }

        filterUri = NormalizeFilterReferenceUri(rawUri);
        return filterUri is { };
    }
}

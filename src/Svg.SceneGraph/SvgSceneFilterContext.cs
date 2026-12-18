// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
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
    // Region/gamma metadata belongs to a particular filter node. Record equality
    // recursively hashes input filters, making even a flat list of primitives an
    // unbounded call stack (and repeatedly traversing the entire preceding DAG).
    private sealed class ImageFilterReferenceComparer : IEqualityComparer<SKImageFilter>
    {
        public static readonly ImageFilterReferenceComparer Instance = new();

        public bool Equals(SKImageFilter? x, SKImageFilter? y) => ReferenceEquals(x, y);

        public int GetHashCode(SKImageFilter obj) => RuntimeHelpers.GetHashCode(obj);
    }

    private static readonly char[] s_colorMatrixSplitChars = { ' ', '\t', '\n', '\r', ',' };

    private static readonly IReadOnlyList<CssFilterStep> s_emptyCssFilterSteps = Array.Empty<CssFilterStep>();

    private const string SourceGraphic = "SourceGraphic";

    private const string SourceAlpha = "SourceAlpha";

    private const string BackgroundImage = "BackgroundImage";

    private const string BackgroundAlpha = "BackgroundAlpha";

    private const string FillPaint = "FillPaint";

    private const string StrokePaint = "StrokePaint";

    private const int MaxTransparentBlackFilterCacheEntries = 128;

    private static readonly object s_transparentBlackFilterCacheLock = new();

    private static readonly Dictionary<TransparentBlackFilterCacheKey, SKImageFilter> s_transparentBlackFilterCache = new();

    private static SvgFuncA s_identitySvgFuncA = new()
    {
        Type = SvgComponentTransferType.Identity,
        TableValues = new SvgNumberCollection()
    };

    private static SvgFuncR s_identitySvgFuncR = new()
    {
        Type = SvgComponentTransferType.Identity,
        TableValues = new SvgNumberCollection()
    };

    private static SvgFuncG s_identitySvgFuncG = new()
    {
        Type = SvgComponentTransferType.Identity,
        TableValues = new SvgNumberCollection()
    };

    private static SvgFuncB s_identitySvgFuncB = new()
    {
        Type = SvgComponentTransferType.Identity,
        TableValues = new SvgNumberCollection()
    };

    [ThreadStatic]
    private static HashSet<string>? s_activeLocalFeImageReferences;

    [ThreadStatic]
    private static HashSet<string>? s_activeFeImageDocumentReferences;

    private readonly SvgVisualElement _svgVisualElement;
    private readonly SKRect _skBounds;
    private readonly SKRect _skViewport;
    private readonly SvgSceneDocument _sceneDocument;
    private readonly ISvgSceneFilterSource _filterSource;
    private readonly ISvgAssetLoader _assetLoader;
    private readonly HashSet<Uri>? _references;
    private readonly Uri? _initialReferenceUri;
    private readonly Uri? _filterOverrideUri;
    private readonly SKMatrix _targetTransform;
    private SKRect _skFilterRegion;
    private SvgCoordinateUnits _filterUnits;
    private SvgCoordinateUnits _primitiveUnits;
    private readonly List<SvgSceneFilterPrimitiveContext> _primitives;
    private readonly Dictionary<string, SvgSceneFilterResult> _results;
    private SvgSceneFilterResult? _lastResult;
    private readonly Dictionary<SKImageFilter, SKRect> _regions;
    private Dictionary<string, object?>? _feImageResourceCache;
    private HashSet<SKImageFilter>? _linearPngGammaImageFilters;
    private bool _useTransparentBlackResult;
    private bool _usesTargetSourcePicture;
    private bool _usesGlobalFeImageCoordinates;
    private bool _usesNonAxisFeImageCoordinates;
    private bool _usesGlobalLayer;

    public bool IsValid { get; private set; }

    public SKRect? FilterClip { get; private set; }

    public SKPaint? FilterPaint { get; private set; }

    public bool UsesGlobalLayer => _usesGlobalLayer;

    public SKRect? GlobalClip => UsesGlobalLayer
        ? _targetTransform.MapRect(_skFilterRegion)
        : null;

    public bool CanReuseFilterPaintAcrossTargets => !_usesTargetSourcePicture && !_usesGlobalFeImageCoordinates;

    public SvgSceneFilterContext(
        SvgSceneDocument sceneDocument,
        SvgVisualElement svgVisualElement,
        SKRect skBounds,
        SKRect skViewport,
        ISvgSceneFilterSource filterSource,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        Uri? filterOverrideUri = null,
        SvgSceneFilterResult? initialSourceGraphic = null,
        SKRect? initialSourceRegion = null,
        SKMatrix? targetTransform = null,
        Uri? initialReferenceUri = null)
    {
        using var processingScope = SvgProcessingLimits.Enter("filter processing");
        _sceneDocument = sceneDocument;
        _svgVisualElement = svgVisualElement;
        _skBounds = skBounds;
        _skViewport = skViewport;
        _filterSource = filterSource;
        _assetLoader = assetLoader;
        _references = references;
        _initialReferenceUri = initialReferenceUri;
        _filterOverrideUri = filterOverrideUri;
        _targetTransform = targetTransform ?? SKMatrix.Identity;

        _primitives = new();
        _results = new();
        _regions = new(ImageFilterReferenceComparer.Instance);

        if (initialSourceGraphic is { })
        {
            var sourceRegion = initialSourceRegion ?? _skBounds;
            _results[SourceGraphic] = new SvgSceneFilterResult(SourceGraphic, initialSourceGraphic.Filter, initialSourceGraphic.ColorSpace);
            _results[SourceAlpha] = CreateSourceAlphaFilterResult(initialSourceGraphic.Filter, sourceRegion);
            _regions[initialSourceGraphic.Filter] = sourceRegion;
        }

        FilterPaint = Initialize() ? CreateFilterPaint() : default;
    }

    private bool Initialize()
    {
        if (_filterOverrideUri is null && TryGetCssFilterSteps(_svgVisualElement, _skBounds, out var cssFilterSteps))
        {
            if (cssFilterSteps.Count == 0)
            {
                IsValid = true;
                FilterClip = default;
                return false;
            }

            if (TryInitializeCssFilterList(cssFilterSteps, out var hasFilter))
            {
                return hasFilter;
            }

            IsValid = false;
            FilterClip = default;
            return false;
        }

        var filter = _filterOverrideUri ?? GetLegacyFilterReferenceUri(_svgVisualElement);
        if (filter is null)
        {
            IsValid = true;
            FilterClip = default;
            return false;
        }

        var svgReferencedFilters = GetLinkedFilter(_svgVisualElement, filter, new HashSet<Uri>());
        if (svgReferencedFilters is null || svgReferencedFilters.Count <= 0)
        {
            IsValid = false;
            FilterClip = default;
            return false;
        }

        var svgFirstFilter = svgReferencedFilters[0];

        SvgFilter? firstChildren = default;
        SvgFilter? firstX = default;
        SvgFilter? firstY = default;
        SvgFilter? firstWidth = default;
        SvgFilter? firstHeight = default;
        SvgFilter? firstFilterUnits = default;
        SvgFilter? firstPrimitiveUnits = default;

        foreach (var p in svgReferencedFilters)
        {
            if (firstChildren is null && p.Children.Count > 0)
            {
                firstChildren = p;
            }

            if (firstX is null && SvgService.TryGetAttribute(p, "x", out _))
            {
                firstX = p;
            }

            if (firstY is null && SvgService.TryGetAttribute(p, "y", out _))
            {
                firstY = p;
            }

            if (firstWidth is null && SvgService.TryGetAttribute(p, "width", out _))
            {
                firstWidth = p;
            }

            if (firstHeight is null && SvgService.TryGetAttribute(p, "height", out _))
            {
                firstHeight = p;
            }

            if (firstFilterUnits is null && SvgService.TryGetAttribute(p, "filterUnits", out _))
            {
                firstFilterUnits = p;
            }

            if (firstPrimitiveUnits is null && SvgService.TryGetAttribute(p, "primitiveUnits", out _))
            {
                firstPrimitiveUnits = p;
            }
        }

        var xUnit = firstX?.X ?? new SvgUnit(SvgUnitType.Percentage, -10f);
        var yUnit = firstY?.Y ?? new SvgUnit(SvgUnitType.Percentage, -10f);
        var widthUnit = firstWidth?.Width ?? new SvgUnit(SvgUnitType.Percentage, 120f);
        var heightUnit = firstHeight?.Height ?? new SvgUnit(SvgUnitType.Percentage, 120f);
        var filterUnits = firstFilterUnits?.FilterUnits ?? SvgCoordinateUnits.ObjectBoundingBox;
        _filterUnits = filterUnits;
        _primitiveUnits = firstPrimitiveUnits?.PrimitiveUnits ?? SvgCoordinateUnits.UserSpaceOnUse;

        var skFilterRegion = TransformsService.CalculateRect(xUnit, yUnit, widthUnit, heightUnit, filterUnits, _skBounds, _skViewport, svgFirstFilter);
        if (skFilterRegion is null || !IsUsableRegion(skFilterRegion.Value))
        {
            IsValid = false;
            FilterClip = default;
            return false;
        }

        _skFilterRegion = skFilterRegion.Value;

        if (firstChildren is null)
        {
            _useTransparentBlackResult = true;
            return true;
        }

        foreach (var child in firstChildren.Children)
        {
            if (child is not SvgFilterPrimitive svgFilterPrimitive)
            {
                continue;
            }

            var primitiveContext = new SvgSceneFilterPrimitiveContext(svgFilterPrimitive);

            if (SvgService.TryGetAttribute(svgFilterPrimitive, "x", out var xChildString))
            {
                if (TryConvertUnit(xChildString, out var x))
                {
                    primitiveContext.IsXValid = true;
                    primitiveContext.X = x;
                }
            }
            else
            {
                primitiveContext.X = new SvgUnit(SvgUnitType.Percentage, 0);
            }

            if (SvgService.TryGetAttribute(svgFilterPrimitive, "y", out var yChildString))
            {
                if (TryConvertUnit(yChildString, out var y))
                {
                    primitiveContext.IsYValid = true;
                    primitiveContext.Y = y;
                }
            }
            else
            {
                primitiveContext.Y = new SvgUnit(SvgUnitType.Percentage, 0);
            }

            if (SvgService.TryGetAttribute(svgFilterPrimitive, "width", out var widthChildString))
            {
                if (TryConvertUnit(widthChildString, out var width))
                {
                    primitiveContext.IsWidthValid = true;
                    primitiveContext.Width = width;
                }
            }
            else
            {
                primitiveContext.Width = new SvgUnit(SvgUnitType.Percentage, 100);
            }

            if (SvgService.TryGetAttribute(svgFilterPrimitive, "height", out var heightChildString))
            {
                if (TryConvertUnit(heightChildString, out var height))
                {
                    primitiveContext.IsHeightValid = true;
                    primitiveContext.Height = height;
                }
            }
            else
            {
                primitiveContext.Height = new SvgUnit(SvgUnitType.Percentage, 100);
            }

            var boundaries = TransformsService.CalculateRect(
                primitiveContext.X,
                primitiveContext.Y,
                primitiveContext.Width,
                primitiveContext.Height,
                _primitiveUnits,
                _skBounds,
                _skViewport,
                primitiveContext.FilterPrimitive);

            if (boundaries is null || !IsUsableRegion(boundaries.Value))
            {
                continue;
            }

            primitiveContext.Boundaries = boundaries.Value;

            _primitives.Add(primitiveContext);
        }

        return true;
    }

    private SKPaint? CreateFilterPaint()
    {
        if (_useTransparentBlackResult)
        {
            var skPaint = new SKPaint
            {
                Style = SKPaintStyle.StrokeAndFill,
                ImageFilter = GetTransparentBlackImage()
            };
            IsValid = true;
            FilterClip = GetFilterClip();
            return skPaint;
        }

        var i = 0;

        foreach (var primitive in _primitives)
        {
            CreateFilterPrimitiveFilter(primitive, i == 0);
            i++;
        }

        if (_lastResult is { })
        {
            var filter = _lastResult.Filter;
            if (_lastResult.ColorSpace != SvgColourInterpolation.SRGB)
            {
                filter = ApplyColourInterpolation(_lastResult, SvgColourInterpolation.SRGB);
            }

            var skPaint = new SKPaint
            {
                Style = SKPaintStyle.StrokeAndFill,
                ImageFilter = filter
            };
            IsValid = true;
            FilterClip = GetFilterClip();
            return skPaint;
        }

        IsValid = false;
        FilterClip = default;
        return default;
    }

    private SKRect? GetFilterClip()
    {
        return _usesGlobalFeImageCoordinates && !IsAxisAlignedScaleTranslate(_targetTransform)
            ? null
            : _skFilterRegion;
    }

    private bool TryInitializeTransparentBlackFilterRegion(SvgFilter? filter)
    {
        var xUnit = filter?.X ?? new SvgUnit(SvgUnitType.Percentage, -10f);
        var yUnit = filter?.Y ?? new SvgUnit(SvgUnitType.Percentage, -10f);
        var widthUnit = filter?.Width ?? new SvgUnit(SvgUnitType.Percentage, 120f);
        var heightUnit = filter?.Height ?? new SvgUnit(SvgUnitType.Percentage, 120f);
        var filterUnits = filter?.FilterUnits ?? SvgCoordinateUnits.ObjectBoundingBox;
        _filterUnits = filterUnits;
        _primitiveUnits = filter?.PrimitiveUnits ?? SvgCoordinateUnits.UserSpaceOnUse;

        SvgElement owner = (SvgElement?)filter ?? _svgVisualElement;

        var skFilterRegion = TransformsService.CalculateRect(
            xUnit,
            yUnit,
            widthUnit,
            heightUnit,
            filterUnits,
            _skBounds,
            _skViewport,
            owner);

        if (skFilterRegion is null)
        {
            IsValid = false;
            FilterClip = default;
            return false;
        }

        _skFilterRegion = skFilterRegion.Value;
        _useTransparentBlackResult = true;
        return true;
    }
}

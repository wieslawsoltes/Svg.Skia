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

    private bool TryCreateLocalFragmentDocument(FilterEffects.SvgImage svgImage, string href, Uri imageUri, SKRect measureViewport, out SvgDocument? fragmentDocument, out string? measurementElementId, out bool translateToPrimitiveRegion)
    {
        fragmentDocument = default;
        measurementElementId = default;
        translateToPrimitiveRegion = true;

        if (svgImage.OwnerDocument?.DeepCopy() is not SvgDocument documentClone)
        {
            return false;
        }

        var referenceId = href.Trim().TrimStart('#');

        if (documentClone.GetElementById(referenceId) is not SvgElement referencedElement)
        {
            return false;
        }

        var suppressedOwningFilter = SuppressOwningFilterReferences(referencedElement, svgImage);
        var hasDefinitionAncestor = HasDefinitionAncestor(referencedElement);
        PruneDocumentToReferencedElement(documentClone, referencedElement);
        measurementElementId = referencedElement.ID;
        translateToPrimitiveRegion = hasDefinitionAncestor || !suppressedOwningFilter;

        if (suppressedOwningFilter || hasDefinitionAncestor)
        {
            var svgUse = new SvgUse
            {
                ID = "__svgskia_feimage_measure",
                ReferencedElement = new Uri("#" + referencedElement.ID, UriKind.Relative)
            };

            if (measureViewport.Width > 0f)
            {
                svgUse.Width = measureViewport.Width;
            }

            if (measureViewport.Height > 0f)
            {
                svgUse.Height = measureViewport.Height;
            }

            documentClone.Children.Add(svgUse);
            measurementElementId = svgUse.ID;
        }

        fragmentDocument = documentClone;
        return true;
    }

    private static bool SuppressOwningFilterReferences(SvgElement referencedElement, FilterEffects.SvgImage svgImage)
    {
        var suppressed = false;
        var owningFilter = GetAncestorFilter(svgImage);
        if (owningFilter is null || string.IsNullOrWhiteSpace(owningFilter.ID))
        {
            return false;
        }

        var filterId = owningFilter.ID!;
        var stack = new Stack<SvgElement>();
        stack.Push(referencedElement);

        while (stack.Count > 0)
        {
            var current = stack.Pop();
            if (current is SvgVisualElement visualElement &&
                ReferencesFilterId(visualElement, filterId))
            {
                SuppressFilterDeclaration(visualElement);
                suppressed = true;
            }

            for (var i = 0; i < current.Children.Count; i++)
            {
                stack.Push(current.Children[i]);
            }
        }

        return suppressed;
    }

    private static void SuppressFilterDeclaration(SvgVisualElement visualElement)
    {
        visualElement.Filter = null!;
        visualElement.Attributes.Remove("filter");
        visualElement.CustomAttributes.Remove("filter");

        // Presentation attributes are also staged in the cascaded style map.
        // A higher-specificity "none" keeps cloned feImage fragments from
        // resolving the owning filter again through the CSS filter path.
        visualElement.AddStyle("filter", "none", int.MaxValue / 2);
    }

    private static SvgFilter? GetAncestorFilter(SvgElement element)
    {
        for (var current = element.Parent; current is not null; current = current.Parent)
        {
            if (current is SvgFilter svgFilter)
            {
                return svgFilter;
            }
        }

        return null;
    }

    private static bool ReferencesFilterId(SvgVisualElement visualElement, string filterId)
    {
        using var processingScope = SvgProcessingLimits.Enter("filter processing");
        if (TryGetCssFilterSteps(visualElement, SKRect.Empty, out var cssFilterSteps))
        {
            foreach (var step in cssFilterSteps)
            {
                if (step.Uri is { } uri &&
                    ReferencesFilterId(uri, filterId))
                {
                    return true;
                }
            }

            return false;
        }

        return GetLegacyFilterReferenceUri(visualElement) is { } filter &&
               ReferencesFilterId(filter, filterId);
    }

    private static bool ReferencesFilterId(Uri filterUri, string filterId)
    {
        using var processingScope = SvgProcessingLimits.Enter("filter processing");
        if (TryGetReferenceFragment(filterUri, out var fragment) &&
            string.Equals(fragment, filterId, StringComparison.Ordinal))
        {
            return true;
        }

        return false;
    }

    private static bool TryGetReferenceFragment(Uri uri, out string fragment)
    {
        fragment = string.Empty;
        var value = uri.OriginalString.Trim();
        if (value.StartsWith("url(", StringComparison.OrdinalIgnoreCase) &&
            value.EndsWith(")", StringComparison.Ordinal))
        {
            value = value.Substring(4, value.Length - 5).Trim().Trim('\'', '"');
        }

        var fragmentIndex = value.LastIndexOf('#');
        if (fragmentIndex < 0 || fragmentIndex + 1 >= value.Length)
        {
            return false;
        }

        fragment = value.Substring(fragmentIndex + 1);
        return !string.IsNullOrWhiteSpace(fragment);
    }

    private static void PruneDocumentToReferencedElement(SvgDocument document, SvgElement referencedElement)
    {
        var ancestorPath = new HashSet<SvgElement>();
        for (var current = referencedElement; current is not null; current = current.Parent)
        {
            ancestorPath.Add(current);
        }

        PruneElementChildren(document, ancestorPath, referencedElement);
    }

    private static void PruneElementChildren(SvgElement parent, HashSet<SvgElement> ancestorPath, SvgElement referencedElement)
    {
        using var processingScope = SvgProcessingLimits.Enter("filter processing");
        if (ReferenceEquals(parent, referencedElement) || parent is SvgDefinitionList)
        {
            return;
        }

        for (var i = parent.Children.Count - 1; i >= 0; i--)
        {
            var child = parent.Children[i];
            if (parent is SvgDocument && child is SvgDefinitionList)
            {
                continue;
            }

            if (!ancestorPath.Contains(child))
            {
                parent.Children.RemoveAt(i);
                continue;
            }

            PruneElementChildren(child, ancestorPath, referencedElement);
        }
    }

    private static bool HasDefinitionAncestor(SvgElement element)
    {
        for (var current = element.Parent; current is not null; current = current.Parent)
        {
            if (current is SvgDefinitionList)
            {
                return true;
            }
        }

        return false;
    }

    private static SKRect? FindNodeBoundsById(SvgSceneNode node, string? elementId)
    {
        using var processingScope = SvgProcessingLimits.Enter("filter processing");
        if (string.IsNullOrWhiteSpace(elementId))
        {
            return null;
        }

        if (string.Equals(node.ElementId, elementId, StringComparison.Ordinal))
        {
            return node.TransformedBounds;
        }

        foreach (var child in node.Children)
        {
            var bounds = FindNodeBoundsById(child, elementId);
            if (bounds is { })
            {
                return bounds;
            }
        }

        return null;
    }

    private List<SvgSceneFilterResult>? GetMergeInputFilters(SvgMerge svgMerge, SvgColourInterpolation colorInterpolationFilters, bool isFirst)
    {
        var inputs = new List<SvgSceneFilterResult>();

        foreach (var child in svgMerge.Children)
        {
            if (child is not SvgMergeNode svgMergeNode)
            {
                continue;
            }

            var inputFilter = GetInputFilter(svgMergeNode.Input, colorInterpolationFilters, _skFilterRegion, isFirst);
            if (inputFilter is null)
            {
                return null;
            }

            inputs.Add(inputFilter);
        }

        return inputs;
    }

    private SKImageFilter? CreateMerge(IReadOnlyList<SvgSceneFilterResult> inputs, SvgColourInterpolation colorInterpolationFilters, SKRect primitiveRegion, SKRect? cropRect = default)
    {
        var filters = new SKImageFilter[inputs.Count];

        for (var i = 0; i < inputs.Count; i++)
        {
            var inputFilter = inputs[i];
            if (inputFilter is { })
            {
                filters[i] = ApplyColourInterpolationAndClip(inputFilter, colorInterpolationFilters, primitiveRegion)!;
            }
            else
            {
                return default;
            }
        }

        return SKImageFilter.CreateMerge(filters, cropRect);
    }

    private SKImageFilter? CreateMorphology(SvgMorphology svgMorphology, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        TransformsService.GetOptionalNumbers(svgMorphology.Radius, 0f, 0f, out var radiusX, out var radiusY);

        if (_primitiveUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            var value = TransformsService.CalculateOtherPercentageValue(_skBounds);
            radiusX *= value;
            radiusY *= value;
        }

        if (!IsFinite(radiusX) || !IsFinite(radiusY) || radiusX < 0f || radiusY < 0f)
        {
            return default;
        }

        if (radiusX <= 0f && radiusY <= 0f)
        {
            return input;
        }

        var kernelRadiusX = radiusX <= 0f ? 0 : Math.Max(1, (int)Math.Ceiling(radiusX));
        var kernelRadiusY = radiusY <= 0f ? 0 : Math.Max(1, (int)Math.Ceiling(radiusY));

        return svgMorphology.Operator switch
        {
            SvgMorphologyOperator.Dilate => SKImageFilter.CreateDilate(kernelRadiusX, kernelRadiusY, input, cropRect),
            SvgMorphologyOperator.Erode => SKImageFilter.CreateErode(kernelRadiusX, kernelRadiusY, input, cropRect),
            _ => null,
        };
    }

    private static bool IsFinite(float value)
        => !float.IsNaN(value) && !float.IsInfinity(value);

    private static bool IsAxisAlignedScaleTranslate(SKMatrix matrix)
        => matrix.SkewX == 0f && matrix.SkewY == 0f;

    private static bool IsUsableRegion(SKRect region)
        => IsFinite(region.Left) &&
           IsFinite(region.Top) &&
           IsFinite(region.Right) &&
           IsFinite(region.Bottom) &&
           region.Width > 0f &&
           region.Height > 0f;

    private static bool TryConvertUnit(string value, out SvgUnit unit)
    {
        try
        {
            if (new SvgUnitConverter().ConvertFromString(value) is SvgUnit parsed &&
                IsFinite(parsed.Value))
            {
                unit = parsed;
                return true;
            }
        }
        catch (Exception exception) when (exception is not SvgProcessingLimitException)
        {
            // Invalid primitive subregion declarations fall back to the default subregion.
        }

        unit = default;
        return false;
    }

    private SKImageFilter? CreateOffset(SvgOffset svgOffset, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        var dxUnit = svgOffset.Dx;
        var dyUnit = svgOffset.Dy;
        var dx = CalculateHorizontalNumber(svgOffset, dxUnit, 0f);
        var dy = CalculateVerticalNumber(svgOffset, dyUnit, 0f);
        if (!IsFinite(dx) || !IsFinite(dy))
        {
            return default;
        }

        return SKImageFilter.CreateOffset(dx, dy, input, cropRect);
    }

    private SKImageFilter? CreateSpecularLighting(SvgSpecularLighting svgSpecularLighting, SvgVisualElement svgVisualElement, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        var lightColor = GetFilterPrimitiveColor(svgSpecularLighting, svgSpecularLighting.LightingColor);
        if (lightColor is null)
        {
            return default;
        }

        var surfaceScale = svgSpecularLighting.SurfaceScale;
        var specularConstant = svgSpecularLighting.SpecularConstant;
        if (specularConstant < 0f)
        {
            specularConstant = 0f;
        }
        var specularExponent = svgSpecularLighting.SpecularExponent;
        if (specularExponent < 1f)
        {
            specularExponent = 1f;
        }
        else if (specularExponent > 128f)
        {
            specularExponent = 128f;
        }
        // TODO: svgSpecularLighting.KernelUnitLength

        switch (svgSpecularLighting.LightSource)
        {
            case SvgDistantLight svgDistantLight:
                {
                    var direction = GetDirection(svgDistantLight);
                    return SKImageFilter.CreateDistantLitSpecular(direction, lightColor.Value, surfaceScale, specularConstant, specularExponent, input, cropRect);
                }
            case SvgPointLight svgPointLight:
                {
                    var location = GetPoint3(svgPointLight.X, svgPointLight.Y, svgPointLight.Z);
                    return SKImageFilter.CreatePointLitSpecular(location, lightColor.Value, surfaceScale, specularConstant, specularExponent, input, cropRect);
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
                    return SKImageFilter.CreateSpotLitSpecular(location, target, specularExponentSpotLight, limitingConeAngle, lightColor.Value, surfaceScale, specularConstant, specularExponent, input, cropRect);
                }
        }
        return default;
    }

    private SKImageFilter? CreateTile(SvgTile svgTile, SKRect srcBounds, SKRect dstBounds, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        var src = srcBounds;
        var dst = dstBounds;
        return SKImageFilter.CreateTile(src, dst, input);
    }

    private SKImageFilter? CreateTurbulence(SvgTurbulence svgTurbulence, SKRect? cropRect = default)
    {
        TransformsService.GetOptionalNumbers(svgTurbulence.BaseFrequency, 0f, 0f, out var baseFrequencyX, out var baseFrequencyY);

        if (!IsFinite(baseFrequencyX) || !IsFinite(baseFrequencyY) || baseFrequencyX < 0f || baseFrequencyY < 0f)
        {
            return default;
        }

        var numOctaves = svgTurbulence.NumOctaves;

        if (numOctaves < 0)
        {
            return default;
        }

        var seed = svgTurbulence.Seed;
        if (!IsFinite(seed))
        {
            return default;
        }

        var skPaint = new SKPaint
        {
            Style = SKPaintStyle.StrokeAndFill
        };

        SKPointI tileSize;
        switch (svgTurbulence.StitchTiles)
        {
            default:
            case SvgStitchType.NoStitch:
                tileSize = SKPointI.Empty;
                break;

            case SvgStitchType.Stitch:
                // TODO: SvgStitchType.Stitch
                tileSize = new SKPointI();
                break;
        }

        SKShader skShader;
        switch (svgTurbulence.Type)
        {
            default:
            case SvgTurbulenceType.FractalNoise:
                skShader = SKShader.CreatePerlinNoiseFractalNoise(baseFrequencyX, baseFrequencyY, numOctaves, seed, tileSize);
                break;

            case SvgTurbulenceType.Turbulence:
                skShader = SKShader.CreatePerlinNoiseTurbulence(baseFrequencyX, baseFrequencyY, numOctaves, seed, tileSize);
                break;
        }

        skPaint.Shader = skShader;

        if (cropRect is null)
        {
            cropRect = _skFilterRegion;
        }

        return SKImageFilter.CreatePaint(skPaint, cropRect);
    }
}

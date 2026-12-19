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

    private bool TryInitializeCssFilterList(IReadOnlyList<CssFilterStep> steps, out bool hasFilter)
    {
        hasFilter = false;
        SKImageFilter? current = null;
        var currentRegion = _skBounds;

        foreach (var step in steps)
        {
            if (step.Function is { } function)
            {
                var filterRegion = CalculateCssFilterRegion(currentRegion, function);
                current = CreateCssFilterFunction(function, current, filterRegion);
                if (current is null)
                {
                    return false;
                }

                currentRegion = filterRegion;
                continue;
            }

            if (step.Uri is not { } uri)
            {
                return false;
            }

            if (ResolveFilterReference(_svgVisualElement, uri) is null)
            {
                continue;
            }

            var sourceGraphic = current is { }
                ? new SvgSceneFilterResult(SourceGraphic, current, SvgColourInterpolation.SRGB)
                : null;
            var filterContext = new SvgSceneFilterContext(
                _sceneDocument,
                _svgVisualElement,
                _skBounds,
                _skViewport,
                _filterSource,
                _assetLoader,
                _references,
                uri,
                sourceGraphic,
                currentRegion,
                _targetTransform,
                _initialReferenceUri);

            if (!filterContext.IsValid || filterContext.FilterPaint?.ImageFilter is not { } imageFilter)
            {
                return false;
            }

            _usesGlobalFeImageCoordinates |= filterContext._usesGlobalFeImageCoordinates;
            _usesNonAxisFeImageCoordinates |= filterContext._usesNonAxisFeImageCoordinates;
            _usesGlobalLayer |= filterContext.UsesGlobalLayer && steps.Count == 1 && sourceGraphic is null;
            current = imageFilter;
            currentRegion = filterContext.FilterClip ?? currentRegion;
        }

        if (current is null)
        {
            IsValid = true;
            FilterClip = default;
            return true;
        }

        _skFilterRegion = currentRegion;
        _lastResult = new SvgSceneFilterResult(null, current, SvgColourInterpolation.SRGB);
        hasFilter = true;
        return true;
    }

    private SKImageFilter? CreateCssFilterFunction(CssFilterFunction function, SKImageFilter? input, SKRect cropRect)
    {
        switch (function.Name)
        {
            case "blur":
                return SKImageFilter.CreateBlur(function.Values[0], function.Values[0], input, cropRect);
            case "brightness":
                return CreateCssColorMatrixFilter(CreateBrightnessMatrix(function.Values[0]), input, cropRect);
            case "contrast":
                return CreateCssColorMatrixFilter(CreateContrastMatrix(function.Values[0]), input, cropRect);
            case "grayscale":
                return CreateCssColorMatrixFilter(CreateGrayscaleMatrix(function.Values[0]), input, cropRect);
            case "hue-rotate":
                return CreateCssColorMatrixFilter(CreateHueRotateMatrix(function.Values[0]), input, cropRect);
            case "invert":
                return CreateCssColorMatrixFilter(CreateInvertMatrix(function.Values[0]), input, cropRect);
            case "opacity":
                return CreateCssColorMatrixFilter(CreateOpacityMatrix(function.Values[0]), input, cropRect);
            case "saturate":
                return CreateCssColorMatrixFilter(CreateSaturateMatrix(function.Values[0]), input, cropRect);
            case "sepia":
                return CreateCssColorMatrixFilter(CreateSepiaMatrix(function.Values[0]), input, cropRect);
            case "drop-shadow":
                return CreateCssDropShadow(function, input, cropRect);
            default:
                return null;
        }
    }

    private static SKImageFilter CreateCssColorMatrixFilter(float[] matrix, SKImageFilter? input, SKRect cropRect)
        => SKImageFilter.CreateColorFilter(SKColorFilter.CreateColorMatrix(matrix), input, cropRect);

    private static SKImageFilter? CreateCssDropShadow(CssFilterFunction function, SKImageFilter? input, SKRect cropRect)
    {
        var dx = function.Values[0];
        var dy = function.Values[1];
        var sigma = function.Values[2];
        var color = function.Color;

        var alphaMatrix = new float[]
        {
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 1f, 0f
        };
        var alpha = SKImageFilter.CreateColorFilter(SKColorFilter.CreateColorMatrix(alphaMatrix), input);
        var blurredAlpha = SKImageFilter.CreateBlur(sigma, sigma, alpha, cropRect);
        var offsetAlpha = SKImageFilter.CreateOffset(dx, dy, blurredAlpha, cropRect);

        var colorizeMatrix = new float[]
        {
            0f, 0f, 0f, color.Red / 255f, 0f,
            0f, 0f, 0f, color.Green / 255f, 0f,
            0f, 0f, 0f, color.Blue / 255f, 0f,
            0f, 0f, 0f, color.Alpha / 255f, 0f
        };
        var shadow = SKImageFilter.CreateColorFilter(SKColorFilter.CreateColorMatrix(colorizeMatrix), offsetAlpha, cropRect);
        var source = input ?? CreateCssColorMatrixFilter(CreateIdentityColorMatrix(), null, cropRect);

        return SKImageFilter.CreateMerge(new[] { shadow, source }, cropRect);
    }

    private static SKRect CalculateCssFilterRegion(SKRect sourceBounds, CssFilterFunction function)
    {
        var region = sourceBounds;

        if (!IsUsableRegion(region))
        {
            return region;
        }

        switch (function.Name)
        {
            case "blur":
                region = Inflate(region, function.Values[0] * 3f, function.Values[0] * 3f);
                break;
            case "drop-shadow":
                var shadow = Offset(region, function.Values[0], function.Values[1]);
                shadow = Inflate(shadow, function.Values[2] * 3f, function.Values[2] * 3f);
                region = SKRect.Union(region, shadow);
                break;
        }

        return region;
    }

    private static bool TryGetCssFilterSteps(SvgVisualElement visualElement, SKRect bounds, out IReadOnlyList<CssFilterStep> steps)
    {
        if (visualElement.TryGetOwnCascadedCssDeclarationValue("filter", out var cssValue))
        {
            return TryGetCssFilterStepsFromValue(cssValue, visualElement, bounds, invalidVarComputesToNone: true, allowUnitlessLengths: false, out steps);
        }

        if (TryGetInlineStyleDeclarationValue(visualElement, "filter", out cssValue))
        {
            return TryGetCssFilterStepsFromValue(cssValue, visualElement, bounds, invalidVarComputesToNone: true, allowUnitlessLengths: false, out steps);
        }

        if (!visualElement.TryGetOwnCascadedStyleValue("filter", out var value))
        {
            steps = s_emptyCssFilterSteps;
            return false;
        }

        var containsVar = ContainsCssVarFunction(value);
        var isPresentationAttribute =
            (SvgService.TryGetAttribute(visualElement, "filter", out var attributeValue) &&
             string.Equals(value.Trim(), attributeValue.Trim(), StringComparison.Ordinal)) ||
            (visualElement.TryGetOwnPresentationStyleValue("filter", out var presentationValue) &&
             string.Equals(value.Trim(), presentationValue.Trim(), StringComparison.Ordinal));
        var useCssValueRules = containsVar || !isPresentationAttribute;
        return TryGetCssFilterStepsFromValue(
            value,
            visualElement,
            bounds,
            invalidVarComputesToNone: useCssValueRules,
            allowUnitlessLengths: !useCssValueRules,
            out steps);
    }

    private static bool TryGetInlineStyleDeclarationValue(SvgElement element, string propertyName, out string value)
    {
        value = string.Empty;
        if (!element.CustomAttributes.TryGetValue("style", out var styleText) ||
            string.IsNullOrWhiteSpace(styleText))
        {
            return false;
        }

        var found = false;
        var index = 0;
        while (index < styleText.Length)
        {
            var declarationStart = index;
            if (!TryFindInlineStyleDeclarationEnd(styleText, ref index, out var declarationEnd))
            {
                return false;
            }

            if (TryFindInlineStyleDeclarationSeparator(styleText, declarationStart, declarationEnd, out var separatorIndex))
            {
                var name = styleText.Substring(declarationStart, separatorIndex - declarationStart).Trim();
                if (string.Equals(name, propertyName, StringComparison.OrdinalIgnoreCase))
                {
                    value = styleText.Substring(separatorIndex + 1, declarationEnd - separatorIndex - 1).Trim();
                    found = true;
                }
            }

            index++;
        }

        return found;
    }

    private static bool TryFindInlineStyleDeclarationEnd(string styleText, ref int index, out int declarationEnd)
    {
        var quote = '\0';
        var escape = false;
        var depth = 0;
        for (; index < styleText.Length; index++)
        {
            var current = styleText[index];
            if (escape)
            {
                escape = false;
                continue;
            }

            if (current == '\\')
            {
                escape = true;
                continue;
            }

            if (quote != '\0')
            {
                if (current == quote)
                {
                    quote = '\0';
                }

                continue;
            }

            if (current == '"' || current == '\'')
            {
                quote = current;
                continue;
            }

            if (current == '(')
            {
                depth++;
                continue;
            }

            if (current == ')' && depth > 0)
            {
                depth--;
                continue;
            }

            if (current == ';' && depth == 0)
            {
                declarationEnd = index;
                return true;
            }
        }

        declarationEnd = styleText.Length;
        return quote == '\0' && depth == 0;
    }

    private static bool TryFindInlineStyleDeclarationSeparator(string styleText, int start, int end, out int separatorIndex)
    {
        var quote = '\0';
        var escape = false;
        var depth = 0;
        for (var i = start; i < end; i++)
        {
            var current = styleText[i];
            if (escape)
            {
                escape = false;
                continue;
            }

            if (current == '\\')
            {
                escape = true;
                continue;
            }

            if (quote != '\0')
            {
                if (current == quote)
                {
                    quote = '\0';
                }

                continue;
            }

            if (current == '"' || current == '\'')
            {
                quote = current;
                continue;
            }

            if (current == '(')
            {
                depth++;
                continue;
            }

            if (current == ')' && depth > 0)
            {
                depth--;
                continue;
            }

            if (current == ':' && depth == 0)
            {
                separatorIndex = i;
                return true;
            }
        }

        separatorIndex = -1;
        return false;
    }

    private static bool TryGetCssFilterStepsFromValue(
        string value,
        SvgVisualElement visualElement,
        SKRect bounds,
        bool invalidVarComputesToNone,
        bool allowUnitlessLengths,
        out IReadOnlyList<CssFilterStep> steps)
    {
        steps = s_emptyCssFilterSteps;
        if (string.IsNullOrWhiteSpace(value))
        {
            return invalidVarComputesToNone;
        }

        value = value.Trim();
        if (string.Equals(value, "initial", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(value, "unset", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(value, "revert", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(value, "revert-layer", StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        if (string.Equals(value, "inherit", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var containsVar = ContainsCssVarFunction(value);
        if (SvgCssVariableResolver.TryResolveValue(visualElement, value, out var resolvedValue))
        {
            value = resolvedValue.Trim();
        }
        else if (containsVar && invalidVarComputesToNone)
        {
            return true;
        }

        if (string.Equals(value, "none", StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        if (TryParseSingleCssUrlFilter(value, out var singleFilterUri))
        {
            steps = new[] { new CssFilterStep(singleFilterUri) };
            return true;
        }

        if (!TryParseCssFilterList(value, visualElement, bounds, allowUnitlessLengths, out var parsedSteps) ||
            parsedSteps.Count == 0)
        {
            steps = s_emptyCssFilterSteps;
            return invalidVarComputesToNone;
        }

        steps = parsedSteps;
        return true;
    }

    private static bool ContainsCssVarFunction(string value)
    {
        for (var i = 0; i + 4 <= value.Length; i++)
        {
            if (i > 0 && IsCssIdentifierCharacter(value[i - 1]))
            {
                continue;
            }

            if (value.AsSpan(i, 3).Equals("var".AsSpan(), StringComparison.OrdinalIgnoreCase) &&
                value[i + 3] == '(')
            {
                return true;
            }
        }

        return false;
    }

    private static bool IsCssIdentifierCharacter(char value)
    {
        return char.IsLetterOrDigit(value) || value is '-' or '_';
    }

    private static bool TryConsumeCssUrl(string value, ref int index, out Uri? filterUri)
    {
        filterUri = null;
        SkipCssWhitespace(value, ref index);
        if (value.Length - index < 4 ||
            !value.AsSpan(index, 4).Equals("url(".AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var start = index + 4;
        var current = start;
        var quote = '\0';
        while (current < value.Length)
        {
            var ch = value[current];
            if (quote != '\0')
            {
                if (ch == quote)
                {
                    quote = '\0';
                }

                current++;
                continue;
            }

            if (ch == '"' || ch == '\'')
            {
                quote = ch;
                current++;
                continue;
            }

            if (ch == ')')
            {
                var inner = value.Substring(start, current - start).Trim();
                if (inner.Length >= 2 &&
                    ((inner[0] == '"' && inner[inner.Length - 1] == '"') ||
                     (inner[0] == '\'' && inner[inner.Length - 1] == '\'')))
                {
                    inner = inner.Substring(1, inner.Length - 2).Trim();
                }

                if (inner.Length <= 0 || !Uri.TryCreate(inner, UriKind.RelativeOrAbsolute, out filterUri))
                {
                    filterUri = null;
                    return false;
                }

                index = current + 1;
                return true;
            }

            current++;
        }

        return false;
    }

    private static bool TryParseSingleCssUrlFilter(string value, out Uri filterUri)
    {
        filterUri = null!;
        var index = 0;
        if (!TryConsumeCssUrl(value, ref index, out var parsedUri) || parsedUri is null)
        {
            return false;
        }

        SkipCssWhitespace(value, ref index);
        if (index != value.Length)
        {
            return false;
        }

        filterUri = parsedUri;
        return true;
    }
}

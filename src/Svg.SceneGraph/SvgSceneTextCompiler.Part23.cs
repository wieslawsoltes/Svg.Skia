using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Text;
using System.Text.RegularExpressions;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;
using Svg.Pathing;

namespace Svg.Skia;

internal static partial class SvgSceneTextCompiler
{

    private static bool TryParseImageShapeToken(string value, out string href, out string shapeBoxKeyword)
    {
        href = string.Empty;
        shapeBoxKeyword = string.Empty;
        var imageValue = value.Trim();
        if (TrySplitLeadingShapeBoxKeyword(imageValue, out var leadingShapeBoxKeyword, out var leadingImageValue) &&
            TryCreateCssReferenceUriText(leadingImageValue, out _, out href))
        {
            shapeBoxKeyword = leadingShapeBoxKeyword;
            return true;
        }

        if (TrySplitTrailingShapeBoxKeyword(imageValue, out var trailingImageValue, out var trailingShapeBoxKeyword) &&
            TryCreateCssReferenceUriText(trailingImageValue, out _, out href))
        {
            shapeBoxKeyword = trailingShapeBoxKeyword;
            return true;
        }

        return TryCreateCssReferenceUriText(imageValue, out _, out href);
    }

    private static SKRect GetShapeTextBounds(IReadOnlyList<InlineSizeTextShape> shapes)
    {
        if (shapes.Count == 0)
        {
            return SKRect.Empty;
        }

        var bounds = shapes[0].Bounds;
        if (!shapes[0].EffectiveBounds.IsEmpty)
        {
            bounds = shapes[0].EffectiveBounds;
        }

        for (var i = 1; i < shapes.Count; i++)
        {
            var shapeBounds = shapes[i].EffectiveBounds.IsEmpty ? shapes[i].Bounds : shapes[i].EffectiveBounds;
            bounds = new SKRect(
                Math.Min(bounds.Left, shapeBounds.Left),
                Math.Min(bounds.Top, shapeBounds.Top),
                Math.Max(bounds.Right, shapeBounds.Right),
                Math.Max(bounds.Bottom, shapeBounds.Bottom));
        }

        return bounds;
    }

    private static float GetShapeInsideFirstBaseline(
        IReadOnlyList<PreparedSequentialRun> preparedRuns,
        SKRect shapeBounds,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        return shapeBounds.Top + GetShapeInsideFirstBaselineOffset(preparedRuns, geometryBounds, assetLoader);
    }

    private static float GetShapeInsideFirstBaselineOffset(
        IReadOnlyList<PreparedSequentialRun> preparedRuns,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var styleSource = preparedRuns.Count > 0 ? preparedRuns[0].StyleSource : null;
        for (var i = 0; i < preparedRuns.Count; i++)
        {
            if (!string.IsNullOrEmpty(preparedRuns[i].Text))
            {
                styleSource = preparedRuns[i].StyleSource;
                break;
            }
        }

        if (styleSource is null)
        {
            return 0f;
        }

        var paint = new SKPaint();
        PaintingService.SetPaintText(styleSource, geometryBounds, paint);
        var metrics = assetLoader.GetFontMetrics(paint);
        EnsureUsableFontMetrics(ref metrics, paint.TextSize);
        var lineAdvance = ResolveInlineSizeLineAdvance(styleSource, geometryBounds, assetLoader, paint, metrics);
        return Math.Max(-metrics.Ascent, lineAdvance * 0.85f);
    }

    private static bool TryResolveShapeTextBounds(
        SvgTextBase svgTextBase,
        string? value,
        SKRect viewport,
        out SKRect bounds)
    {
        bounds = SKRect.Empty;
        if (!TryResolveShapeTextShape(svgTextBase, value, viewport, out var shape))
        {
            return false;
        }

        bounds = shape.Bounds;
        return bounds.Width > 0f && bounds.Height > 0f;
    }

    private static bool TryResolveShapeTextShape(
        SvgTextBase svgTextBase,
        string? value,
        SKRect viewport,
        out InlineSizeTextShape shape)
    {
        shape = default;
        if (!TryCreateCssReferenceUri(value, out var uri))
        {
            return false;
        }

        return TryResolveShapeTextShape(svgTextBase, uri, viewport, out shape);
    }

    private static bool TryResolveShapeTextShape(
        SvgTextBase svgTextBase,
        Uri uri,
        SKRect viewport,
        out InlineSizeTextShape shape)
    {
        return TryResolveShapeTextShape(svgTextBase, uri, viewport, assetLoader: null, padding: 0f, margin: 0f, isVertical: false, out shape);
    }

    private static bool TryResolveShapeTextShape(
        SvgTextBase svgTextBase,
        Uri uri,
        SKRect viewport,
        ISvgAssetLoader? assetLoader,
        float padding,
        float margin,
        bool isVertical,
        out InlineSizeTextShape shape)
    {
        shape = default;
        var referencedElement = SvgService.GetReference<SvgElement>(svgTextBase, uri);
        if (referencedElement is null ||
            !SvgSceneCompiler.TryGetDirectVisualPath(referencedElement, viewport, out var path) ||
            path is null ||
            path.IsEmpty)
        {
            return false;
        }

        var samples = BuildPathSamples(path);
        if (samples.Count > 0 && referencedElement is SvgVisualElement referencedVisualElement)
        {
            var transform = GetTextPathReferenceTransform(referencedVisualElement);
            if (!IsIdentityTransform(transform))
            {
                samples = TransformPathSamples(samples, transform);
            }
        }

        var bounds = samples.Count > 0 ? GetPathSampleBounds(samples) : path.Bounds;
        var referencedMargin = assetLoader is not null &&
                               TryResolveShapeSpacing(referencedElement, "shape-margin", svgTextBase, viewport, assetLoader, isVertical, out var ownMargin)
            ? ownMargin
            : margin;
        shape = new InlineSizeTextShape(bounds, samples.ToArray(), padding, referencedMargin, path.FillType);
        return bounds.Width > 0f && bounds.Height > 0f;
    }

    private static float ResolveShapeSpacing(
        SvgTextBase svgTextBase,
        string attributeName,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        bool isVertical)
    {
        return TryGetComputedShapeSpacing(svgTextBase, attributeName, out var rawSpacing) &&
               TryResolveShapeSpacingValue(rawSpacing, svgTextBase, viewport, assetLoader, isVertical, out var spacing)
            ? spacing
            : 0f;
    }

    private static bool TryResolveShapeSpacing(
        SvgElement element,
        string attributeName,
        SvgTextBase contextText,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        bool isVertical,
        out float spacing)
    {
        spacing = 0f;
        return TryGetComputedShapeSpacing(element, attributeName, out var rawSpacing) &&
               TryResolveShapeSpacingValue(rawSpacing, contextText, viewport, assetLoader, isVertical, out spacing);
    }

    private static bool TryGetComputedShapeSpacing(SvgElement element, string attributeName, out string? value)
    {
        value = attributeName switch
        {
            "shape-padding" => element.ShapePadding,
            "shape-margin" => element.ShapeMargin,
            _ => null
        };

        return !string.IsNullOrWhiteSpace(value);
    }

    private static bool TryResolveShapeSpacingValue(
        string? value,
        SvgTextBase contextText,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        bool isVertical,
        out float spacing)
    {
        spacing = 0f;
        if (string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        try
        {
            var unit = SvgUnitConverter.Parse(value.AsSpan().Trim());
            spacing = ResolveTextUnitValue(unit, isVertical ? UnitRenderingType.Vertical : UnitRenderingType.Horizontal, contextText, viewport, assetLoader);
            spacing = Math.Max(0f, spacing);
            return true;
        }
        catch (Exception exception) when (exception is not SvgProcessingLimitException)
        {
            return false;
        }
    }

    private static float ResolveShapeImageThreshold(SvgTextBase svgTextBase)
    {
        var value = svgTextBase.ShapeImageThreshold;
        return !string.IsNullOrWhiteSpace(value) &&
               float.TryParse(value.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out var threshold)
            ? Math.Max(0f, Math.Min(1f, threshold))
            : 0f;
    }

    private static bool TryResolveBasicShapeTextShape(
        SvgTextBase svgTextBase,
        string? value,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        float padding,
        float margin,
        out InlineSizeTextShape shape)
    {
        shape = default;
        if (string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        var originalShapeValue = value!.Trim();
        var trimmed = originalShapeValue;
        if (!TryResolveShapeBox(svgTextBase, trimmed, viewport, geometryBounds, out var referenceBox, out trimmed))
        {
            return false;
        }

        if (!TryBuildBasicShapePath(trimmed, referenceBox, out var path) &&
            !referenceBox.Equals(viewport) &&
            TryResolveShapeBox(svgTextBase, originalShapeValue, viewport, SKRect.Empty, out var fallbackReferenceBox, out trimmed))
        {
            _ = TryBuildBasicShapePath(trimmed, fallbackReferenceBox, out path);
        }

        if (path.IsEmpty)
        {
            return false;
        }

        var samples = BuildPathSamples(path);
        var bounds = samples.Count > 0 ? GetPathSampleBounds(samples) : path.Bounds;
        shape = new InlineSizeTextShape(bounds, samples.ToArray(), padding, margin, path.FillType);
        return bounds.Width > 0f && bounds.Height > 0f;

        bool TryBuildBasicShapePath(string shapeText, SKRect shapeReferenceBox, out SKPath shapePath)
        {
            shapePath = new SKPath();
            if (string.IsNullOrWhiteSpace(shapeText))
            {
                shapePath.AddRect(shapeReferenceBox);
            }
            else if (TryParseInsetShape(shapeText, svgTextBase, shapeReferenceBox, assetLoader, out var insetRect, out var insetCornerRadii))
            {
                AppendInsetShapePath(shapePath, insetRect, insetCornerRadii);
            }
            else if (TryParseCircleShape(shapeText, svgTextBase, shapeReferenceBox, assetLoader, out var circleX, out var circleY, out var circleRadius))
            {
                shapePath.AddCircle(circleX, circleY, circleRadius);
            }
            else if (TryParseEllipseShape(shapeText, svgTextBase, shapeReferenceBox, assetLoader, out var ellipseRect))
            {
                shapePath.AddOval(ellipseRect);
            }
            else if (TryParsePolygonShape(shapeText, svgTextBase, shapeReferenceBox, assetLoader, out var points, out var polygonFillType))
            {
                shapePath.FillType = polygonFillType;
                shapePath.AddPoly(points, close: true);
            }

            return !shapePath.IsEmpty;
        }
    }

    private static bool TryResolveShapeBox(
        SvgTextBase svgTextBase,
        string value,
        SKRect viewport,
        SKRect geometryBounds,
        out SKRect referenceBox,
        out string shapeValue)
    {
        referenceBox = viewport;
        shapeValue = value.Trim();
        if (string.IsNullOrWhiteSpace(shapeValue))
        {
            return false;
        }

        if (IsCssShapeBoxKeyword(shapeValue))
        {
            return TryResolveShapeBoxKeyword(svgTextBase, shapeValue, viewport, geometryBounds, out referenceBox, out shapeValue);
        }

        if (TrySplitLeadingShapeBoxKeyword(shapeValue, out var leadingShapeBoxKeyword, out var leadingBasicShape))
        {
            if (string.IsNullOrWhiteSpace(leadingBasicShape) ||
                !TryResolveShapeBoxKeyword(svgTextBase, leadingShapeBoxKeyword, viewport, geometryBounds, out referenceBox, out _))
            {
                return false;
            }

            shapeValue = leadingBasicShape;
            return true;
        }

        if (!TrySplitTrailingShapeBoxKeyword(shapeValue, out var basicShape, out var shapeBoxKeyword))
        {
            return true;
        }

        if (string.IsNullOrWhiteSpace(basicShape) ||
            !TryResolveShapeBoxKeyword(svgTextBase, shapeBoxKeyword, viewport, geometryBounds, out referenceBox, out _))
        {
            return false;
        }

        shapeValue = basicShape;
        return true;
    }

    private static bool TryResolveShapeBoxKeyword(
        SvgTextBase svgTextBase,
        string keyword,
        SKRect viewport,
        SKRect geometryBounds,
        out SKRect referenceBox,
        out string shapeValue)
    {
        referenceBox = SKRect.Empty;
        shapeValue = string.Empty;
        if (keyword.Equals("view-box", StringComparison.OrdinalIgnoreCase))
        {
            referenceBox = viewport;
            return referenceBox.Width > 0f && referenceBox.Height > 0f;
        }

        if (!IsCssShapeBoxKeyword(keyword))
        {
            return false;
        }

        if (!geometryBounds.IsEmpty &&
            geometryBounds.Width > 0f &&
            geometryBounds.Height > 0f)
        {
            referenceBox = ResolveSvgShapeBoxKeyword(svgTextBase, keyword, geometryBounds, viewport);
            return referenceBox.Width > 0f && referenceBox.Height > 0f;
        }

        referenceBox = viewport;
        return referenceBox.Width > 0f && referenceBox.Height > 0f;
    }

    private static SKRect ResolveSvgShapeBoxKeyword(SvgTextBase svgTextBase, string keyword, SKRect geometryBounds, SKRect viewport)
    {
        if (keyword.Equals("stroke-box", StringComparison.OrdinalIgnoreCase) ||
            keyword.Equals("border-box", StringComparison.OrdinalIgnoreCase) ||
            keyword.Equals("margin-box", StringComparison.OrdinalIgnoreCase))
        {
            return ResolveShapeStrokeBox(svgTextBase, geometryBounds, viewport);
        }

        return geometryBounds;
    }

    private static SKRect ResolveShapeStrokeBox(SvgTextBase svgTextBase, SKRect geometryBounds, SKRect viewport)
    {
        if (!SvgScenePaintingService.IsValidStroke(svgTextBase, geometryBounds))
        {
            return geometryBounds;
        }

        var strokeWidth = svgTextBase.StrokeWidth.ToDeviceValue(UnitRenderingType.Other, svgTextBase, viewport);
        if (strokeWidth <= 0f)
        {
            return geometryBounds;
        }

        return new SKRect(
            geometryBounds.Left - (strokeWidth * 0.5f),
            geometryBounds.Top - (strokeWidth * 0.5f),
            geometryBounds.Right + (strokeWidth * 0.5f),
            geometryBounds.Bottom + (strokeWidth * 0.5f));
    }

    private static bool TrySplitLeadingShapeBoxKeyword(string value, out string shapeBoxKeyword, out string basicShape)
    {
        shapeBoxKeyword = string.Empty;
        basicShape = value;
        var separatorIndex = -1;
        for (var i = 0; i < value.Length; i++)
        {
            if (char.IsWhiteSpace(value[i]))
            {
                separatorIndex = i;
                break;
            }
        }

        if (separatorIndex < 0)
        {
            return false;
        }

        var candidate = value.Substring(0, separatorIndex).Trim();
        if (!IsCssShapeBoxKeyword(candidate))
        {
            return false;
        }

        shapeBoxKeyword = candidate;
        basicShape = value.Substring(separatorIndex + 1).Trim();
        return true;
    }

    private static bool TrySplitTrailingShapeBoxKeyword(string value, out string basicShape, out string shapeBoxKeyword)
    {
        basicShape = value;
        shapeBoxKeyword = string.Empty;
        var lastSeparatorIndex = -1;
        var depth = 0;
        var quote = '\0';

        for (var i = 0; i < value.Length; i++)
        {
            var ch = value[i];
            if (quote != '\0')
            {
                if (ch == quote)
                {
                    quote = '\0';
                }

                continue;
            }

            if (ch == '\'' || ch == '"')
            {
                quote = ch;
                continue;
            }

            if (ch == '(')
            {
                depth++;
                continue;
            }

            if (ch == ')' && depth > 0)
            {
                depth--;
                continue;
            }

            if (depth == 0 && char.IsWhiteSpace(ch))
            {
                lastSeparatorIndex = i;
            }
        }

        if (lastSeparatorIndex < 0)
        {
            return false;
        }

        var candidate = value.Substring(lastSeparatorIndex + 1).Trim();
        if (!IsCssShapeBoxKeyword(candidate))
        {
            return false;
        }

        basicShape = value.Substring(0, lastSeparatorIndex).Trim();
        shapeBoxKeyword = candidate;
        return true;
    }

    private static bool IsCssShapeBoxKeyword(string value)
    {
        return value.Equals("view-box", StringComparison.OrdinalIgnoreCase) ||
               value.Equals("fill-box", StringComparison.OrdinalIgnoreCase) ||
               value.Equals("stroke-box", StringComparison.OrdinalIgnoreCase) ||
               value.Equals("margin-box", StringComparison.OrdinalIgnoreCase) ||
               value.Equals("border-box", StringComparison.OrdinalIgnoreCase) ||
               value.Equals("padding-box", StringComparison.OrdinalIgnoreCase) ||
               value.Equals("content-box", StringComparison.OrdinalIgnoreCase);
    }

    private static bool TryParseInsetShape(
        string value,
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SKRect rect,
        out CssCornerRadii cornerRadii)
    {
        rect = SKRect.Empty;
        cornerRadii = default;
        if (!TryGetCssFunctionArguments(value, "inset", out var arguments))
        {
            return false;
        }

        if (!TrySplitCssShapeKeyword(arguments, "round", out var insetArguments, out var radiusArguments))
        {
            insetArguments = arguments;
            radiusArguments = string.Empty;
        }

        if (!TryParseInsetOffsets(insetArguments, svgTextBase, viewport, assetLoader, out rect))
        {
            return false;
        }

        return string.IsNullOrWhiteSpace(radiusArguments) ||
               TryParseInsetRoundRadii(radiusArguments, svgTextBase, rect, assetLoader, out cornerRadii);
    }
}

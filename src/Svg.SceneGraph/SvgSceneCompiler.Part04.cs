using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg;
using Svg.DataTypes;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

public static partial class SvgSceneCompiler
{

    private static bool TryGetElementGeometryBounds(SvgElement element, SKRect viewport, out SKRect bounds)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene traversal");
        bounds = SKRect.Empty;

        if (TryGetDirectVisualPath(element, viewport, out var path) && path is not null)
        {
            bounds = path.Bounds;
            return !bounds.IsEmpty;
        }

        for (var i = 0; i < element.Children.Count; i++)
        {
            if (!TryGetElementGeometryBounds(element.Children[i], viewport, out var childBounds) ||
                childBounds.IsEmpty)
            {
                continue;
            }

            if (element.Children[i] is SvgVisualElement { Transforms.Count: > 0 } childVisual)
            {
                childBounds = TransformsService.ToMatrix(childVisual.Transforms).MapRect(childBounds);
            }

            bounds = bounds.IsEmpty
                ? childBounds
                : SKRect.Union(bounds, childBounds);
        }

        return !bounds.IsEmpty;
    }

    /// <summary>
    /// SVG 1.1 5.6 (struct.UseElement#2) and 5.5: for a <c>use</c> of a <c>symbol</c> or <c>svg</c>, a
    /// width or height of zero disables rendering, and a negative value is an error. Chrome
    /// renders nothing in both cases, so neither does Svg.Skia. For other referenced elements
    /// width and height are not used.
    /// </summary>
    internal static bool UseDimensionsDisableRendering(
        SvgElement? referencedElement,
        bool hasExplicitWidth,
        float width,
        bool hasExplicitHeight,
        float height)
    {
        return referencedElement is SvgSymbol or SvgFragment &&
               ((hasExplicitWidth && width <= 0f) || (hasExplicitHeight && height <= 0f));
    }

    private static float ResolveUseDimension(
        SvgUse svgUse,
        SvgElement? referencedElement,
        bool hasExplicitDimension,
        float deviceValue,
        UnitRenderingType renderingType,
        SKRect viewport)
    {
        if ((!hasExplicitDimension || deviceValue <= 0f) &&
            TryGetReferencedUseDimension(referencedElement, renderingType, viewport, out var referencedDimension) &&
            referencedDimension > 0f)
        {
            return referencedDimension;
        }

        return deviceValue > 0f
            ? deviceValue
            : new SvgUnit(SvgUnitType.Percentage, 100f).ToDeviceValue(renderingType, svgUse, viewport);
    }

    private static bool TryGetReferencedUseDimension(
        SvgElement? referencedElement,
        UnitRenderingType renderingType,
        SKRect viewport,
        out float dimension)
    {
        dimension = 0f;

        switch (referencedElement)
        {
            case SvgSymbol svgSymbol:
                var symbolDimension = renderingType == UnitRenderingType.Horizontal
                    ? svgSymbol.Width
                    : svgSymbol.Height;
                if (symbolDimension == SvgUnit.None || symbolDimension == SvgUnit.Empty)
                {
                    return false;
                }

                dimension = symbolDimension.ToDeviceValue(renderingType, svgSymbol, viewport);
                return dimension > 0f;

            case SvgFragment svgFragment:
                var size = SvgService.GetDimensions(svgFragment, viewport);
                dimension = renderingType == UnitRenderingType.Horizontal ? size.Width : size.Height;
                return dimension > 0f;

            default:
                return false;
        }
    }

    private static bool TryCompileDirectImageNode(
        SvgImage svgImage,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        string? compilationRootKey,
        bool createOwnCompilationRootBoundary,
        SvgCascadedStyleFeatureFlags ownFeatureFlags,
        SvgSceneCompileContext compileContext,
        out SvgSceneNode? node)
    {
        var elementAddressKey = compileContext.GetElementAddressKey(svgImage);
        var effectiveCompilationRootKey = createOwnCompilationRootBoundary
            ? elementAddressKey
            : compilationRootKey;

        node = new SvgSceneNode(
            SvgSceneNodeKind.Image,
            svgImage,
            elementAddressKey,
            GetElementTypeName(svgImage),
            effectiveCompilationRootKey,
            createOwnCompilationRootBoundary && !string.IsNullOrWhiteSpace(effectiveCompilationRootKey))
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsAntialias = PaintingService.IsAntialias(svgImage),
            IsRenderable = HasFeatures(svgImage, ignoreAttributes, compileContext) && MaskingService.CanDraw(svgImage, ignoreAttributes),
            HitTestTargetElement = svgImage,
            SupportsFillHitTest = true,
            Fill = null,
            Stroke = null
        };
        AssignRetainedResourceKeys(node, svgImage, compileContext);
        AssignRetainedVisualState(
            node,
            svgImage,
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MixBlendMode),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Isolation),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Cursor),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.EnableBackground));

        var mayHaveGeometryLengthCssDeclarations = svgImage.MayHaveGeometryLengthCssDeclarations();
        var widthUnit = SvgGeometryService.GetComputedUnit(
            svgImage,
            "width",
            svgImage.Width,
            mayHaveGeometryLengthCssDeclarations,
            out var widthAuto,
            out var widthAuthorSpecified);
        var heightUnit = SvgGeometryService.GetComputedUnit(
            svgImage,
            "height",
            svgImage.Height,
            mayHaveGeometryLengthCssDeclarations,
            out var heightAuto,
            out var heightAuthorSpecified);
        var hasExplicitWidth = widthAuthorSpecified && !widthAuto;
        var hasExplicitHeight = heightAuthorSpecified && !heightAuto;
        var width = widthUnit.ToDeviceValue(UnitRenderingType.Horizontal, svgImage, viewport);
        var height = heightUnit.ToDeviceValue(UnitRenderingType.Vertical, svgImage, viewport);
        var x = SvgGeometryService.GetComputedUnit(svgImage, "x", svgImage.Location.X, mayHaveGeometryLengthCssDeclarations).ToDeviceValue(UnitRenderingType.Horizontal, svgImage, viewport);
        var y = SvgGeometryService.GetComputedUnit(svgImage, "y", svgImage.Location.Y, mayHaveGeometryLengthCssDeclarations).ToDeviceValue(UnitRenderingType.Vertical, svgImage, viewport);

        var href = SvgService.GetEffectiveHrefString(svgImage, svgImage.Href);
        if (!node.IsRenderable || string.IsNullOrWhiteSpace(href))
        {
            node.IsRenderable = false;
            return true;
        }

        var uri = SvgService.GetImageDocumentUri(SvgService.GetImageUri(href!, svgImage));
        var references = CreateReferences(svgImage);
        if (references is { } && references.Contains(uri))
        {
            var placeholderRect = SKRect.Create(x, y, width, height);
            if (!TryUseBrokenImagePlaceholder(
                    node,
                    svgImage,
                    placeholderRect,
                    viewport,
                    parentTotalTransform,
                    assetLoader))
            {
                node.IsRenderable = false;
            }

            return true;
        }

        var image = SvgService.GetImage(href!, svgImage, assetLoader);
        if (image is not SKImage && image is not SvgDocument)
        {
            var placeholderRect = SKRect.Create(x, y, width, height);
            if (!TryUseBrokenImagePlaceholder(
                    node,
                    svgImage,
                    placeholderRect,
                    viewport,
                    parentTotalTransform,
                    assetLoader))
            {
                node.IsRenderable = false;
            }

            return true;
        }

        var srcRect = image switch
        {
            SKImage skImage => SKRect.Create(0f, 0f, skImage.Width, skImage.Height),
            SvgDocument svgDocument => CreateSourceRect(svgDocument, SKRect.Create(0f, 0f, width, height)),
            _ => SKRect.Empty
        };

        if (srcRect.IsEmpty)
        {
            var placeholderRect = SKRect.Create(x, y, width, height);
            if (!TryUseBrokenImagePlaceholder(
                    node,
                    svgImage,
                    placeholderRect,
                    viewport,
                    parentTotalTransform,
                    assetLoader))
            {
                node.IsRenderable = false;
            }

            return true;
        }

        ResolveImageAutoSize(srcRect, hasExplicitWidth, hasExplicitHeight, ref width, ref height);
        if (width <= 0f || height <= 0f)
        {
            node.IsRenderable = false;
            return true;
        }

        var destClip = SKRect.Create(x, y, width, height);
        var imageAspectRatio = GetEffectiveImageAspectRatio(svgImage, image);
        var destRect = TransformsService.CalculateRect(imageAspectRatio, srcRect, destClip);
        var usesReferencedSvgViewport =
            image is SvgDocument svgDocumentImage &&
            ShouldUseReferencedSvgViewport(svgDocumentImage, uri) &&
            imageAspectRatio.Align != SvgPreserveAspectRatio.none;
        var geometryBounds = usesReferencedSvgViewport ? destClip : destRect;
        node.GeometryBounds = geometryBounds;
        node.Transform = TransformsService.ToMatrix(svgImage.Transforms, svgImage, geometryBounds, viewport);
        node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
        node.TransformedBounds = node.TotalTransform.MapRect(geometryBounds);
        node.Clip = MaskingService.GetClipRect(svgImage.Clip, destClip) ?? destClip;

        switch (image)
        {
            case SKImage skImage:
                node.LocalModel = CreateDirectImageModel(skImage, srcRect, destRect, GetImageFilterQuality(svgImage));
                if (node.LocalModel is null)
                {
                    node.IsRenderable = false;
                }
                break;
            case SvgDocument svgDocument:
                if (compileContext.IsActive(svgDocument))
                {
                    if (!TryUseBrokenImagePlaceholder(
                            node,
                            svgImage,
                            destClip,
                            viewport,
                            parentTotalTransform,
                            assetLoader))
                    {
                        node.IsRenderable = false;
                    }

                    return true;
                }

                var fragmentNode = usesReferencedSvgViewport
                    ? CompileEmbeddedSvgDocumentImageSceneNode(
                        svgImage,
                        svgDocument,
                        destClip,
                        assetLoader,
                        ignoreAttributes,
                        node.TotalTransform,
                        node.CompilationRootKey,
                        compileContext)
                    : CompileEmbeddedImageSceneNode(
                        svgImage,
                        svgDocument,
                        srcRect,
                        destRect,
                        assetLoader,
                        ignoreAttributes,
                        node.TotalTransform,
                        node.CompilationRootKey,
                        compileContext);
                if (fragmentNode is null)
                {
                    node.IsRenderable = false;
                    return true;
                }

                AssignGeneratedHitTestTarget(fragmentNode, svgImage);
                node.AddChild(fragmentNode);
                break;
        }

        return true;
    }

    private static SvgSceneNode? CompileDirectSymbolReferenceNode(
        SvgSymbol svgSymbol,
        float x,
        float y,
        float width,
        float height,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        string? compilationRootKey,
        SvgSceneCompileContext compileContext)
    {
        if (!HasFeatures(svgSymbol, ignoreAttributes, compileContext) || !MaskingService.CanDraw(svgSymbol, ignoreAttributes))
        {
            return null;
        }

        var node = new SvgSceneNode(
            SvgSceneNodeKind.Fragment,
            svgSymbol,
            compileContext.GetElementAddressKey(svgSymbol),
            GetElementTypeName(svgSymbol),
            compilationRootKey,
            isCompilationRootBoundary: false)
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsAntialias = PaintingService.IsAntialias(svgSymbol),
            IsRenderable = true,
            HitTestTargetElement = null,
            Fill = null,
            Stroke = null
        };
        AssignRetainedResourceKeys(node, svgSymbol, compileContext);
        var ownFeatureFlags = svgSymbol.GetOwnCascadedStyleFeatureFlags(GetRequestedCascadedStyleFeatureFlags(svgSymbol));
        AssignRetainedVisualState(
            node,
            svgSymbol,
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MixBlendMode),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Isolation),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Cursor),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.EnableBackground));

        var transform = TransformsService.ToMatrix(svgSymbol.Transforms);
        var viewBoxTransform = TransformsService.ToMatrix(svgSymbol.ViewBox, svgSymbol.AspectRatio, x, y, width, height);
        var symbolViewport = SKRect.Create(x, y, width, height);
        viewBoxTransform = ApplySymbolReferencePoint(svgSymbol, viewBoxTransform, x, y, viewport, ref symbolViewport);
        transform = transform.PreConcat(viewBoxTransform);
        node.Transform = transform;
        node.TotalTransform = parentTotalTransform.PreConcat(transform);

        var svgOverflow = SvgOverflow.Hidden;
        if (svgSymbol.TryGetAttribute("overflow", out string overflowString) &&
            new SvgOverflowConverter().ConvertFromString(overflowString) is SvgOverflow parsedOverflow)
        {
            svgOverflow = parsedOverflow;
        }

        if (svgOverflow is not SvgOverflow.Auto and not SvgOverflow.Visible and not SvgOverflow.Inherit)
        {
            node.Overflow = symbolViewport;
        }

        var childViewport = GetSymbolChildViewport(svgSymbol, width, height);
        for (var i = 0; i < svgSymbol.Children.Count; i++)
        {
            var childElement = svgSymbol.Children[i];
            _ = compileContext.GetChildElementAddressKey(svgSymbol, i);
            if (CompileElementNode(
                    childElement,
                    childViewport,
                    node.TotalTransform,
                    assetLoader,
                    ignoreAttributes,
                    compilationRootKey,
                    createOwnCompilationRootBoundary: false,
                    compileContext) is { } childNode)
            {
                node.AddChild(childNode, svgSymbol.Children.Count);
            }
        }

        var bounds = CalculateDirectStructuralBounds(node);
        var resolvedTransform = TransformsService.ToMatrix(svgSymbol.Transforms, svgSymbol, bounds, symbolViewport);
        var resolvedViewBoxTransform = TransformsService.ToMatrix(svgSymbol.ViewBox, svgSymbol.AspectRatio, x, y, width, height);
        var resolvedSymbolViewport = symbolViewport;
        resolvedViewBoxTransform = ApplySymbolReferencePoint(svgSymbol, resolvedViewBoxTransform, x, y, viewport, ref resolvedSymbolViewport);
        FinalizeDirectStructuralBounds(
            node,
            parentTotalTransform,
            bounds,
            resolvedTransform.PreConcat(resolvedViewBoxTransform));
        return node;
    }

    private static SKRect GetSymbolChildViewport(SvgSymbol svgSymbol, float width, float height)
    {
        if (svgSymbol.ViewBox != SvgViewBox.Empty &&
            svgSymbol.ViewBox.Width > 0f &&
            svgSymbol.ViewBox.Height > 0f)
        {
            return SKRect.Create(
                svgSymbol.ViewBox.MinX,
                svgSymbol.ViewBox.MinY,
                svgSymbol.ViewBox.Width,
                svgSymbol.ViewBox.Height);
        }

        return width > 0f && height > 0f
            ? SKRect.Create(0f, 0f, width, height)
            : SKRect.Empty;
    }

    private static SKMatrix ApplySymbolReferencePoint(
        SvgSymbol svgSymbol,
        SKMatrix viewBoxTransform,
        float x,
        float y,
        SKRect viewport,
        ref SKRect symbolViewport)
    {
        var hasRefX = SvgService.TryGetAttribute(svgSymbol, "refX", out _);
        var hasRefY = SvgService.TryGetAttribute(svgSymbol, "refY", out _);
        if (!hasRefX && !hasRefY)
        {
            return viewBoxTransform;
        }

        var deltaX = 0f;
        var deltaY = 0f;
        if (hasRefX)
        {
            var refX = svgSymbol.RefX.ToDeviceValue(UnitRenderingType.Horizontal, svgSymbol, viewport);
            var mappedReferencePoint = viewBoxTransform.MapPoint(new SKPoint(refX, 0f));
            deltaX = x - mappedReferencePoint.X;
        }

        if (hasRefY)
        {
            var refY = svgSymbol.RefY.ToDeviceValue(UnitRenderingType.Vertical, svgSymbol, viewport);
            var mappedReferencePoint = viewBoxTransform.MapPoint(new SKPoint(0f, refY));
            deltaY = y - mappedReferencePoint.Y;
        }

        if (Math.Abs(deltaX) <= float.Epsilon && Math.Abs(deltaY) <= float.Epsilon)
        {
            return viewBoxTransform;
        }

        symbolViewport = SKRect.Create(symbolViewport.Left + deltaX, symbolViewport.Top + deltaY, symbolViewport.Width, symbolViewport.Height);
        return SKMatrix.CreateTranslation(deltaX, deltaY).PreConcat(viewBoxTransform);
    }

    private static SvgSceneNode? CompileEmbeddedImageSceneNode(
        SvgImage svgImage,
        SvgDocument imageDocument,
        SKRect srcRect,
        SKRect destRect,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SKMatrix parentTotalTransform,
        string? compilationRootKey,
        SvgSceneCompileContext compileContext)
    {
        if (!TryCompile(imageDocument, srcRect, assetLoader, ignoreAttributes, compileContext, out var imageSceneDocument) ||
            imageSceneDocument is null)
        {
            return null;
        }

        var imagePicture = SvgSceneRenderer.Render(imageSceneDocument);
        if (imagePicture is null)
        {
            return null;
        }

        var fragmentTransform = SKMatrix.CreateTranslation(destRect.Left, destRect.Top)
            .PreConcat(SKMatrix.CreateScale(destRect.Width / srcRect.Width, destRect.Height / srcRect.Height));
        var totalTransform = parentTotalTransform.PreConcat(fragmentTransform);

        var node = new SvgSceneNode(
            SvgSceneNodeKind.Fragment,
            element: null,
            elementAddressKey: null,
            elementTypeName: GetElementTypeName(svgImage),
            compilationRootKey,
            isCompilationRootBoundary: false)
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsAntialias = PaintingService.IsAntialias(svgImage),
            IsRenderable = true,
            HitTestTargetElement = null,
            LocalModel = imagePicture,
            GeometryBounds = srcRect,
            TransformedBounds = totalTransform.MapRect(srcRect),
            Transform = fragmentTransform,
            TotalTransform = totalTransform
        };
        return node;
    }

    private static SvgSceneNode? CompileEmbeddedSvgDocumentImageSceneNode(
        SvgImage svgImage,
        SvgDocument imageDocument,
        SKRect destClip,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SKMatrix parentTotalTransform,
        string? compilationRootKey,
        SvgSceneCompileContext compileContext)
    {
        var nestedViewport = SKRect.Create(0f, 0f, destClip.Width, destClip.Height);
        if (!TryCompile(imageDocument, nestedViewport, assetLoader, ignoreAttributes, compileContext, out var imageSceneDocument) ||
            imageSceneDocument is null)
        {
            return null;
        }

        var imagePicture = SvgSceneRenderer.Render(imageSceneDocument);
        if (imagePicture is null)
        {
            return null;
        }

        var fragmentTransform = SKMatrix.CreateTranslation(destClip.Left, destClip.Top);
        var totalTransform = parentTotalTransform.PreConcat(fragmentTransform);

        var node = new SvgSceneNode(
            SvgSceneNodeKind.Fragment,
            element: null,
            elementAddressKey: null,
            elementTypeName: GetElementTypeName(svgImage),
            compilationRootKey,
            isCompilationRootBoundary: false)
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsAntialias = PaintingService.IsAntialias(svgImage),
            IsRenderable = true,
            HitTestTargetElement = null,
            LocalModel = imagePicture,
            GeometryBounds = nestedViewport,
            TransformedBounds = totalTransform.MapRect(nestedViewport),
            Transform = fragmentTransform,
            TotalTransform = totalTransform
        };

        return node;
    }

    private static bool ShouldUseReferencedSvgViewport(SvgDocument imageDocument, Uri imageUri)
    {
        if (imageUri.Scheme.Equals("data", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        return HasImplicitDocumentSize(imageDocument);
    }

    private static bool HasImplicitDocumentSize(SvgDocument imageDocument)
    {
        return imageDocument.Width.Type == SvgUnitType.Percentage &&
               imageDocument.Height.Type == SvgUnitType.Percentage &&
               Math.Abs(imageDocument.Width.Value - 100f) <= float.Epsilon &&
               Math.Abs(imageDocument.Height.Value - 100f) <= float.Epsilon;
    }

    /// <summary>
    /// SVG 1.1 §7.8: when an image's <c>preserveAspectRatio</c> starts with <c>defer</c> and the image
    /// references SVG content, the referenced root's own <c>preserveAspectRatio</c> is used instead;
    /// for raster images <c>defer</c> is ignored.
    /// </summary>
    internal static SvgAspectRatio GetEffectiveImageAspectRatio(SvgImage svgImage, object? image)
        => svgImage.AspectRatio is { Defer: true } && image is SvgDocument referenced && referenced.AspectRatio is not null
            ? referenced.AspectRatio
            : svgImage.AspectRatio;

}

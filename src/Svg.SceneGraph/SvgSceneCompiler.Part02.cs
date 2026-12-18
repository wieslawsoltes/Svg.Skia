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

    internal static string GetElementTypeName(SvgElement element)
    {
        return element switch
        {
            SvgDocument => nameof(SvgDocument),
            SvgFragment => nameof(SvgFragment),
            SvgGroup => nameof(SvgGroup),
            SvgAnchor => nameof(SvgAnchor),
            SvgSwitch => nameof(SvgSwitch),
            SvgUse => nameof(SvgUse),
            SvgSymbol => nameof(SvgSymbol),
            SvgImage => nameof(SvgImage),
            SvgForeignObject => nameof(SvgForeignObject),
            SvgClipPath => nameof(SvgClipPath),
            SvgMask => nameof(SvgMask),
            SvgMarker => nameof(SvgMarker),
            SvgDefinitionList => nameof(SvgDefinitionList),
            SvgDescription => nameof(SvgDescription),
            SvgTitle => nameof(SvgTitle),
            SvgUnknownElement => nameof(SvgUnknownElement),
            SvgAltGlyph => nameof(SvgAltGlyph),
            SvgTextPath => nameof(SvgTextPath),
            SvgTextRef => nameof(SvgTextRef),
            SvgTextSpan => nameof(SvgTextSpan),
            SvgText => nameof(SvgText),
            SvgRectangle => nameof(SvgRectangle),
            SvgPath => nameof(SvgPath),
            SvgCircle => nameof(SvgCircle),
            SvgEllipse => nameof(SvgEllipse),
            SvgLine => nameof(SvgLine),
            SvgPolyline => nameof(SvgPolyline),
            SvgPolygon => nameof(SvgPolygon),
            SvgLinearGradientServer => nameof(SvgLinearGradientServer),
            SvgRadialGradientServer => nameof(SvgRadialGradientServer),
            SvgPatternServer => nameof(SvgPatternServer),
            SvgGradientStop => nameof(SvgGradientStop),
            Svg.FilterEffects.SvgFilter => nameof(Svg.FilterEffects.SvgFilter),
            Svg.FilterEffects.SvgImage => nameof(Svg.FilterEffects.SvgImage),
            _ => element.GetType().Name
        };
    }

    private static SvgSceneNode? CompileElementNode(
        SvgElement element,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        string? compilationRootKey,
        bool createOwnCompilationRootBoundary,
        SvgSceneCompileContext compileContext)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene compilation");
        SvgSceneNode? node = null;
        var requestedFeatureFlags = SvgCascadedStyleFeatureFlags.None;
        var ownFeatureFlags = SvgCascadedStyleFeatureFlags.None;
        if (compileContext.ActiveDocumentCascadedStyleFeatureFlags != SvgCascadedStyleFeatureFlags.None)
        {
            requestedFeatureFlags = GetRequestedCascadedStyleFeatureFlags(element);
            requestedFeatureFlags = FilterRequestedCascadedStyleFeatureFlags(compileContext, requestedFeatureFlags);
            if (requestedFeatureFlags != SvgCascadedStyleFeatureFlags.None)
            {
                ownFeatureFlags = element.GetOwnCascadedStyleFeatureFlags(requestedFeatureFlags);
            }
        }

        using var markerReferenceScope = HasFeatureFlag(requestedFeatureFlags, SvgCascadedStyleFeatureFlags.MarkerReference)
            ? compileContext.PushMarkerReferenceDeclarationScope(ownFeatureFlags)
            : default;

        if (TryCompileDirectElementNode(
                element,
                viewport,
                parentTotalTransform,
                assetLoader,
                ignoreAttributes,
                compilationRootKey,
                createOwnCompilationRootBoundary,
                ownFeatureFlags,
                compileContext,
                out var directNode))
        {
            node = directNode;
        }
        else if (TryCompileDirectStructuralNode(
                     element,
                     viewport,
                     parentTotalTransform,
                     ignoreAttributes,
                     compilationRootKey,
                     createOwnCompilationRootBoundary,
                     ownFeatureFlags,
                     compileContext,
                     out var structuralNode))
        {
            node = structuralNode;
        }
        else if (TryCompileDirectNonRenderingNode(
                     element,
                     parentTotalTransform,
                     compilationRootKey,
                     createOwnCompilationRootBoundary,
                     ownFeatureFlags,
                     compileContext,
                     out var nonRenderingNode))
        {
            node = nonRenderingNode;
        }
        else
        {
            return null;
        }

        if (node is null)
        {
            return null;
        }

        if (ShouldCompileDomChildren(element))
        {
            var childViewport = element is SvgFragment
                ? GetChildViewport(element, viewport, compileContext)
                : viewport;
            for (var i = 0; i < element.Children.Count; i++)
            {
                var childElement = element.Children[i];
                _ = compileContext.GetChildElementAddressKey(element, i);
                if (CompileElementNode(
                        childElement,
                        childViewport,
                        node.TotalTransform.IsIdentity ? parentTotalTransform : node.TotalTransform,
                        assetLoader,
                        ignoreAttributes,
                        compilationRootKey: null,
                        createOwnCompilationRootBoundary: true,
                        compileContext) is { } childNode)
                {
                    node.AddChild(childNode, element.Children.Count);
                }
            }
        }
        else if (node.CompilationStrategy == SvgSceneCompilationStrategy.DirectRetained &&
                 element is SvgSwitch svgSwitch &&
                 TryGetActiveSwitchChild(svgSwitch, out var activeSwitchChild) &&
                 activeSwitchChild is not null &&
                 CompileElementNode(
                     activeSwitchChild,
                     viewport,
                     node.TotalTransform.IsIdentity ? parentTotalTransform : node.TotalTransform,
                     assetLoader,
                     ignoreAttributes,
                     node.CompilationRootKey,
                     createOwnCompilationRootBoundary: false,
                     compileContext) is { } directSwitchChildNode)
        {
            node.AddChild(directSwitchChildNode);
        }

        if (node.CompilationStrategy == SvgSceneCompilationStrategy.DirectRetained)
        {
            FinalizeDirectStructuralNode(node, element, viewport, parentTotalTransform, ignoreAttributes);
        }

        return node;
    }

    private static bool TryCompileDirectNonRenderingNode(
        SvgElement element,
        SKMatrix parentTotalTransform,
        string? compilationRootKey,
        bool createOwnCompilationRootBoundary,
        SvgCascadedStyleFeatureFlags ownFeatureFlags,
        SvgSceneCompileContext compileContext,
        out SvgSceneNode? node)
    {
        node = null;

        var isForeignObject = element is SvgForeignObject;
        var isSymbol = element is SvgSymbol;
        var isNonRenderingElement = element is not SvgVisualElement &&
                                    element is not SvgDocument &&
                                    element is not SvgFragment &&
                                    element is not SvgGroup &&
                                    element is not SvgAnchor &&
                                    element is not SvgSwitch;
        if (!isForeignObject && !isSymbol && !isNonRenderingElement)
        {
            return false;
        }

        var elementAddressKey = compileContext.GetElementAddressKey(element);
        var effectiveCompilationRootKey = createOwnCompilationRootBoundary
            ? elementAddressKey
            : compilationRootKey;
        var kind = element switch
        {
            SvgMask => SvgSceneNodeKind.Mask,
            SvgSymbol => SvgSceneNodeKind.Fragment,
            SvgMarker => SvgSceneNodeKind.Marker,
            _ => SvgSceneNodeKind.Container
        };
        var transform = element is SvgVisualElement visualElement
            ? TransformsService.ToMatrix(visualElement.Transforms)
            : SKMatrix.Identity;

        node = new SvgSceneNode(
            kind,
            element,
            elementAddressKey,
            GetElementTypeName(element),
            effectiveCompilationRootKey,
            createOwnCompilationRootBoundary && !string.IsNullOrWhiteSpace(effectiveCompilationRootKey))
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsRenderable = false,
            IsAntialias = element is SvgVisualElement visual ? PaintingService.IsAntialias(visual) : true,
            Transform = transform,
            TotalTransform = parentTotalTransform.PreConcat(transform),
            HitTestTargetElement = null
        };
        AssignRetainedVisualState(
            node,
            element,
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MixBlendMode),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Isolation),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Cursor),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.EnableBackground));
        AssignRetainedResourceKeys(node, element, compileContext);

        return true;
    }

    private static bool TryCompileDirectStructuralNode(
        SvgElement element,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        DrawAttributes ignoreAttributes,
        string? compilationRootKey,
        bool createOwnCompilationRootBoundary,
        SvgCascadedStyleFeatureFlags ownFeatureFlags,
        SvgSceneCompileContext compileContext,
        out SvgSceneNode? node)
    {
        node = null;

        switch (element)
        {
            case SvgDocument svgDocument:
                {
                    if (!HasFeatures(svgDocument, ignoreAttributes, compileContext))
                    {
                        node = CreateDirectStructuralNode(
                            svgDocument,
                            compilationRootKey,
                            createOwnCompilationRootBoundary,
                            ownFeatureFlags,
                            compileContext,
                            PaintingService.IsAntialias(svgDocument),
                            isRenderable: false,
                            suppressSubtreeRendering: true,
                            SKMatrix.Identity,
                            parentTotalTransform);
                        return true;
                    }

                    var fragmentViewport = GetFragmentViewport(svgDocument, viewport, compileContext, out var x, out var y, out var size);
                    var transform = TransformsService.ToMatrix(svgDocument.Transforms);
                    var viewBoxTransform = TransformsService.ToMatrix(svgDocument.ViewBox, svgDocument.AspectRatio, x, y, size.Width, size.Height);
                    transform = transform.PreConcat(viewBoxTransform);

                    node = CreateDirectStructuralNode(
                        svgDocument,
                        compilationRootKey,
                        createOwnCompilationRootBoundary,
                        ownFeatureFlags,
                        compileContext,
                        PaintingService.IsAntialias(svgDocument),
                        isRenderable: true,
                        suppressSubtreeRendering: false,
                        transform,
                        parentTotalTransform);
                    node.GeometryBounds = fragmentViewport;

                    switch (svgDocument.Overflow)
                    {
                        case SvgOverflow.Auto:
                        case SvgOverflow.Visible:
                        case SvgOverflow.Inherit:
                            break;
                        default:
                            node.Overflow = size.IsEmpty
                                ? SKRect.Create(
                                    x,
                                    y,
                                    Math.Abs(fragmentViewport.Left) + fragmentViewport.Width,
                                    Math.Abs(fragmentViewport.Top) + fragmentViewport.Height)
                                : SKRect.Create(x, y, size.Width, size.Height);
                            break;
                    }

                    return true;
                }
            case SvgAnchor svgAnchor:
                {
                    node = CreateDirectStructuralNode(
                        svgAnchor,
                        compilationRootKey,
                        createOwnCompilationRootBoundary,
                        ownFeatureFlags,
                        compileContext,
                        PaintingService.IsAntialias(svgAnchor),
                        isRenderable: true,
                        suppressSubtreeRendering: false,
                        TransformsService.ToMatrix(svgAnchor.Transforms),
                        parentTotalTransform);
                    return true;
                }
            case SvgGroup svgGroup:
                {
                    var hasFeatures = HasFeatures(svgGroup, ignoreAttributes, compileContext);
                    var isVisible = MaskingService.IsVisible(svgGroup, ignoreAttributes);
                    var isDisplayRendered = MaskingService.IsDisplayRendered(svgGroup, ignoreAttributes);
                    node = CreateDirectStructuralNode(
                        svgGroup,
                        compilationRootKey,
                        createOwnCompilationRootBoundary,
                        ownFeatureFlags,
                        compileContext,
                        PaintingService.IsAntialias(svgGroup),
                        hasFeatures && isVisible && isDisplayRendered,
                        suppressSubtreeRendering: !hasFeatures || !isDisplayRendered,
                        TransformsService.ToMatrix(svgGroup.Transforms),
                        parentTotalTransform);
                    return true;
                }
            case SvgSwitch svgSwitch:
                {
                    var hasFeatures = HasFeatures(svgSwitch, ignoreAttributes, compileContext);
                    var isVisible = MaskingService.IsVisible(svgSwitch, ignoreAttributes);
                    var isDisplayRendered = MaskingService.IsDisplayRendered(svgSwitch, ignoreAttributes);
                    node = CreateDirectStructuralNode(
                        svgSwitch,
                        compilationRootKey,
                        createOwnCompilationRootBoundary,
                        ownFeatureFlags,
                        compileContext,
                        PaintingService.IsAntialias(svgSwitch),
                        hasFeatures && isVisible && isDisplayRendered,
                        suppressSubtreeRendering: !hasFeatures || !isDisplayRendered,
                        TransformsService.ToMatrix(svgSwitch.Transforms),
                        parentTotalTransform);
                    return true;
                }
            case SvgFragment svgFragment when element is not SvgDocument:
                {
                    if (!HasFeatures(svgFragment, ignoreAttributes, compileContext))
                    {
                        node = CreateDirectStructuralNode(
                            svgFragment,
                            compilationRootKey,
                            createOwnCompilationRootBoundary,
                            ownFeatureFlags,
                            compileContext,
                            PaintingService.IsAntialias(svgFragment),
                            isRenderable: false,
                            suppressSubtreeRendering: true,
                            SKMatrix.Identity,
                            parentTotalTransform);
                        return true;
                    }

                    var fragmentViewport = GetFragmentViewport(svgFragment, viewport, compileContext, out var x, out var y, out var size);
                    var transform = TransformsService.ToMatrix(svgFragment.Transforms);
                    var viewBoxTransform = TransformsService.ToMatrix(svgFragment.ViewBox, svgFragment.AspectRatio, x, y, size.Width, size.Height);
                    transform = transform.PreConcat(viewBoxTransform);

                    node = CreateDirectStructuralNode(
                        svgFragment,
                        compilationRootKey,
                        createOwnCompilationRootBoundary,
                        ownFeatureFlags,
                        compileContext,
                        PaintingService.IsAntialias(svgFragment),
                        isRenderable: true,
                        suppressSubtreeRendering: false,
                        transform,
                        parentTotalTransform);
                    node.GeometryBounds = fragmentViewport;

                    switch (svgFragment.Overflow)
                    {
                        case SvgOverflow.Auto:
                        case SvgOverflow.Visible:
                        case SvgOverflow.Inherit:
                            break;
                        default:
                            node.Overflow = size.IsEmpty
                                ? SKRect.Create(
                                    x,
                                    y,
                                    Math.Abs(fragmentViewport.Left) + fragmentViewport.Width,
                                    Math.Abs(fragmentViewport.Top) + fragmentViewport.Height)
                                : SKRect.Create(x, y, size.Width, size.Height);
                            break;
                    }

                    return true;
                }
            default:
                return false;
        }
    }

    private static SvgSceneNode CreateDirectStructuralNode(
        SvgElement element,
        string? compilationRootKey,
        bool createOwnCompilationRootBoundary,
        SvgCascadedStyleFeatureFlags ownFeatureFlags,
        SvgSceneCompileContext compileContext,
        bool isAntialias,
        bool isRenderable,
        bool suppressSubtreeRendering,
        SKMatrix transform,
        SKMatrix parentTotalTransform)
    {
        var elementAddressKey = compileContext.GetElementAddressKey(element);
        var effectiveCompilationRootKey = createOwnCompilationRootBoundary
            ? elementAddressKey
            : compilationRootKey;

        var node = new SvgSceneNode(
            SvgSceneNodeKindExtensions.FromElement(element),
            element,
            elementAddressKey,
            GetElementTypeName(element),
            effectiveCompilationRootKey,
            createOwnCompilationRootBoundary && !string.IsNullOrWhiteSpace(effectiveCompilationRootKey))
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsAntialias = isAntialias,
            IsRenderable = isRenderable,
            SuppressSubtreeRendering = suppressSubtreeRendering,
            HitTestTargetElement = null,
            Transform = transform,
            TotalTransform = parentTotalTransform.PreConcat(transform)
        };

        AssignRetainedVisualState(
            node,
            element,
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MixBlendMode),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Isolation),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Cursor),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.EnableBackground));
        AssignRetainedResourceKeys(node, element, compileContext);
        return node;
    }

    private static void FinalizeDirectStructuralNode(
        SvgSceneNode node,
        SvgElement element,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        DrawAttributes ignoreAttributes)
    {
        switch (element)
        {
            case SvgDocument svgDocument:
                FinalizeDirectFragmentNode(node, svgDocument, viewport, parentTotalTransform, ignoreAttributes);
                break;
            case SvgGroup svgGroup:
                FinalizeDirectGroupNode(node, svgGroup, viewport, parentTotalTransform, ignoreAttributes);
                break;
            case SvgAnchor svgAnchor:
                FinalizeDirectAnchorNode(node, svgAnchor, viewport, parentTotalTransform, ignoreAttributes);
                break;
            case SvgSwitch svgSwitch:
                FinalizeDirectSwitchNode(node, svgSwitch, viewport, parentTotalTransform, ignoreAttributes);
                break;
            case SvgForeignObject svgForeignObject:
                FinalizeDirectForeignObjectNode(node, svgForeignObject, viewport, parentTotalTransform);
                break;
            case SvgFragment svgFragment when element is not SvgDocument:
                FinalizeDirectFragmentNode(node, svgFragment, viewport, parentTotalTransform, ignoreAttributes);
                break;
        }
    }

    private static void FinalizeDirectGroupNode(
        SvgSceneNode node,
        SvgGroup svgGroup,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        DrawAttributes ignoreAttributes)
    {
        var bounds = CalculateDirectStructuralBounds(node);
        FinalizeDirectStructuralBounds(
            node,
            parentTotalTransform,
            bounds,
            TransformsService.ApplyTransformOrigin(svgGroup, bounds, viewport, node.Transform));
    }

    private static void FinalizeDirectAnchorNode(
        SvgSceneNode node,
        SvgAnchor svgAnchor,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        DrawAttributes ignoreAttributes)
    {
        var bounds = CalculateDirectStructuralBounds(node);
        FinalizeDirectStructuralBounds(
            node,
            parentTotalTransform,
            bounds,
            TransformsService.ApplyTransformOrigin(svgAnchor, bounds, viewport, node.Transform));
        node.ClipPath = null;
        node.MaskPaint = null;
        node.MaskDstIn = null;
        node.Filter = null;
        node.FilterClip = null;
        node.FilterUsesGlobalLayer = false;
        node.FilterGlobalClip = null;
    }

    private static void FinalizeDirectSwitchNode(
        SvgSceneNode node,
        SvgSwitch svgSwitch,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        DrawAttributes ignoreAttributes)
    {
        var bounds = CalculateDirectStructuralBounds(node);
        FinalizeDirectStructuralBounds(
            node,
            parentTotalTransform,
            bounds,
            TransformsService.ApplyTransformOrigin(svgSwitch, bounds, viewport, node.Transform));
        node.ClipPath = null;
        node.MaskPaint = null;
        node.MaskDstIn = null;
        node.Filter = null;
        node.FilterClip = null;
        node.FilterUsesGlobalLayer = false;
        node.FilterGlobalClip = null;
    }

    private static void FinalizeDirectFragmentNode(
        SvgSceneNode node,
        SvgFragment svgFragment,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        DrawAttributes ignoreAttributes)
    {
        var fragmentViewport = node.GeometryBounds;
        var bounds = CalculateDirectStructuralBounds(node);
        var transform = TransformsService.ToMatrix(svgFragment.Transforms, svgFragment, bounds, viewport);
        var viewBoxTransform = TransformsService.ToMatrix(
            svgFragment.ViewBox,
            svgFragment.AspectRatio,
            fragmentViewport.Left,
            fragmentViewport.Top,
            fragmentViewport.Width,
            fragmentViewport.Height);
        FinalizeDirectStructuralBounds(
            node,
            parentTotalTransform,
            bounds,
            transform.PreConcat(viewBoxTransform));
    }

    private static void FinalizeDirectForeignObjectNode(
        SvgSceneNode node,
        SvgForeignObject svgForeignObject,
        SKRect viewport,
        SKMatrix parentTotalTransform)
    {
        if (!TryGetForeignObjectBounds(svgForeignObject, viewport, out var bounds))
        {
            FinalizeDirectStructuralBounds(node, parentTotalTransform);
            return;
        }

        node.GeometryBounds = bounds;
        node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
        node.TransformedBounds = node.TotalTransform.MapRect(bounds);
    }
}

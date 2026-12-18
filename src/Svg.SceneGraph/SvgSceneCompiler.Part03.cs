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

    private static bool TryGetForeignObjectBounds(SvgForeignObject svgForeignObject, SKRect viewport, out SKRect bounds)
    {
        bounds = default;

        var x = TryGetForeignObjectUnit(svgForeignObject, "x", out var xUnit)
            ? xUnit.ToDeviceValue(UnitRenderingType.Horizontal, svgForeignObject, viewport)
            : 0f;
        var y = TryGetForeignObjectUnit(svgForeignObject, "y", out var yUnit)
            ? yUnit.ToDeviceValue(UnitRenderingType.Vertical, svgForeignObject, viewport)
            : 0f;

        if (!TryGetForeignObjectUnit(svgForeignObject, "width", out var widthUnit)
            || !TryGetForeignObjectUnit(svgForeignObject, "height", out var heightUnit))
        {
            return false;
        }

        var width = widthUnit.ToDeviceValue(UnitRenderingType.Horizontal, svgForeignObject, viewport);
        var height = heightUnit.ToDeviceValue(UnitRenderingType.Vertical, svgForeignObject, viewport);
        if (width <= 0f || height <= 0f)
        {
            return false;
        }

        bounds = SKRect.Create(x, y, width, height);
        return true;
    }

    private static bool TryGetForeignObjectUnit(SvgForeignObject svgForeignObject, string attributeName, out SvgUnit unit)
    {
        unit = default;
        if (!svgForeignObject.TryGetAttribute(attributeName, out var value) || string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        try
        {
            unit = SvgUnitConverter.Parse(value.AsSpan().Trim());
            return !unit.IsEmpty && !unit.IsNone;
        }
        catch (FormatException)
        {
            return false;
        }
    }

    private static void FinalizeDirectStructuralBounds(
        SvgSceneNode node,
        SKMatrix parentTotalTransform)
    {
        FinalizeDirectStructuralBounds(
            node,
            parentTotalTransform,
            CalculateDirectStructuralBounds(node),
            node.Transform);
    }

    private static SKRect CalculateDirectStructuralBounds(SvgSceneNode node)
    {
        var bounds = node.GeometryBounds;
        for (var i = 0; i < node.Children.Count; i++)
        {
            var child = node.Children[i];
            if (child.IsDisplayNone)
            {
                continue;
            }

            var childBounds = child.GeometryBounds;
            if (childBounds.IsEmpty)
            {
                continue;
            }

            if (!child.Transform.IsIdentity)
            {
                childBounds = child.Transform.MapRect(childBounds);
            }

            bounds = bounds.IsEmpty
                ? childBounds
                : SKRect.Union(bounds, childBounds);
        }

        return bounds;
    }

    private static void FinalizeDirectStructuralBounds(
        SvgSceneNode node,
        SKMatrix parentTotalTransform,
        SKRect bounds,
        SKMatrix transform)
    {
        var previousTotalTransform = node.TotalTransform;
        node.GeometryBounds = bounds;
        node.Transform = transform;

        node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
        node.TransformedBounds = node.TotalTransform.MapRect(node.GeometryBounds);

        if (node.TotalTransform != previousTotalTransform)
        {
            RefreshChildTotalTransforms(node);
        }
    }

    private static void RefreshChildTotalTransforms(SvgSceneNode node)
    {
        for (var i = 0; i < node.Children.Count; i++)
        {
            RefreshNodeTotalTransforms(node.Children[i], node.TotalTransform);
        }

        if (node.MaskNode is { } maskNode)
        {
            RefreshNodeTotalTransforms(maskNode, node.TotalTransform);
        }
    }

    private static void RefreshNodeTotalTransforms(
        SvgSceneNode node,
        SKMatrix parentTotalTransform)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene traversal");
        node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
        node.TransformedBounds = node.TotalTransform.MapRect(node.GeometryBounds);

        for (var i = 0; i < node.Children.Count; i++)
        {
            RefreshNodeTotalTransforms(node.Children[i], node.TotalTransform);
        }

        if (node.MaskNode is { } maskNode)
        {
            RefreshNodeTotalTransforms(maskNode, node.TotalTransform);
        }
    }

    private static SKRect GetFragmentViewport(
        SvgFragment svgFragment,
        SKRect viewport,
        SvgSceneCompileContext compileContext,
        out float x,
        out float y,
        out SKSize size)
    {
        var svgFragmentParent = svgFragment.Parent;

        x = svgFragmentParent is null ? 0f : svgFragment.X.ToDeviceValue(UnitRenderingType.Horizontal, svgFragment, viewport);
        y = svgFragmentParent is null ? 0f : svgFragment.Y.ToDeviceValue(UnitRenderingType.Vertical, svgFragment, viewport);
        size = compileContext.TryGetFragmentViewportSizeOverride(svgFragment, out var viewportSizeOverride)
            ? viewportSizeOverride
            : SvgService.GetDimensions(svgFragment, viewport);

        if (size.Width > 0f && size.Height > 0f)
        {
            return SKRect.Create(x, y, size.Width, size.Height);
        }

        return viewport.IsEmpty ? SKRect.Empty : viewport;
    }

    private static SKRect GetChildViewport(
        SvgElement element,
        SKRect viewport,
        SvgSceneCompileContext compileContext)
    {
        if (element is not SvgFragment svgFragment)
        {
            return viewport;
        }

        if (svgFragment.ViewBox != SvgViewBox.Empty &&
            svgFragment.ViewBox.Width > 0f &&
            svgFragment.ViewBox.Height > 0f)
        {
            return SKRect.Create(
                svgFragment.ViewBox.MinX,
                svgFragment.ViewBox.MinY,
                svgFragment.ViewBox.Width,
                svgFragment.ViewBox.Height);
        }

        var size = compileContext.TryGetFragmentViewportSizeOverride(svgFragment, out var viewportSizeOverride)
            ? viewportSizeOverride
            : SvgService.GetDimensions(svgFragment, viewport);
        return size.Width > 0f && size.Height > 0f
            ? SKRect.Create(0f, 0f, size.Width, size.Height)
            : viewport;
    }

    private static bool TryCompileDirectElementNode(
        SvgElement element,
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
        node = null;

        if (element is SvgUse svgUse)
        {
            return TryCompileDirectUseNode(
                svgUse,
                viewport,
                parentTotalTransform,
                assetLoader,
                ignoreAttributes,
                compilationRootKey,
                createOwnCompilationRootBoundary,
                ownFeatureFlags,
                compileContext,
                out node);
        }

        if (element is SvgImage svgImage)
        {
            return TryCompileDirectImageNode(
                svgImage,
                viewport,
                parentTotalTransform,
                assetLoader,
                ignoreAttributes,
                compilationRootKey,
                createOwnCompilationRootBoundary,
                ownFeatureFlags,
                compileContext,
                out node);
        }

        if (element is SvgTextBase svgTextBase)
        {
            var textElementAddressKey = compileContext.GetElementAddressKey(element);
            var textCompilationRootKey = createOwnCompilationRootBoundary
                ? textElementAddressKey
                : compilationRootKey;

            return SvgSceneTextCompiler.TryCompile(
                svgTextBase,
                viewport,
                parentTotalTransform,
                assetLoader,
                references: null,
                ignoreAttributes,
                textElementAddressKey,
                textCompilationRootKey,
                createOwnCompilationRootBoundary && !string.IsNullOrWhiteSpace(textCompilationRootKey),
                compileContext.GetElementAddressKey,
                HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MixBlendMode),
                HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Isolation),
                HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Cursor),
                HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.EnableBackground),
                compileContext.ContextPaint,
                out node);
        }

        if (!TryGetDirectVisualElement(element, out var visualElement) ||
            visualElement is null)
        {
            return false;
        }

        _ = TryGetDirectVisualPath(element, viewport, out var path);

        var elementAddressKey = compileContext.GetElementAddressKey(element);
        var effectiveCompilationRootKey = createOwnCompilationRootBoundary
            ? elementAddressKey
            : compilationRootKey;

        node = new SvgSceneNode(
            SvgSceneNodeKindExtensions.FromElement(element),
            element,
            elementAddressKey,
            GetElementTypeName(element),
            effectiveCompilationRootKey,
            createOwnCompilationRootBoundary && !string.IsNullOrWhiteSpace(effectiveCompilationRootKey))
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained
        };

        var hasFeatures = HasFeatures(element, ignoreAttributes, compileContext);
        var canDraw = MaskingService.CanDraw(visualElement, ignoreAttributes);
        var isRenderable = hasFeatures && canDraw;
        node.IsRenderable = isRenderable;
        node.IsAntialias = PaintingService.IsAntialias(visualElement);
        node.GeometryBounds = path?.Bounds ?? SKRect.Empty;
        node.Transform = TransformsService.ToMatrix(visualElement.Transforms, visualElement, node.GeometryBounds, viewport);
        node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
        node.TransformedBounds = node.TotalTransform.MapRect(node.GeometryBounds);
        node.HitTestPath = path;
        var supportsFillHitTest = SvgScenePaintingService.IsValidFill(visualElement);
        var supportsStrokeHitTest = SvgScenePaintingService.IsValidStroke(visualElement, node.GeometryBounds);
        node.SupportsFillHitTest = supportsFillHitTest;
        node.SupportsStrokeHitTest = supportsStrokeHitTest;
        node.IsStrokeNonScaling = visualElement.VectorEffect == SvgVectorEffect.NonScalingStroke;
        node.HitTestTargetElement = GetDefaultHitTestTargetElement(node, element);
        AssignRetainedVisualState(
            node,
            element,
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MixBlendMode),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Isolation),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Cursor),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.EnableBackground));
        AssignRetainedResourceKeys(node, element, compileContext);
        var markerElement = !ignoreAttributes.Has(DrawAttributes.Markers) &&
            compileContext.ActiveMarkerReferenceDeclarationCandidate &&
            HasMarkerReference(visualElement)
            ? visualElement
            : null;

        if (!isRenderable || path is null || path.IsEmpty)
        {
            if (markerElement is not null &&
                path is not null &&
                !path.IsEmpty)
            {
                AppendDirectMarkers(
                    node,
                    markerElement,
                    path,
                    viewport,
                    parentTotalTransform,
                    assetLoader,
                    ignoreAttributes,
                    compileContext);
            }
            return true;
        }

        var localPath = CreateDirectPathVisual(
            visualElement,
            path,
            node.GeometryBounds,
            supportsFillHitTest,
            supportsStrokeHitTest,
            assetLoader,
            ignoreAttributes,
            compileContext,
            out var localFill,
            out var localStroke,
            out var canKeepRenderable);
        node.LocalPath = localPath;
        node.LocalFill = localFill;
        node.LocalStroke = localStroke;
        if (!canKeepRenderable)
        {
            node.IsRenderable = false;
            if (markerElement is not null)
            {
                AppendDirectMarkers(
                    node,
                    markerElement,
                    path,
                    viewport,
                    parentTotalTransform,
                    assetLoader,
                    ignoreAttributes,
                    compileContext);
            }
            return true;
        }

        if (markerElement is not null)
        {
            AppendDirectMarkers(
                node,
                markerElement,
                path,
                viewport,
                parentTotalTransform,
                assetLoader,
                ignoreAttributes,
                compileContext);
        }

        return true;
    }

    private static bool TryCompileDirectUseNode(
        SvgUse svgUse,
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
        var elementAddressKey = compileContext.GetElementAddressKey(svgUse);
        var effectiveCompilationRootKey = createOwnCompilationRootBoundary
            ? elementAddressKey
            : compilationRootKey;

        var useNode = new SvgSceneNode(
            SvgSceneNodeKind.Use,
            svgUse,
            elementAddressKey,
            GetElementTypeName(svgUse),
            effectiveCompilationRootKey,
            createOwnCompilationRootBoundary && !string.IsNullOrWhiteSpace(effectiveCompilationRootKey))
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsAntialias = PaintingService.IsAntialias(svgUse),
            IsRenderable = HasFeatures(svgUse, ignoreAttributes, compileContext) && MaskingService.CanDraw(svgUse, ignoreAttributes),
            HitTestTargetElement = svgUse,
            Fill = null,
            Stroke = null
        };
        AssignRetainedResourceKeys(useNode, svgUse, compileContext);
        AssignRetainedVisualState(
            useNode,
            svgUse,
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MixBlendMode),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Isolation),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Cursor),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.EnableBackground));

        var mayHaveGeometryLengthCssDeclarations = svgUse.MayHaveGeometryLengthCssDeclarations();
        var x = SvgGeometryService.GetComputedUnit(svgUse, "x", svgUse.X, mayHaveGeometryLengthCssDeclarations).ToDeviceValue(UnitRenderingType.Horizontal, svgUse, viewport);
        var y = SvgGeometryService.GetComputedUnit(svgUse, "y", svgUse.Y, mayHaveGeometryLengthCssDeclarations).ToDeviceValue(UnitRenderingType.Vertical, svgUse, viewport);
        var hasExplicitWidth = HasExplicitUseDimension(svgUse, "width");
        var hasExplicitHeight = HasExplicitUseDimension(svgUse, "height");
        var width = SvgGeometryService.GetComputedUnit(svgUse, "width", svgUse.Width, mayHaveGeometryLengthCssDeclarations).ToDeviceValue(UnitRenderingType.Horizontal, svgUse, viewport);
        var height = SvgGeometryService.GetComputedUnit(svgUse, "height", svgUse.Height, mayHaveGeometryLengthCssDeclarations).ToDeviceValue(UnitRenderingType.Vertical, svgUse, viewport);

        var referencedElementUri = SvgService.GetEffectiveReferenceUri(svgUse, svgUse.ReferencedElement);
        var hasRecursiveReference = SvgService.HasRecursiveReference(svgUse, static element => SvgService.GetEffectiveReferenceUri(element, element.ReferencedElement), new HashSet<Uri>());
        var referencedElement = hasRecursiveReference
            ? null
            : SvgService.GetReference<SvgElement>(svgUse, referencedElementUri);

        var disablesRendering = UseDimensionsDisableRendering(referencedElement, hasExplicitWidth, width, hasExplicitHeight, height);
        width = ResolveUseDimension(svgUse, referencedElement, hasExplicitWidth, width, UnitRenderingType.Horizontal, viewport);
        height = ResolveUseDimension(svgUse, referencedElement, hasExplicitHeight, height, UnitRenderingType.Vertical, viewport);

        var useTransform = TransformsService.ToMatrix(svgUse.Transforms);
        if (referencedElement is not SvgSymbol)
        {
            useTransform = useTransform.PreConcat(SKMatrix.CreateTranslation(x, y));
        }

        useNode.Transform = useTransform;
        useNode.TotalTransform = parentTotalTransform.PreConcat(useTransform);

        if (!useNode.IsRenderable ||
            referencedElement is null ||
            disablesRendering)
        {
            useNode.IsRenderable = false;
            node = useNode;
            return true;
        }

        var contextPaintBounds = CreateUseContextPaintBounds(referencedElement, x, y, width, height, viewport);
        // Keep generated nodes addressable by the original tree while style resolution uses the <use> parent.
        _ = compileContext.GetElementAddressKey(referencedElement);
        var referencedNode = WithUseInstanceStyleScope(referencedElement, svgUse, () =>
        {
            referencedElement.InvalidateChildPaths();

            using var contextPaintScope = compileContext.PushContextPaint(svgUse, contextPaintBounds);
            using var fragmentViewportScope = referencedElement is SvgFragment svgFragment && referencedElement is not SvgSymbol
                ? compileContext.PushFragmentViewportSizeOverride(svgFragment, new SKSize(width, height))
                : null;
            return referencedElement switch
            {
                SvgSymbol svgSymbol => CompileDirectSymbolReferenceNode(
                    svgSymbol,
                    x,
                    y,
                    width,
                    height,
                    viewport,
                    useNode.TotalTransform,
                    assetLoader,
                    ignoreAttributes,
                    useNode.CompilationRootKey,
                    compileContext),
                _ => CompileElementNode(
                    referencedElement,
                    viewport,
                    useNode.TotalTransform,
                    assetLoader,
                    ignoreAttributes,
                    useNode.CompilationRootKey,
                    createOwnCompilationRootBoundary: false,
                    compileContext)
            };
        });

        if (referencedNode is null)
        {
            useNode.IsRenderable = false;
            node = useNode;
            return true;
        }

        AssignGeneratedHitTestTarget(referencedNode, svgUse);
        useNode.AddChild(referencedNode);
        var useBounds = CalculateDirectStructuralBounds(useNode);
        FinalizeDirectStructuralBounds(
            useNode,
            parentTotalTransform,
            useBounds,
            ResolveUseTransform(svgUse, referencedElement, x, y, useBounds, viewport));
        node = useNode;
        return true;
    }

    private static SKMatrix ResolveUseTransform(
        SvgUse svgUse,
        SvgElement? referencedElement,
        float x,
        float y,
        SKRect referenceBounds,
        SKRect viewport)
    {
        var useTransform = TransformsService.ToMatrix(svgUse.Transforms, svgUse, referenceBounds, viewport);
        if (referencedElement is not SvgSymbol)
        {
            useTransform = useTransform.PreConcat(SKMatrix.CreateTranslation(x, y));
        }

        return useTransform;
    }

    private static bool HasExplicitUseDimension(SvgUse svgUse, string name)
    {
        return SvgService.TryGetAttribute(svgUse, name, out _) ||
               svgUse.ComputedStyle.TryGetPropertyValue(name, out var rawValue) &&
               !string.IsNullOrWhiteSpace(rawValue);
    }

    private static SKRect CreateUseContextPaintBounds(
        SvgElement referencedElement,
        float x,
        float y,
        float width,
        float height,
        SKRect viewport)
    {
        if (referencedElement is not SvgSymbol and not SvgFragment &&
            TryGetElementGeometryBounds(referencedElement, viewport, out var referencedBounds) &&
            !referencedBounds.IsEmpty)
        {
            return SKRect.Create(
                x + referencedBounds.Left,
                y + referencedBounds.Top,
                referencedBounds.Width,
                referencedBounds.Height);
        }

        return SKRect.Create(x, y, width, height);
    }
}

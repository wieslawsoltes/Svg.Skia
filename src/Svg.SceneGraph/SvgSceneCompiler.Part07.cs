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

    private static bool HasMarkerVisualChildren(SvgMarker svgMarker)
    {
        for (var i = 0; i < svgMarker.Children.Count; i++)
        {
            if (svgMarker.Children[i] is SvgVisualElement)
            {
                return true;
            }
        }

        return false;
    }

    private static Uri? GetEffectiveMarkerReferenceUri(
        SvgVisualElement markerElement,
        string attributeName,
        Func<SvgMarkerElement, Uri?> localSelector)
    {
        if (TryGetOwnMarkerReferenceDeclaration(markerElement, attributeName, out var ownReference))
        {
            return ownReference;
        }

        if (GetComputedMarkerReferenceUri(markerElement, attributeName) is { } computedReference)
        {
            return computedReference;
        }

        if (markerElement is SvgMarkerElement svgMarkerElement && localSelector(svgMarkerElement) is { } localReference)
        {
            return localReference;
        }

        return TryGetUriAttribute(markerElement, attributeName);
    }

    private static bool TryGetOwnMarkerReferenceDeclaration(
        SvgElement markerElement,
        string attributeName,
        out Uri? reference)
    {
        if (TryGetOwnMarkerReferenceDeclaration(markerElement, attributeName, out reference, useComputedCssWideValue: true))
        {
            return true;
        }

        return TryGetOwnMarkerReferenceDeclaration(markerElement, "marker", out reference, useComputedCssWideValue: true);
    }

    private static bool TryGetOwnMarkerReferenceDeclaration(
        SvgElement markerElement,
        string propertyName,
        out Uri? reference,
        bool useComputedCssWideValue)
    {
        reference = null;
        if (!markerElement.TryGetOwnCascadedCssDeclarationValue(propertyName, out var rawValue) ||
            string.IsNullOrWhiteSpace(rawValue))
        {
            return false;
        }

        var normalizedValue = rawValue.Trim();
        if (string.Equals(normalizedValue, "initial", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(normalizedValue, "none", StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        if (useComputedCssWideValue &&
            (string.Equals(normalizedValue, "inherit", StringComparison.OrdinalIgnoreCase) ||
             string.Equals(normalizedValue, "unset", StringComparison.OrdinalIgnoreCase)))
        {
            reference = GetComputedMarkerReferenceUri(markerElement, propertyName);
            return true;
        }

        if (!SvgComputedStyleMetadata.For(propertyName).IsValid(normalizedValue))
        {
            return false;
        }

        reference = TryCreateMarkerReferenceUri(normalizedValue);
        return reference is not null;
    }

    private static Uri? GetComputedMarkerReferenceUri(SvgElement markerElement, string attributeName)
    {
        return markerElement.ComputedStyle.TryGetPropertyValue(attributeName, out var rawValue)
            ? TryCreateMarkerReferenceUri(rawValue)
            : null;
    }

    private static bool HasMarkerReference(SvgVisualElement markerElement)
    {
        return GetEffectiveMarkerReferenceUri(markerElement, "marker-start", static element => element.MarkerStart) is not null ||
               GetEffectiveMarkerReferenceUri(markerElement, "marker-mid", static element => element.MarkerMid) is not null ||
               GetEffectiveMarkerReferenceUri(markerElement, "marker-end", static element => element.MarkerEnd) is not null;
    }

    internal static bool SubtreeMayContainMarkerReferenceDeclarations(SvgElement? element)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene traversal");
        if (element is null)
        {
            return false;
        }

        if (HasOwnMarkerReferenceDeclarationCandidate(element))
        {
            return true;
        }

        var continuations = new Stack<(SvgElement Element, int NextChildIndex)>();
        continuations.Push((element, 0));
        while (continuations.Count > 0)
        {
            var (current, nextChildIndex) = continuations.Pop();
            if (nextChildIndex >= current.Children.Count)
            {
                continue;
            }

            var child = current.Children[nextChildIndex];
            continuations.Push((current, nextChildIndex + 1));
            if (child is null)
            {
                continue;
            }

            SvgProcessingLimits.CheckElementDepth(continuations.Count + 1);
            if (HasOwnMarkerReferenceDeclarationCandidate(child))
            {
                return true;
            }

            continuations.Push((child, 0));
        }

        return false;
    }

    internal static bool HasOwnMarkerReferenceDeclarationCandidate(SvgElement element)
    {
        return HasFeatureFlag(
            element.GetOwnCascadedStyleFeatureFlags(SvgCascadedStyleFeatureFlags.MarkerReference),
            SvgCascadedStyleFeatureFlags.MarkerReference);
    }

    internal static bool SubtreeMayContainClipPathDeclarations(SvgElement? element)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene traversal");
        if (element is null)
        {
            return false;
        }

        if (HasOwnClipPathDeclarationCandidate(element))
        {
            return true;
        }

        for (var i = 0; i < element.Children.Count; i++)
        {
            if (SubtreeMayContainClipPathDeclarations(element.Children[i]))
            {
                return true;
            }
        }

        return false;
    }

    internal static bool HasOwnClipPathDeclarationCandidate(SvgElement element)
    {
        return (element.TryGetOwnCascadedStyleValue("clip-path", out var styleValue) && !string.IsNullOrWhiteSpace(styleValue)) ||
               (element.TryGetAttribute("clip-path", out var attributeValue) && !string.IsNullOrWhiteSpace(attributeValue));
    }

    private static SvgCascadedStyleFeatureFlags GetRequestedCascadedStyleFeatureFlags(SvgElement element)
    {
        var flags = SvgCascadedStyleFeatureFlags.None;

        if (element is SvgVisualElement || element is SvgUse || element.Children.Count > 0)
        {
            flags |= SvgCascadedStyleFeatureFlags.MarkerReference;
        }

        if (element is SvgVisualElement || element.IsContainerElement())
        {
            flags |= SvgCascadedStyleFeatureFlags.MixBlendMode |
                     SvgCascadedStyleFeatureFlags.Cursor;
        }

        if (element.IsContainerElement())
        {
            flags |= SvgCascadedStyleFeatureFlags.Isolation |
                     SvgCascadedStyleFeatureFlags.EnableBackground;
        }

        return flags;
    }

    private static SvgCascadedStyleFeatureFlags FilterRequestedCascadedStyleFeatureFlags(
        SvgSceneCompileContext compileContext,
        SvgCascadedStyleFeatureFlags requestedFeatureFlags)
    {
        return requestedFeatureFlags & compileContext.ActiveDocumentCascadedStyleFeatureFlags;
    }

    private static bool HasFeatureFlag(
        SvgCascadedStyleFeatureFlags flags,
        SvgCascadedStyleFeatureFlags flag)
    {
        return (flags & flag) != 0;
    }

    private static bool HasRecursiveMarkerReference(
        SvgVisualElement markerElement,
        Func<SvgMarkerElement, Uri?> localSelector)
    {
        return markerElement is SvgMarkerElement svgMarkerElement &&
               SvgService.HasRecursiveReference(svgMarkerElement, localSelector, new HashSet<Uri>());
    }

    private static Uri? TryGetUriAttribute(SvgElement element, string attributeName)
    {
        if (!element.TryGetAttribute(attributeName, out var rawValue) ||
            string.IsNullOrWhiteSpace(rawValue))
        {
            return null;
        }

        return TryCreateMarkerReferenceUri(rawValue);
    }

    private static Uri? TryCreateMarkerReferenceUri(string rawValue)
    {
        var normalizedValue = rawValue.Trim();
        if (string.Equals(normalizedValue, "none", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(normalizedValue, "inherit", StringComparison.OrdinalIgnoreCase))
        {
            return null;
        }

        if (normalizedValue.StartsWith("url(", StringComparison.OrdinalIgnoreCase) &&
            normalizedValue.EndsWith(")", StringComparison.Ordinal))
        {
            normalizedValue = normalizedValue.Substring(4, normalizedValue.Length - 5).Trim();
        }

        if (normalizedValue.Length >= 2 &&
            ((normalizedValue[0] == '\'' && normalizedValue[normalizedValue.Length - 1] == '\'') ||
             (normalizedValue[0] == '"' && normalizedValue[normalizedValue.Length - 1] == '"')))
        {
            normalizedValue = normalizedValue.Substring(1, normalizedValue.Length - 2);
        }

        return string.IsNullOrWhiteSpace(normalizedValue)
            ? null
            : new Uri(normalizedValue, UriKind.RelativeOrAbsolute);
    }

    private static bool HasFeatures(
        SvgElement element,
        DrawAttributes ignoreAttributes,
        SvgSceneCompileContext compileContext)
    {
        var activeFlags = FilterIgnoredConditionalProcessingFeatureFlags(
            compileContext.ActiveDocumentConditionalProcessingFeatureFlags,
            ignoreAttributes);
        return activeFlags == SvgConditionalProcessingFeatureFlags.None ||
               element.PassesConditionalProcessing(ignoreAttributes);
    }

    private static SvgConditionalProcessingFeatureFlags FilterIgnoredConditionalProcessingFeatureFlags(
        SvgConditionalProcessingFeatureFlags flags,
        DrawAttributes ignoreAttributes)
    {
        if (ignoreAttributes.Has(DrawAttributes.RequiredFeatures))
        {
            flags &= ~SvgConditionalProcessingFeatureFlags.RequiredFeatures;
        }

        if (ignoreAttributes.Has(DrawAttributes.RequiredExtensions))
        {
            flags &= ~SvgConditionalProcessingFeatureFlags.RequiredExtensions;
        }

        if (ignoreAttributes.Has(DrawAttributes.SystemLanguage))
        {
            flags &= ~SvgConditionalProcessingFeatureFlags.SystemLanguage;
        }

        return flags;
    }

    internal static SvgSceneDocument? CompileTemporaryChildrenScene(
        SvgElement owner,
        SvgElementCollection children,
        SKRect cullRect,
        SKRect viewport,
        SKMatrix rootTransform,
        float opacity,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes)
    {
        using var processingScope = SvgProcessingLimits.Enter("temporary scene compilation");
        SvgProcessingLimits.ValidateElementTree(owner);
        var compileContext = new SvgSceneCompileContext();
        _ = compileContext.TryEnter(owner.OwnerDocument, out var documentKey);

        var root = new SvgSceneNode(
            SvgSceneNodeKind.Group,
            owner,
            elementAddressKey: null,
            GetElementTypeName(owner),
            compilationRootKey: null,
            isCompilationRootBoundary: false)
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsRenderable = true,
            IsAntialias = true,
            Transform = rootTransform,
            TotalTransform = rootTransform,
            Fill = null,
            Stroke = null,
            HitTestTargetElement = null,
            Opacity = SvgScenePaintingService.GetOpacityPaint(opacity),
            OpacityValue = ignoreAttributes.Has(DrawAttributes.Opacity)
                ? 1f
                : SvgScenePaintingService.AdjustSvgOpacity(opacity)
        };

        var ownFeatureFlags = owner.GetOwnCascadedStyleFeatureFlags(GetRequestedCascadedStyleFeatureFlags(owner));
        AssignRetainedVisualState(
            root,
            owner,
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MixBlendMode),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Isolation),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Cursor),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.EnableBackground));
        AssignRetainedResourceKeys(root, owner, compileContext);

        try
        {
            for (var i = 0; i < children.Count; i++)
            {
                if (CompileElementNode(
                        children[i],
                        viewport,
                        root.TotalTransform,
                        assetLoader,
                        ignoreAttributes,
                        compilationRootKey: null,
                        createOwnCompilationRootBoundary: false,
                        compileContext) is { } childNode)
                {
                    root.AddChild(childNode, children.Count);
                }
            }
        }
        finally
        {
            compileContext.Exit(documentKey);
        }

        FinalizeDirectStructuralBounds(root, SKMatrix.Identity);
        var sceneDocument = new SvgSceneDocument(
            owner.OwnerDocument,
            GetEffectiveDocumentCullRect(cullRect, root),
            viewport,
            root,
            assetLoader,
            ignoreAttributes,
            owner.OwnerDocument is null
                ? false
                : compileContext.MayContainMarkerReferenceDeclarations(owner.OwnerDocument));

        // Temporary pattern scenes use a synthetic root opacity that should not be
        // replaced by the owner's own element opacity during scene-document initialization.
        root.Opacity = SvgScenePaintingService.GetOpacityPaint(opacity);
        root.OpacityValue = ignoreAttributes.Has(DrawAttributes.Opacity)
            ? 1f
            : SvgScenePaintingService.AdjustSvgOpacity(opacity);

        return sceneDocument;
    }

    private static HashSet<Uri>? CreateReferences(SvgElement element)
    {
        return SvgService.ExtendImageReferences(null, element.OwnerDocument);
    }

    internal static bool TryGetDirectVisualPath(SvgElement element, SKRect viewport, out SKPath? path)
    {
        return SvgGeometryService.TryCreateEquivalentPath(element, viewport, out path);
    }

    private static bool TryGetDirectVisualElement(SvgElement element, out SvgVisualElement? visualElement)
    {
        visualElement = element switch
        {
            SvgPath svgPath => svgPath,
            SvgRectangle svgRectangle => svgRectangle,
            SvgCircle svgCircle => svgCircle,
            SvgEllipse svgEllipse => svgEllipse,
            SvgLine svgLine => svgLine,
            SvgPolyline svgPolyline => svgPolyline,
            SvgPolygon svgPolygon => svgPolygon,
            _ => null
        };

        return visualElement is not null;
    }

    private static SKPath? CreateDirectPathVisual(
        SvgVisualElement visualElement,
        SKPath path,
        SKRect geometryBounds,
        bool supportsFillHitTest,
        bool supportsStrokeHitTest,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgSceneCompileContext compileContext,
        out SKPaint? fill,
        out SKPaint? stroke,
        out bool canKeepRenderable)
    {
        canKeepRenderable = true;

        fill = default;
        stroke = default;
        var canDrawFill = true;
        var canDrawStroke = true;

        if (supportsFillHitTest)
        {
            fill = compileContext.TryGetCachedSolidFillPaint(visualElement, ignoreAttributes, out var cachedFill)
                ? cachedFill
                : SvgScenePaintingService.GetFillPaint(
                    visualElement,
                    geometryBounds,
                    assetLoader,
                    ignoreAttributes,
                    compileContext.ContextPaint,
                    compileContext.GradientPaintCache);
            if (fill is null)
            {
                canDrawFill = false;
            }
        }

        if (supportsStrokeHitTest)
        {
            stroke = SvgScenePaintingService.GetStrokePaint(
                visualElement,
                geometryBounds,
                assetLoader,
                ignoreAttributes,
                compileContext.ContextPaint,
                path,
                compileContext.GradientPaintCache);
            if (stroke is null)
            {
                canDrawStroke = false;
            }
        }

        if (canDrawFill && !canDrawStroke && visualElement.Stroke is not SvgContextPaintServer)
        {
            canKeepRenderable = false;
            return null;
        }

        if (fill is null && stroke is null)
        {
            return null;
        }

        var cullRect = CreateLocalCullRect(geometryBounds);
        if (cullRect.IsEmpty)
        {
            return null;
        }

        return path;
    }

    private static SKRect GetEffectiveDocumentCullRect(SKRect cullRect, SvgSceneNode rootNode)
    {
        if (HasPositiveArea(cullRect))
        {
            return cullRect;
        }

        var renderableBounds = SvgSceneNodeBoundsService.GetPixelAlignedBounds(
            SvgSceneNodeBoundsService.GetRenderablePaintBounds(rootNode));
        if (HasPositiveArea(renderableBounds))
        {
            return renderableBounds;
        }

        var transformedBounds = SvgSceneNodeBoundsService.GetPixelAlignedBounds(rootNode.TransformedBounds);
        return HasPositiveArea(transformedBounds)
            ? transformedBounds
            : cullRect;
    }

    private static bool HasPositiveArea(SKRect rect)
    {
        return rect.Width > 0f && rect.Height > 0f;
    }

    private static bool ShouldCompileDomChildren(SvgElement element)
    {
        return element is SvgFragment or SvgGroup or SvgAnchor;
    }

    private static void AssignGeneratedHitTestTarget(SvgSceneNode node, SvgElement? hitTestTargetElement)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene traversal");
        node.HitTestTargetElement = hitTestTargetElement;

        for (var i = 0; i < node.Children.Count; i++)
        {
            AssignGeneratedHitTestTarget(node.Children[i], hitTestTargetElement);
        }
    }

    private static SvgElement? GetDefaultHitTestTargetElement(SvgSceneNode node, SvgElement? element)
    {
        if (element is null)
        {
            return null;
        }

        return node.Kind switch
        {
            SvgSceneNodeKind.Path => element,
            SvgSceneNodeKind.Shape => element,
            SvgSceneNodeKind.Text => element,
            SvgSceneNodeKind.Image => element,
            SvgSceneNodeKind.Use => element,
            SvgSceneNodeKind.Fragment => null,
            SvgSceneNodeKind.Group => null,
            SvgSceneNodeKind.Anchor => null,
            SvgSceneNodeKind.Switch => null,
            SvgSceneNodeKind.Marker => null,
            SvgSceneNodeKind.Mask => null,
            SvgSceneNodeKind.Container => null,
            _ => node.HasLocalVisuals || node.HitTestPath is not null || node.SupportsFillHitTest || node.SupportsStrokeHitTest
                ? element
                : null
        };
    }
}

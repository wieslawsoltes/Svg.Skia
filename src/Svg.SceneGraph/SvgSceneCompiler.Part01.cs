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

    private static bool TryCompileNodeTree(
        SvgDocument? sourceDocument,
        SKRect cullRect,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgSceneCompileContext compileContext,
        out SvgSceneNode? rootNode,
        out SKRect effectiveCullRect,
        out SKRect viewport)
    {
        rootNode = null;
        effectiveCullRect = SKRect.Empty;
        viewport = SKRect.Empty;

        if (sourceDocument is null)
        {
            return false;
        }

        viewport = cullRect;
        if (viewport.IsEmpty)
        {
            viewport = SKRect.Create(SvgService.GetDimensions(sourceDocument));
        }

        if (viewport.IsEmpty)
        {
            return false;
        }

        if (!compileContext.TryEnter(sourceDocument, out var documentKey))
        {
            return false;
        }

        try
        {
            rootNode = CompileElementNode(
                sourceDocument,
                viewport,
                SKMatrix.Identity,
                assetLoader,
                ignoreAttributes,
                compilationRootKey: null,
                createOwnCompilationRootBoundary: false,
                compileContext);

            if (rootNode is null)
            {
                return false;
            }

            effectiveCullRect = GetEffectiveDocumentCullRect(cullRect, rootNode);
            return true;
        }
        finally
        {
            compileContext.Exit(documentKey);
        }
    }

    internal static bool TryCompileFragment(
        SvgFragment? sourceFragment,
        SKRect cullRect,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        out SvgSceneDocument? sceneDocument)
    {
        using var processingScope = SvgProcessingLimits.Enter("fragment compilation");
        if (sourceFragment is not null)
        {
            SvgProcessingLimits.ValidateElementTree(sourceFragment);
        }

        using var documentFontScope = PushDocumentFonts(sourceFragment as SvgDocument ?? sourceFragment?.OwnerDocument, assetLoader);
        return TryCompileFragment(
            sourceFragment,
            cullRect,
            viewport,
            assetLoader,
            ignoreAttributes,
            CreateCompileContext(sourceFragment),
            out sceneDocument);
    }

    private static IDisposable? PushDocumentFonts(SvgDocument? document, ISvgAssetLoader assetLoader)
    {
        if (document is not null &&
            assetLoader is ISvgDocumentFontLoader fontLoader)
        {
            return fontLoader.PushDocumentFonts(document);
        }

        return null;
    }

    private static SvgSceneCompileContext CreateCompileContext(SvgElement? root)
    {
        return new SvgSceneCompileContext(EstimateInitialAddressKeyCapacity(root));
    }

    private static int EstimateInitialAddressKeyCapacity(SvgElement? root)
    {
        if (root is null)
        {
            return 0;
        }

        var capacity = root is SvgDocument ? 0 : 1;
        var children = root.Children;
        capacity = AddInitialAddressKeyCapacity(capacity, children.Count);
        for (var i = 0; i < children.Count; i++)
        {
            capacity = AddInitialAddressKeyCapacity(capacity, children[i].Children.Count);
        }

        return capacity;
    }

    private static int AddInitialAddressKeyCapacity(int capacity, int addition)
    {
        if (addition <= 0 || capacity >= MaxInitialAddressKeyCacheCapacity)
        {
            return capacity;
        }

        var next = capacity + addition;
        return next > MaxInitialAddressKeyCacheCapacity || next < capacity
            ? MaxInitialAddressKeyCacheCapacity
            : next;
    }

    private static bool TryCompileFragment(
        SvgFragment? sourceFragment,
        SKRect cullRect,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgSceneCompileContext compileContext,
        out SvgSceneDocument? sceneDocument)
    {
        sceneDocument = null;

        if (sourceFragment is null)
        {
            return false;
        }

        var compilationDocument = sourceFragment as SvgDocument ?? sourceFragment.OwnerDocument;
        if (!compileContext.TryEnter(compilationDocument, out var documentKey))
        {
            return false;
        }

        try
        {
            var rootNode = CompileElementNode(
                sourceFragment,
                viewport,
                SKMatrix.Identity,
                assetLoader,
                ignoreAttributes,
                compilationRootKey: null,
                createOwnCompilationRootBoundary: false,
                compileContext);

            if (rootNode is null)
            {
                return false;
            }

            sceneDocument = new SvgSceneDocument(
                sourceFragment as SvgDocument ?? sourceFragment.OwnerDocument,
                GetEffectiveDocumentCullRect(cullRect, rootNode),
                viewport,
                rootNode,
                assetLoader,
                ignoreAttributes,
                compileContext.ActiveDocumentMayContainMarkerReferenceDeclarations);
            return true;
        }
        finally
        {
            compileContext.Exit(documentKey);
        }
    }

    internal static SvgSceneMutationResult ApplyMutation(
        SvgSceneDocument sceneDocument,
        SvgElement element,
        IReadOnlyCollection<string>? changedAttributes = null)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene mutation");
        SvgProcessingLimits.ValidateElementTree(element);
        var addressKey = new SvgElementAddressKeyCache().GetOrCreate(element);
        if (string.IsNullOrWhiteSpace(addressKey))
        {
            return new SvgSceneMutationResult(true, 0, 0);
        }

        var resources = sceneDocument.GetResourcesForAddress(addressKey!);
        if (RequiresRootSceneRebuild(sceneDocument, element))
        {
            return new SvgSceneMutationResult(false, 0, resources.Count);
        }

        var compilationRootKeys = PruneCompilationRoots(sceneDocument, sceneDocument.GetCompilationRootsForMutation(addressKey!));
        if (compilationRootKeys.Count == 0)
        {
            sceneDocument.RebuildIndexesAndDependencies();
            return new SvgSceneMutationResult(true, 0, resources.Count);
        }

        var compileContext = new SvgSceneCompileContext();
        if (!compileContext.TryEnter(sceneDocument.SourceDocument, out var documentKey))
        {
            return new SvgSceneMutationResult(false, 0, resources.Count);
        }

        try
        {
            for (var i = 0; i < compilationRootKeys.Count; i++)
            {
                var compilationRootKey = compilationRootKeys[i];
                if (!sceneDocument.TryGetCompilationRoot(compilationRootKey, out var currentNode) ||
                    currentNode is null ||
                    !sceneDocument.TryResolveElement(compilationRootKey, out var currentElement) ||
                    currentElement is null)
                {
                    return new SvgSceneMutationResult(false, i, resources.Count);
                }

                var replacement = CompileElementNode(
                    currentElement,
                    sceneDocument.CompilationViewport,
                    currentNode.Parent?.TotalTransform ?? SKMatrix.Identity,
                    sceneDocument.AssetLoader,
                    sceneDocument.IgnoreAttributes,
                    compilationRootKey,
                    createOwnCompilationRootBoundary: true,
                    compileContext);

                if (replacement is null)
                {
                    return new SvgSceneMutationResult(false, i, resources.Count);
                }

                currentNode.ReplaceWith(replacement);
            }

            sceneDocument.RebuildIndexesAndDependencies();
            return new SvgSceneMutationResult(true, compilationRootKeys.Count, resources.Count);
        }
        finally
        {
            compileContext.Exit(documentKey);
        }
    }

    private static bool RequiresRootSceneRebuild(SvgSceneDocument sceneDocument, SvgElement element)
    {
        if (sceneDocument.Root.Element is null)
        {
            return false;
        }

        return ReferenceEquals(sceneDocument.Root.Element, element);
    }

    internal static bool TryGetResourceKind(SvgElement element, out SvgSceneResourceKind kind)
    {
        kind = element switch
        {
            SvgClipPath => SvgSceneResourceKind.ClipPath,
            SvgMask => SvgSceneResourceKind.Mask,
            Svg.FilterEffects.SvgFilter => SvgSceneResourceKind.Filter,
            SvgGradientServer => SvgSceneResourceKind.Gradient,
            SvgPatternServer => SvgSceneResourceKind.Pattern,
            SvgMarker => SvgSceneResourceKind.Marker,
            SvgSymbol => SvgSceneResourceKind.Symbol,
            SvgPaintServer => SvgSceneResourceKind.PaintServer,
            _ => SvgSceneResourceKind.Unknown
        };

        return kind != SvgSceneResourceKind.Unknown;
    }

    internal static IEnumerable<SvgElement> EnumerateReferencedElements(SvgElement element, Func<SvgElement?, string?>? getElementAddressKey = null)
    {
        var results = new List<SvgElement>();
        VisitReferencedElements(element, static (dependencyElement, _, state) => state!.Add(dependencyElement), getElementAddressKey, results);
        return results;
    }

    internal static void VisitReferencedElements<TState>(
        SvgElement element,
        Action<SvgElement, string, TState> visitor,
        Func<SvgElement?, string?>? getElementAddressKey = null,
        TState state = default!)
    {
        VisitReferencedElements(element, visitor, includeMarkerReferences: true, getElementAddressKey, state);
    }

    internal static void VisitReferencedElements<TState>(
        SvgElement element,
        Action<SvgElement, string, TState> visitor,
        bool includeMarkerReferences,
        Func<SvgElement?, string?>? getElementAddressKey = null,
        TState state = default!)
    {
        VisitReferencedElements(element, visitor, includeMarkerReferences, includeClipPathReferences: true, getElementAddressKey, state);
    }

    internal static void VisitReferencedElements<TState>(
        SvgElement element,
        Action<SvgElement, string, TState> visitor,
        bool includeMarkerReferences,
        bool includeClipPathReferences,
        Func<SvgElement?, string?>? getElementAddressKey = null,
        TState state = default!)
    {
        string? firstSeen = null;
        string? secondSeen = null;
        string? thirdSeen = null;
        HashSet<string>? seen = null;

        void Add(SvgElement? dependencyElement)
        {
            if (dependencyElement is null)
            {
                return;
            }

            var dependencyAddressKey = (getElementAddressKey ?? TryGetElementAddressKey)(dependencyElement) ?? dependencyElement.ID;
            if (string.IsNullOrWhiteSpace(dependencyAddressKey))
            {
                return;
            }

            if (!TryAddSeen(dependencyAddressKey!))
            {
                return;
            }

            visitor(dependencyElement, dependencyAddressKey!, state);
        }

        bool TryAddSeen(string dependencyAddressKey)
        {
            if (seen is not null)
            {
                return seen.Add(dependencyAddressKey);
            }

            if (firstSeen is null)
            {
                firstSeen = dependencyAddressKey;
                return true;
            }

            if (string.Equals(firstSeen, dependencyAddressKey, StringComparison.Ordinal))
            {
                return false;
            }

            if (secondSeen is null)
            {
                secondSeen = dependencyAddressKey;
                return true;
            }

            if (string.Equals(secondSeen, dependencyAddressKey, StringComparison.Ordinal))
            {
                return false;
            }

            if (thirdSeen is null)
            {
                thirdSeen = dependencyAddressKey;
                return true;
            }

            if (string.Equals(thirdSeen, dependencyAddressKey, StringComparison.Ordinal))
            {
                return false;
            }

            seen = new HashSet<string>(StringComparer.Ordinal)
            {
                firstSeen,
                secondSeen,
                thirdSeen
            };
            return seen.Add(dependencyAddressKey);
        }

        if (includeClipPathReferences && IsClipPathApplicableElement(element))
        {
            Add(ResolveReference(element, GetClipPathReferenceUri(element)));
        }

        if (element is SvgVisualElement visualElement)
        {
            foreach (var filterUri in SvgSceneFilterContext.GetFilterReferenceUris(visualElement))
            {
                Add(ResolveReference(visualElement, filterUri));
            }

            Add(ResolveReference(visualElement, GetReferenceUri(visualElement, "mask")));
            Add(GetResolvedPaintServerElement(visualElement, visualElement.Fill));
            Add(GetResolvedPaintServerElement(visualElement, visualElement.Stroke));
            if (includeMarkerReferences)
            {
                Add(ResolveReference(visualElement, GetEffectiveMarkerReferenceUri(visualElement, "marker-start", static element => element.MarkerStart)));
                Add(ResolveReference(visualElement, GetEffectiveMarkerReferenceUri(visualElement, "marker-mid", static element => element.MarkerMid)));
                Add(ResolveReference(visualElement, GetEffectiveMarkerReferenceUri(visualElement, "marker-end", static element => element.MarkerEnd)));
            }
        }

        if (element is SvgMask)
        {
            Add(ResolveReference(element, GetReferenceUri(element, "mask")));
        }

        if (includeMarkerReferences && element is SvgMarkerElement markerElement)
        {
            Add(ResolveReference(markerElement, GetComputedMarkerReferenceUri(markerElement, "marker-start")));
            Add(ResolveReference(markerElement, GetComputedMarkerReferenceUri(markerElement, "marker-mid")));
            Add(ResolveReference(markerElement, GetComputedMarkerReferenceUri(markerElement, "marker-end")));
        }

        if (element is SvgUse svgUse)
        {
            Add(ResolveReference(svgUse, SvgService.GetEffectiveReferenceUri(svgUse, svgUse.ReferencedElement)));
        }

        if (element is SvgGradientServer gradientServer)
        {
            Add(SvgDeferredPaintServer.TryGet<SvgGradientServer>(gradientServer.InheritGradient, gradientServer));
        }

        if (element is SvgPatternServer patternServer)
        {
            Add(SvgDeferredPaintServer.TryGet<SvgPatternServer>(patternServer.InheritGradient, patternServer));
        }

        if (element is Svg.FilterEffects.SvgFilter svgFilter)
        {
            Add(ResolveReference(svgFilter, SvgService.GetEffectiveReferenceUri(svgFilter, svgFilter.Href)));
        }

        if (element is Svg.FilterEffects.SvgImage filterImage)
        {
            Add(ResolveReference(filterImage, SvgService.GetEffectiveReferenceUri(filterImage, filterImage.Href)));
        }

        if (element is SvgTextRef textRef)
        {
            Add(ResolveReference(textRef, SvgService.GetEffectiveReferenceUri(textRef, textRef.ReferencedElement)));
        }

        if (element is SvgTextPath textPath && textPath.PathData is not { Count: > 0 })
        {
            Add(ResolveReference(textPath, SvgService.GetEffectiveReferenceUri(textPath, textPath.ReferencedPath)));
        }
    }

    internal static bool MayReferenceOtherElements(SvgElement element)
    {
        return MayReferenceOtherElements(element, includeMarkerReferences: true);
    }

    internal static bool MayReferenceOtherElements(SvgElement element, bool includeMarkerReferences)
    {
        return MayReferenceOtherElements(element, includeMarkerReferences, includeClipPathReferences: true);
    }

    internal static bool MayReferenceOtherElements(SvgElement element, bool includeMarkerReferences, bool includeClipPathReferences)
    {
        if (includeClipPathReferences &&
            IsClipPathApplicableElement(element) &&
            GetClipPathReferenceUri(element) is not null)
        {
            return true;
        }

        if (element is SvgVisualElement visualElement)
        {
            if (SvgSceneFilterContext.HasFilterReference(visualElement) ||
                HasMaskReference(element) ||
                HasPaintServerReference(element, visualElement.Fill) ||
                HasPaintServerReference(element, visualElement.Stroke) ||
                includeMarkerReferences && HasMarkerReference(visualElement))
            {
                return true;
            }
        }

        return element switch
        {
            SvgMarkerElement markerElement when includeMarkerReferences => GetComputedMarkerReferenceUri(markerElement, "marker-start") is not null ||
                                                                           GetComputedMarkerReferenceUri(markerElement, "marker-mid") is not null ||
                                                                           GetComputedMarkerReferenceUri(markerElement, "marker-end") is not null,
            SvgUse svgUse => SvgService.GetEffectiveReferenceUri(svgUse, svgUse.ReferencedElement) is not null,
            SvgGradientServer gradientServer => gradientServer.InheritGradient is not null,
            SvgPatternServer patternServer => patternServer.InheritGradient is not null,
            Svg.FilterEffects.SvgFilter svgFilter => SvgService.GetEffectiveReferenceUri(svgFilter, svgFilter.Href) is not null,
            Svg.FilterEffects.SvgImage filterImage => SvgService.GetEffectiveReferenceUri(filterImage, filterImage.Href) is not null,
            SvgMask svgMask => HasMaskReference(svgMask),
            SvgTextRef textRef => SvgService.GetEffectiveReferenceUri(textRef, textRef.ReferencedElement) is not null,
            SvgTextPath textPath => textPath.PathData is not { Count: > 0 } &&
                                    SvgService.GetEffectiveReferenceUri(textPath, textPath.ReferencedPath) is not null,
            _ => false
        };
    }

    internal static string? TryGetElementAddressKey(SvgElement? element)
    {
        if (element is null || element is SvgDocument)
        {
            return null;
        }

        var address = SvgElementAddress.Create(element);
        if (address.ChildIndexes.Length == 0)
        {
            return null;
        }

        for (var i = 0; i < address.ChildIndexes.Length; i++)
        {
            if (address.ChildIndexes[i] < 0)
            {
                return null;
            }
        }

        return address.Key;
    }
}

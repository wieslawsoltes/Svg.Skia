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
    private const int MaxInitialAddressKeyCacheCapacity = 16 * 1024;

    private sealed class SvgSceneCompileContext
    {
        private const SvgCascadedStyleFeatureFlags AllCascadedStyleFeatureFlags =
            SvgCascadedStyleFeatureFlags.MarkerReference |
            SvgCascadedStyleFeatureFlags.MixBlendMode |
            SvgCascadedStyleFeatureFlags.Isolation |
            SvgCascadedStyleFeatureFlags.ClipPath |
            SvgCascadedStyleFeatureFlags.Mask |
            SvgCascadedStyleFeatureFlags.Filter |
            SvgCascadedStyleFeatureFlags.Cursor |
            SvgCascadedStyleFeatureFlags.EnableBackground;

        private const SvgConditionalProcessingFeatureFlags AllConditionalProcessingFeatureFlags =
            SvgConditionalProcessingFeatureFlags.RequiredFeatures |
            SvgConditionalProcessingFeatureFlags.RequiredExtensions |
            SvgConditionalProcessingFeatureFlags.SystemLanguage;

        private string? _activeDocumentKey;
        private HashSet<string>? _activeDocumentKeys;
        private readonly SvgElementAddressKeyCache _addressKeys;
        private Dictionary<SvgScenePaintingService.SolidFillPaintCacheKey, SKPaint>? _solidFillPaintCache;
        private SvgScenePaintingService.GradientPaintCache? _gradientPaintCache;
        private Dictionary<SvgFragment, SKSize>? _fragmentViewportSizeOverrides;
        private Dictionary<SvgDocument, bool>? _markerReferenceDeclarationsByDocument;
        private Dictionary<ReferenceCacheKey, SvgElement?>? _resolvedReferenceCache;
        private MarkerReferenceState? _markerReferenceState;
        private Stack<MarkerReferenceState>? _markerReferenceDocumentStack;
        private SvgDocument? _activeMarkerReferenceDocument;
        private SvgCascadedStyleFeatureFlags _activeDocumentCascadedStyleFeatureFlags = AllCascadedStyleFeatureFlags;
        private SvgConditionalProcessingFeatureFlags _activeDocumentConditionalProcessingFeatureFlags = AllConditionalProcessingFeatureFlags;
        private bool _activeMarkerReferenceDeclarationCandidate;
        private bool _activeDocumentMayContainMarkerReferenceDeclarations;

        public SvgSceneCompileContext(int initialAddressCapacity = 0)
        {
            _addressKeys = new SvgElementAddressKeyCache(initialAddressCapacity);
        }

        public SvgSceneContextPaint? ContextPaint { get; private set; }

        public SvgScenePaintingService.GradientPaintCache GradientPaintCache => _gradientPaintCache ??= new();

        public bool ActiveMarkerReferenceDeclarationCandidate => _activeMarkerReferenceDeclarationCandidate;

        public SvgCascadedStyleFeatureFlags ActiveDocumentCascadedStyleFeatureFlags =>
            _activeDocumentCascadedStyleFeatureFlags;

        public SvgConditionalProcessingFeatureFlags ActiveDocumentConditionalProcessingFeatureFlags =>
            _activeDocumentConditionalProcessingFeatureFlags;

        public bool ActiveDocumentMayContainMarkerReferenceDeclarations => _activeDocumentMayContainMarkerReferenceDeclarations;

        public bool ActiveDocumentMayContainClipPathDeclarations =>
            HasFeatureFlag(_activeDocumentCascadedStyleFeatureFlags, SvgCascadedStyleFeatureFlags.ClipPath);

        public bool ActiveDocumentMayContainMaskDeclarations =>
            HasFeatureFlag(_activeDocumentCascadedStyleFeatureFlags, SvgCascadedStyleFeatureFlags.Mask);

        public bool ActiveDocumentMayContainFilterDeclarations =>
            HasFeatureFlag(_activeDocumentCascadedStyleFeatureFlags, SvgCascadedStyleFeatureFlags.Filter);

        public IDisposable PushContextPaint(SvgVisualElement contextPaintElement, SKRect contextPaintBounds)
        {
            var previousContextPaint = ContextPaint;
            ContextPaint = new SvgSceneContextPaint(contextPaintElement, contextPaintBounds, previousContextPaint);

            return new ContextPaintScope(
                this,
                previousContextPaint);
        }

        public IDisposable PushFragmentViewportSizeOverride(SvgFragment svgFragment, SKSize viewportSize)
        {
            var fragmentViewportSizeOverrides = _fragmentViewportSizeOverrides ??= new Dictionary<SvgFragment, SKSize>();
            var hadPreviousOverride = fragmentViewportSizeOverrides.TryGetValue(svgFragment, out var previousViewportSize);
            fragmentViewportSizeOverrides[svgFragment] = viewportSize;

            return new FragmentViewportSizeOverrideScope(
                this,
                svgFragment,
                hadPreviousOverride,
                previousViewportSize);
        }

        public MarkerReferenceDeclarationScope PushMarkerReferenceDeclarationScope(SvgCascadedStyleFeatureFlags ownFeatureFlags)
        {
            var previousMarkerReferenceDeclarationCandidate = _activeMarkerReferenceDeclarationCandidate;
            var hasOwnMarkerReferenceDeclaration = !previousMarkerReferenceDeclarationCandidate &&
                                                   HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MarkerReference);
            _activeMarkerReferenceDeclarationCandidate = previousMarkerReferenceDeclarationCandidate || hasOwnMarkerReferenceDeclaration;
            _activeDocumentMayContainMarkerReferenceDeclarations |= hasOwnMarkerReferenceDeclaration;
            return new MarkerReferenceDeclarationScope(this, previousMarkerReferenceDeclarationCandidate);
        }

        public bool TryGetFragmentViewportSizeOverride(SvgFragment svgFragment, out SKSize viewportSize)
        {
            if (_fragmentViewportSizeOverrides is null)
            {
                viewportSize = default;
                return false;
            }

            return _fragmentViewportSizeOverrides.TryGetValue(svgFragment, out viewportSize);
        }

        public bool TryEnter(SvgDocument? document, out string? documentKey)
        {
            documentKey = GetDocumentKey(document);
            if (documentKey is not null && !TryEnterDocumentKey(documentKey))
            {
                return false;
            }

            var previousMarkerReferenceState = new MarkerReferenceState(
                _activeMarkerReferenceDocument,
                _activeDocumentCascadedStyleFeatureFlags,
                _activeDocumentConditionalProcessingFeatureFlags,
                _activeMarkerReferenceDeclarationCandidate,
                _activeDocumentMayContainMarkerReferenceDeclarations);
            if (_markerReferenceState.HasValue)
            {
                (_markerReferenceDocumentStack ??= new Stack<MarkerReferenceState>()).Push(_markerReferenceState.GetValueOrDefault());
            }

            _markerReferenceState = previousMarkerReferenceState;
            _activeMarkerReferenceDocument = document;
            _activeDocumentCascadedStyleFeatureFlags = document is null
                ? AllCascadedStyleFeatureFlags
                : document.GetCascadedStyleFeatureFlags(AllCascadedStyleFeatureFlags);
            _activeDocumentConditionalProcessingFeatureFlags = document is null
                ? AllConditionalProcessingFeatureFlags
                : document.GetConditionalProcessingFeatureFlags(AllConditionalProcessingFeatureFlags);
            _activeMarkerReferenceDeclarationCandidate = false;
            _activeDocumentMayContainMarkerReferenceDeclarations = false;
            return true;
        }

        public bool IsActive(SvgDocument? document)
        {
            var documentKey = GetDocumentKey(document);
            if (documentKey is null)
            {
                return false;
            }

            return _activeDocumentKeys is null
                ? string.Equals(_activeDocumentKey, documentKey, StringComparison.Ordinal)
                : _activeDocumentKeys.Contains(documentKey);
        }

        public void Exit(string? documentKey)
        {
            if (documentKey is not null)
            {
                ExitDocumentKey(documentKey);
            }

            if (_activeMarkerReferenceDocument is not null &&
                (_activeDocumentMayContainMarkerReferenceDeclarations || _markerReferenceDeclarationsByDocument is not null))
            {
                (_markerReferenceDeclarationsByDocument ??= new Dictionary<SvgDocument, bool>())[_activeMarkerReferenceDocument] = _activeDocumentMayContainMarkerReferenceDeclarations;
            }

            if (!_markerReferenceState.HasValue)
            {
                _activeMarkerReferenceDocument = null;
                _activeDocumentCascadedStyleFeatureFlags = AllCascadedStyleFeatureFlags;
                _activeDocumentConditionalProcessingFeatureFlags = AllConditionalProcessingFeatureFlags;
                _activeMarkerReferenceDeclarationCandidate = false;
                _activeDocumentMayContainMarkerReferenceDeclarations = false;
                return;
            }

            var previous = _markerReferenceState.GetValueOrDefault();
            _markerReferenceState = _markerReferenceDocumentStack is { Count: > 0 } markerReferenceDocumentStack
                ? markerReferenceDocumentStack.Pop()
                : null;
            _activeMarkerReferenceDocument = previous.Document;
            _activeDocumentCascadedStyleFeatureFlags = previous.CascadedStyleFeatureFlags;
            _activeDocumentConditionalProcessingFeatureFlags = previous.ConditionalProcessingFeatureFlags;
            _activeMarkerReferenceDeclarationCandidate = previous.MarkerReferenceDeclarationCandidate;
            _activeDocumentMayContainMarkerReferenceDeclarations = previous.MayContainMarkerReferenceDeclarations;
        }

        private bool TryEnterDocumentKey(string documentKey)
        {
            if (_activeDocumentKeys is not null)
            {
                return _activeDocumentKeys.Add(documentKey);
            }

            if (_activeDocumentKey is null)
            {
                _activeDocumentKey = documentKey;
                return true;
            }

            if (string.Equals(_activeDocumentKey, documentKey, StringComparison.Ordinal))
            {
                return false;
            }

            _activeDocumentKeys = new HashSet<string>(StringComparer.Ordinal)
            {
                _activeDocumentKey,
                documentKey
            };
            _activeDocumentKey = null;
            return true;
        }

        private void ExitDocumentKey(string documentKey)
        {
            if (_activeDocumentKeys is not null)
            {
                _activeDocumentKeys.Remove(documentKey);
                return;
            }

            if (string.Equals(_activeDocumentKey, documentKey, StringComparison.Ordinal))
            {
                _activeDocumentKey = null;
            }
        }

        public string? GetElementAddressKey(SvgElement? element)
        {
            return _addressKeys.GetOrCreate(element);
        }

        public string? GetChildElementAddressKey(SvgElement parent, int childIndex)
        {
            return _addressKeys.GetOrCreateChild(parent, childIndex);
        }

        public string? GetClipResourceKey(SvgElement? element)
        {
            if (element is null ||
                !IsClipPathApplicableElement(element))
            {
                return null;
            }

            return GetResourceKey<SvgClipPath>(element, GetClipPathReferenceUri(element));
        }

        public string? GetMaskResourceKey(SvgElement element)
            => GetResourceKey<SvgMask>(element, GetReferenceUri(element, "mask"));

        public string? GetFilterResourceKey(SvgVisualElement visualElement)
            => GetResourceKey<Svg.FilterEffects.SvgFilter>(visualElement, SvgSceneFilterContext.GetFilterReferenceUri(visualElement));

        private string? GetResourceKey<T>(SvgElement owner, Uri? uri)
            where T : SvgElement
        {
            var resolvedElement = ResolveReference<T>(owner, uri);
            return resolvedElement is not null &&
                   resolvedElement.PassesConditionalProcessing(DrawAttributes.None)
                ? GetElementAddressKey(resolvedElement)
                : null;
        }

        private T? ResolveReference<T>(SvgElement owner, Uri? uri)
            where T : SvgElement
        {
            if (!TryCreateReferenceCacheKey(owner, uri, out var key))
            {
                return SvgService.GetReference<T>(owner, uri);
            }

            var resolvedReferenceCache = _resolvedReferenceCache ??= new Dictionary<ReferenceCacheKey, SvgElement?>();
            if (!resolvedReferenceCache.TryGetValue(key, out var resolvedElement))
            {
                resolvedElement = SvgService.GetReference<SvgElement>(owner, uri);
                resolvedReferenceCache.Add(key, resolvedElement);
            }
            else
            {
                using var processingScope = SvgProcessingLimits.Enter("reference resolution");
                SvgProcessingLimits.CountReferenceResolution();
            }

            return resolvedElement as T;
        }

        public bool TryGetCachedSolidFillPaint(
            SvgVisualElement visualElement,
            DrawAttributes ignoreAttributes,
            out SKPaint? paint)
        {
            paint = null;

            if (!SvgScenePaintingService.TryCreateSolidFillPaintCacheKey(visualElement, ignoreAttributes, out var key))
            {
                return false;
            }

            var solidFillPaintCache = _solidFillPaintCache ??= new Dictionary<SvgScenePaintingService.SolidFillPaintCacheKey, SKPaint>();
            if (!solidFillPaintCache.TryGetValue(key, out var cachedPaint))
            {
                cachedPaint = SvgScenePaintingService.CreateSolidFillPaint(key);
                solidFillPaintCache[key] = cachedPaint;
            }

            paint = cachedPaint;
            return true;
        }

        public bool MayContainMarkerReferenceDeclarations(SvgElement element)
        {
            var document = element as SvgDocument ?? element.OwnerDocument;
            if (document is null)
            {
                return SubtreeMayContainMarkerReferenceDeclarations(element);
            }

            var markerReferenceDeclarationsByDocument = _markerReferenceDeclarationsByDocument;
            if (markerReferenceDeclarationsByDocument is null ||
                !markerReferenceDeclarationsByDocument.TryGetValue(document, out var mayContainMarkerReferences))
            {
                mayContainMarkerReferences = SubtreeMayContainMarkerReferenceDeclarations(document);
                (_markerReferenceDeclarationsByDocument ??= new Dictionary<SvgDocument, bool>())[document] = mayContainMarkerReferences;
            }

            return mayContainMarkerReferences;
        }

        private static string? GetDocumentKey(SvgDocument? document)
        {
            if (document is null)
            {
                return null;
            }

            if (document.BaseUri is { } baseUri)
            {
                return SvgService.GetImageDocumentUri(baseUri).AbsoluteUri;
            }

            return "instance:" + RuntimeHelpers.GetHashCode(document).ToString(CultureInfo.InvariantCulture);
        }

        private static bool TryCreateReferenceCacheKey(
            SvgElement owner,
            Uri? uri,
            out ReferenceCacheKey key)
        {
            key = default;
            if (uri is null)
            {
                return false;
            }

            var document = owner as SvgDocument ?? owner.OwnerDocument;
            if (document is null)
            {
                return false;
            }

            key = new ReferenceCacheKey(
                document,
                uri.IsAbsoluteUri ? uri.AbsoluteUri : uri.OriginalString);
            return true;
        }

        private readonly struct MarkerReferenceState
        {
            public MarkerReferenceState(
                SvgDocument? document,
                SvgCascadedStyleFeatureFlags cascadedStyleFeatureFlags,
                SvgConditionalProcessingFeatureFlags conditionalProcessingFeatureFlags,
                bool markerReferenceDeclarationCandidate,
                bool mayContainMarkerReferenceDeclarations)
            {
                Document = document;
                CascadedStyleFeatureFlags = cascadedStyleFeatureFlags;
                ConditionalProcessingFeatureFlags = conditionalProcessingFeatureFlags;
                MarkerReferenceDeclarationCandidate = markerReferenceDeclarationCandidate;
                MayContainMarkerReferenceDeclarations = mayContainMarkerReferenceDeclarations;
            }

            public SvgDocument? Document { get; }

            public SvgCascadedStyleFeatureFlags CascadedStyleFeatureFlags { get; }

            public SvgConditionalProcessingFeatureFlags ConditionalProcessingFeatureFlags { get; }

            public bool MarkerReferenceDeclarationCandidate { get; }

            public bool MayContainMarkerReferenceDeclarations { get; }
        }

        private readonly record struct ReferenceCacheKey(SvgDocument Document, string Uri);

        private sealed class ContextPaintScope : IDisposable
        {
            private readonly SvgSceneCompileContext _compileContext;
            private readonly SvgSceneContextPaint? _previousContextPaint;

            public ContextPaintScope(
                SvgSceneCompileContext compileContext,
                SvgSceneContextPaint? previousContextPaint)
            {
                _compileContext = compileContext;
                _previousContextPaint = previousContextPaint;
            }

            public void Dispose()
            {
                _compileContext.ContextPaint = _previousContextPaint;
            }
        }

        private sealed class FragmentViewportSizeOverrideScope : IDisposable
        {
            private readonly SvgSceneCompileContext _compileContext;
            private readonly SvgFragment _svgFragment;
            private readonly bool _hadPreviousOverride;
            private readonly SKSize _previousViewportSize;

            public FragmentViewportSizeOverrideScope(
                SvgSceneCompileContext compileContext,
                SvgFragment svgFragment,
                bool hadPreviousOverride,
                SKSize previousViewportSize)
            {
                _compileContext = compileContext;
                _svgFragment = svgFragment;
                _hadPreviousOverride = hadPreviousOverride;
                _previousViewportSize = previousViewportSize;
            }

            public void Dispose()
            {
                if (_hadPreviousOverride)
                {
                    _compileContext._fragmentViewportSizeOverrides![_svgFragment] = _previousViewportSize;
                }
                else
                {
                    _compileContext._fragmentViewportSizeOverrides!.Remove(_svgFragment);
                }
            }
        }

        public readonly struct MarkerReferenceDeclarationScope : IDisposable
        {
            private readonly SvgSceneCompileContext? _compileContext;
            private readonly bool _previousMarkerReferenceDeclarationCandidate;

            public MarkerReferenceDeclarationScope(
                SvgSceneCompileContext compileContext,
                bool previousMarkerReferenceDeclarationCandidate)
            {
                _compileContext = compileContext;
                _previousMarkerReferenceDeclarationCandidate = previousMarkerReferenceDeclarationCandidate;
            }

            public void Dispose()
            {
                if (_compileContext is not null)
                {
                    _compileContext._activeMarkerReferenceDeclarationCandidate = _previousMarkerReferenceDeclarationCandidate;
                }
            }
        }

    }

    public static bool TryCompile(
        SvgDocument? sourceDocument,
        SKRect cullRect,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        out SvgSceneDocument? sceneDocument)
    {
        return TryCompile(
            sourceDocument,
            cullRect,
            assetLoader,
            ignoreAttributes,
            CreateCompileContext(sourceDocument),
            out sceneDocument);
    }

    public static bool TryMeasureTextBounds(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SKRect geometryBounds)
    {
        if (svgTextBase is null)
        {
            throw new ArgumentNullException(nameof(svgTextBase));
        }

        if (assetLoader is null)
        {
            throw new ArgumentNullException(nameof(assetLoader));
        }

        using var processingScope = SvgProcessingLimits.Enter("text measurement");
        SvgProcessingLimits.ValidateElementTree(svgTextBase);
        return SvgSceneTextCompiler.TryMeasureGeometryBounds(svgTextBase, viewport, assetLoader, out geometryBounds);
    }

    private static bool TryCompile(
        SvgDocument? sourceDocument,
        SKRect cullRect,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgSceneCompileContext compileContext,
        out SvgSceneDocument? sceneDocument)
    {
        using var processingScope = SvgProcessingLimits.Enter("document compilation");
        sceneDocument = null;
        if (sourceDocument is not null)
        {
            SvgProcessingLimits.ValidateElementTree(sourceDocument);
        }

        using var documentFontScope = PushDocumentFonts(sourceDocument, assetLoader);

        if (!TryCompileNodeTree(
                sourceDocument,
                cullRect,
                assetLoader,
                ignoreAttributes,
                compileContext,
                out var rootNode,
                out var effectiveCullRect,
                out var viewport))
        {
            return false;
        }

        sceneDocument = new SvgSceneDocument(
            sourceDocument,
            effectiveCullRect,
            viewport,
            rootNode!,
            assetLoader,
            ignoreAttributes,
            sourceDocument is null
                ? false
                : compileContext.MayContainMarkerReferenceDeclarations(sourceDocument));
        return true;
    }

    internal static bool TryCompileNodeTree(
        SvgDocument? sourceDocument,
        SKRect cullRect,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        out SvgSceneNode? rootNode,
        out SKRect effectiveCullRect,
        out SKRect viewport)
    {
        using var processingScope = SvgProcessingLimits.Enter("document compilation");
        if (sourceDocument is not null)
        {
            SvgProcessingLimits.ValidateElementTree(sourceDocument);
        }

        using var documentFontScope = PushDocumentFonts(sourceDocument, assetLoader);
        return TryCompileNodeTree(
            sourceDocument,
            cullRect,
            assetLoader,
            ignoreAttributes,
            CreateCompileContext(sourceDocument),
            out rootNode,
            out effectiveCullRect,
            out viewport);
    }
}

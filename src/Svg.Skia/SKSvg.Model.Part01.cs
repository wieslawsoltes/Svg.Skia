using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Xml;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

public partial class SKSvg
{

    public SvgParameters? Parameters => _originalParameters;

    public SKSvg()
    {
        Settings = new SKSvgSettings();
        SkiaModel = new SkiaModel(Settings);
        AssetLoader = new SkiaSvgAssetLoader(SkiaModel);
    }

    /// <summary>
    /// Rebuilds the SkiaSharp picture from the current model.
    /// </summary>
    /// <returns>The rebuilt SkiaSharp picture, or null when no model exists.</returns>
    public SkiaSharp.SKPicture? RebuildFromModel()
    {
        var model = Model;
        if (model is null)
        {
            lock (Sync)
            {
                WaitForDrawsLocked();
                _picture?.Dispose();
                _picture = null;
                WireframePicture?.Dispose();
                WireframePicture = null;
            }
            return null;
        }

        using var documentFontScope = PushDocumentFonts(SourceDocument, AssetLoader);
        var rebuilt = SkiaModel.ToSKPicture(model);
        lock (Sync)
        {
            WaitForDrawsLocked();
            if (!ReferenceEquals(Model, model))
            {
                rebuilt?.Dispose();
                return _picture;
            }

            _picture?.Dispose();
            _picture = rebuilt;
            WireframePicture?.Dispose();
            WireframePicture = null;
        }
        return rebuilt;
    }

    /// <summary>
    /// Re-renders the current <see cref="SourceDocument"/> into a fresh model and picture.
    /// Use this after mutating the source DOM rather than the compiled picture model.
    /// </summary>
    /// <returns>The refreshed picture, or <see langword="null"/> when no source document exists.</returns>
    public SkiaSharp.SKPicture? RefreshFromSourceDocument()
    {
        var sourceDocument = SourceDocument;
        if (sourceDocument is null)
        {
            return null;
        }

        // Structural DOM edits can introduce the first clip, filter, mask or stylesheet
        // declaration without passing through an attribute setter on this document.
        sourceDocument.InvalidateComputedStyleCache();
        InvalidateRetainedSceneGraph();
        ClearAnimationRenderState();
        if (AnimationController is { } existingController)
        {
            existingController.RefreshBindings();
            if (!existingController.HasAnimations)
            {
                ReplaceAnimationController(null);
            }
        }
        else if (sourceDocument.Descendants().Any(element => element is SvgAnimationElement))
        {
            // Authoring can add the first animation to a previously static document.
            var controller = new SvgAnimationController(sourceDocument);
            if (controller.HasAnimations)
            {
                ReplaceAnimationController(controller);
            }
            else
            {
                controller.Dispose();
            }
        }

        if (AnimationController is { })
        {
            RefreshCurrentAnimationFrame(bypassThrottle: true);
            return Picture;
        }

        return RenderSvgDocument(sourceDocument);
    }

    /// <summary>
    /// Creates a deep clone of the current <see cref="SKSvg"/>, including model and reload data.
    /// </summary>
    /// <returns>A new <see cref="SKSvg"/> instance with independent state.</returns>
    public SKSvg Clone()
    {
        var clone = new SKSvg();

        Settings.CopyTo(clone.Settings);
        clone.Wireframe = Wireframe;
        clone.IgnoreAttributes = IgnoreAttributes;
        clone.AnimationMinimumRenderInterval = AnimationMinimumRenderInterval;

        clone._originalParameters = _originalParameters;
        clone._originalPath = _originalPath;
        clone._originalBaseUri = _originalBaseUri;
        clone._originalSourceFormat = _originalSourceFormat;

        if (_originalStream is { } originalStream)
        {
            clone._originalStream = new MemoryStream();
            var position = originalStream.Position;
            originalStream.Position = 0;
            originalStream.CopyTo(clone._originalStream);
            clone._originalStream.Position = 0;
            originalStream.Position = position;
        }

        if (Model is { } model)
        {
            clone.Model = model.DeepClone();
        }

        if (SourceDocument?.DeepCopy() is SvgDocument sourceDocumentClone)
        {
            clone.SourceDocument = sourceDocumentClone;

            clone.InitializeJavaScriptRuntime(sourceDocumentClone, executeDocumentScripts: true, dispatchLoadEvent: false);

            if (HasAnimations)
            {
                clone.ReplaceAnimationController(new SvgAnimationController(sourceDocumentClone, AnimationController?.WallclockTimeOrigin));
                clone.SetAnimationTime(AnimationTime);
            }
            else if (clone._javaScriptRuntime?.MutationVersion > 0)
            {
                _ = clone.RenderSvgDocument(sourceDocumentClone);
            }
        }

        clone.InvalidateRetainedSceneGraph();
        return clone;
    }

    public SkiaSharp.SKPicture? Load(System.IO.Stream stream, SvgParameters? parameters = null)
    {
        return LoadSvgInternal(stream, parameters, null);
    }

    public SkiaSharp.SKPicture? Load(System.IO.Stream stream) => Load(stream, null);

    public SkiaSharp.SKPicture? Load(System.IO.Stream stream, SvgParameters? parameters, Uri? baseUri)
    {
        return LoadSvgInternal(stream, parameters, baseUri);
    }

    public SkiaSharp.SKPicture? Load(string? path, SvgParameters? parameters = null)
    {
        return LoadSvgPath(path, parameters);
    }

    public SkiaSharp.SKPicture? Load(string path) => Load(path, null);

    public SkiaSharp.SKPicture? Load(XmlReader reader)
    {
        return LoadSvgReader(reader);
    }

    public SkiaSharp.SKPicture? LoadVectorDrawable(System.IO.Stream stream, SvgParameters? parameters = null)
    {
        return LoadInternal(stream, parameters, null, SourceFormat.VectorDrawable, SvgService.OpenVectorDrawable);
    }

    public SkiaSharp.SKPicture? LoadVectorDrawable(string? path, SvgParameters? parameters = null)
    {
        return LoadPath(path, parameters, SourceFormat.VectorDrawable, SvgService.OpenVectorDrawable);
    }

    public SkiaSharp.SKPicture? LoadVectorDrawable(XmlReader reader)
    {
        return LoadReader(reader, SourceFormat.VectorDrawable, SvgService.OpenVectorDrawable);
    }

    private SkiaSharp.SKPicture? LoadInternal(
        System.IO.Stream stream,
        SvgParameters? parameters,
        Uri? baseUri,
        SourceFormat sourceFormat,
        Func<System.IO.Stream, SvgParameters?, SvgDocument?> loader)
    {
        SvgDocument? svgDocument;
        using var systemColorScope = CreateSystemColorProviderScope();

        if (CacheOriginalStream)
        {
            if (_originalStream != stream)
            {
                _originalStream?.Dispose();
                _originalStream = new System.IO.MemoryStream();
                stream.CopyTo(_originalStream);
            }

            _originalPath = null;
            _originalParameters = parameters;
            _originalBaseUri = baseUri;
            _originalSourceFormat = sourceFormat;
            _originalStream.Position = 0;

            svgDocument = loader(_originalStream, parameters);
        }
        else
        {
            _originalPath = null;
            _originalParameters = parameters;
            _originalBaseUri = baseUri;
            _originalSourceFormat = sourceFormat;
            _originalStream?.Dispose();
            _originalStream = null;
            svgDocument = loader(stream, parameters);
        }

        return LoadSvgDocument(svgDocument, baseUri);
    }

    private SkiaSharp.SKPicture? LoadSvgInternal(System.IO.Stream stream, SvgParameters? parameters, Uri? baseUri)
    {
        SvgDocument? svgDocument;
        using var systemColorScope = CreateSystemColorProviderScope();

        if (CacheOriginalStream)
        {
            if (_originalStream != stream)
            {
                _originalStream?.Dispose();
                _originalStream = new System.IO.MemoryStream();
                stream.CopyTo(_originalStream);
            }

            _originalPath = null;
            _originalParameters = parameters;
            _originalBaseUri = baseUri;
            _originalSourceFormat = SourceFormat.Svg;
            _originalStream.Position = 0;

            svgDocument = SvgService.Open(_originalStream, parameters, Settings.EnableJavaScript);
        }
        else
        {
            _originalPath = null;
            _originalParameters = parameters;
            _originalBaseUri = baseUri;
            _originalSourceFormat = SourceFormat.Svg;
            _originalStream?.Dispose();
            _originalStream = null;
            svgDocument = SvgService.Open(stream, parameters, Settings.EnableJavaScript);
        }

        return LoadSvgDocument(svgDocument, baseUri);
    }

    private SkiaSharp.SKPicture? LoadSvgPath(string? path, SvgParameters? parameters)
    {
        if (path is null)
        {
            return null;
        }

        using var systemColorScope = CreateSystemColorProviderScope();
        _originalPath = path;
        _originalParameters = parameters;
        _originalBaseUri = null;
        _originalSourceFormat = SourceFormat.Svg;
        _originalStream?.Dispose();
        _originalStream = null;

        return LoadSvgDocument(SvgService.Open(path, parameters, Settings.EnableJavaScript));
    }

    private SkiaSharp.SKPicture? LoadSvgReader(XmlReader reader)
    {
        using var systemColorScope = CreateSystemColorProviderScope();
        _originalPath = null;
        _originalParameters = null;
        _originalBaseUri = null;
        _originalSourceFormat = SourceFormat.Svg;
        _originalStream?.Dispose();
        _originalStream = null;

        return LoadSvgDocument(SvgService.Open(reader, Settings.EnableJavaScript));
    }

    private IDisposable? CreateSystemColorProviderScope()
    {
        return Settings.SystemColorProvider is { } provider
            ? SvgSystemColorResolver.PushProvider(provider)
            : null;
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

    private SkiaSharp.SKPicture? LoadPath(
        string? path,
        SvgParameters? parameters,
        SourceFormat sourceFormat,
        Func<string, SvgParameters?, SvgDocument?> loader)
    {
        if (path is null)
        {
            return null;
        }

        _originalPath = path;
        _originalParameters = parameters;
        _originalBaseUri = null;
        _originalSourceFormat = sourceFormat;
        _originalStream?.Dispose();
        _originalStream = null;

        return LoadSvgDocument(loader(path, parameters));
    }

    private SkiaSharp.SKPicture? LoadReader(
        XmlReader reader,
        SourceFormat sourceFormat,
        Func<XmlReader, SvgDocument?> loader)
    {
        _originalPath = null;
        _originalParameters = null;
        _originalBaseUri = null;
        _originalSourceFormat = sourceFormat;
        _originalStream?.Dispose();
        _originalStream = null;

        return LoadSvgDocument(loader(reader));
    }

    private SkiaSharp.SKPicture? LoadSvgDocument(SvgDocument? svgDocument, Uri? baseUri = null)
    {
        using var processingScope = SvgProcessingLimits.Enter("SVG document loading");
        if (svgDocument is null)
        {
            return null;
        }

        // Documents supplied by callers need the same boundary as parsed XML,
        // before animation, script, font, or retained-scene traversals begin.
        SvgProcessingLimits.ValidateElementTree(svgDocument);

        if (AssetLoader is ISvgDocumentFontLoader fontLoader)
        {
            fontLoader.ClearDocumentFonts();
        }

        if (baseUri is { })
        {
            svgDocument.BaseUri = baseUri;
        }

        SourceDocument = svgDocument;
        ClearTextSelectionCore();
        ClearAnimationRenderState();
        ReplaceAnimationController(null);
        InvalidateRetainedSceneGraph();
        _suspendTextSelectionRefresh = true;
        try
        {
            InitializeJavaScriptRuntime(svgDocument);
        }
        finally
        {
            _suspendTextSelectionRefresh = false;
        }

        var animationController = new SvgAnimationController(svgDocument);
        if (animationController.HasAnimations)
        {
            ReplaceAnimationController(animationController);
            _ = RenderAnimationFrame(animationController.EvaluateFrameState(animationController.Clock.CurrentTime), raiseInvalidation: false, bypassThrottle: true);
            return Picture;
        }

        animationController.Dispose();
        ReplaceAnimationController(null);

        return RenderSvgDocument(svgDocument);
    }

    public SkiaSharp.SKPicture? ReLoad(SvgParameters? parameters)
    {
        if (!CacheOriginalStream)
        {
            throw new ArgumentException($"Enable {nameof(CacheOriginalStream)} feature toggle to enable reload feature.");
        }

        string? originalPath;
        System.IO.Stream? originalStream;
        Uri? originalBaseUri;
        SourceFormat originalSourceFormat;

        lock (Sync)
        {
            _originalParameters = parameters;
            originalPath = _originalPath;
            originalStream = _originalStream;
            originalBaseUri = _originalBaseUri;
            originalSourceFormat = _originalSourceFormat;
        }

        Reset();

        if (originalStream == null)
        {
            return originalSourceFormat == SourceFormat.VectorDrawable
                ? LoadVectorDrawable(originalPath, parameters)
                : Load(originalPath, parameters);
        }

        originalStream.Position = 0;

        return originalSourceFormat == SourceFormat.VectorDrawable
            ? LoadInternal(originalStream, parameters, originalBaseUri, SourceFormat.VectorDrawable, SvgService.OpenVectorDrawable)
            : LoadSvgInternal(originalStream, parameters, originalBaseUri);
    }

    public SkiaSharp.SKPicture? FromSvg(string svg)
    {
        using var systemColorScope = CreateSystemColorProviderScope();
        var svgDocument = SvgService.FromSvg(svg, Settings.EnableJavaScript);
        return LoadSvgDocument(svgDocument);
    }

    public SkiaSharp.SKPicture? FromVectorDrawable(string xml)
    {
        var svgDocument = SvgService.FromVectorDrawable(xml);
        return LoadSvgDocument(svgDocument);
    }

    public SkiaSharp.SKPicture? FromSvgDocument(SvgDocument? svgDocument)
    {
        return LoadSvgDocument(svgDocument);
    }

    public void SetAnimationTime(TimeSpan time)
    {
        AnimationController?.Clock.Seek(time);
    }

    public void AdvanceAnimation(TimeSpan delta)
    {
        AnimationController?.Clock.AdvanceBy(delta);
    }

    public void ResetAnimation()
    {
        AnimationController?.Reset();
    }

    public bool BeginAnimationElement(string animationElementId)
    {
        return BeginAnimationElement(animationElementId, TimeSpan.Zero);
    }

    public bool BeginAnimationElement(string animationElementId, TimeSpan offset)
    {
        return TryGetAnimationElement(animationElementId, out var animation) &&
               BeginAnimationElement(animation, offset);
    }

    public bool BeginAnimationElement(SvgAnimationElement animation)
    {
        return BeginAnimationElement(animation, TimeSpan.Zero);
    }

    public bool BeginAnimationElement(SvgAnimationElement? animation, TimeSpan offset)
    {
        return ScheduleAnimationElement(animation, offset, begin: true);
    }

    public bool EndAnimationElement(string animationElementId)
    {
        return EndAnimationElement(animationElementId, TimeSpan.Zero);
    }

    public bool EndAnimationElement(string animationElementId, TimeSpan offset)
    {
        return TryGetAnimationElement(animationElementId, out var animation) &&
               EndAnimationElement(animation, offset);
    }

    public bool EndAnimationElement(SvgAnimationElement animation)
    {
        return EndAnimationElement(animation, TimeSpan.Zero);
    }

    public bool EndAnimationElement(SvgAnimationElement? animation, TimeSpan offset)
    {
        return ScheduleAnimationElement(animation, offset, begin: false);
    }

    public bool NotifyPointerEvent(SvgElement? element, SvgPointerEventType eventType)
    {
        if (!RecordAnimationPointerEvent(element, eventType))
        {
            return false;
        }

        RefreshCurrentAnimationFrame(bypassThrottle: true);
        return true;
    }

    public bool NotifyPointerEvent(SvgElement? element, SvgPointerEventType eventType, TimeSpan presentationTime)
    {
        if (!RecordAnimationPointerEvent(element, eventType, presentationTime))
        {
            return false;
        }

        RefreshCurrentAnimationFrame(bypassThrottle: true);
        return true;
    }

    public bool NotifyAccessKey(string? accessKey)
    {
        if (!RecordAnimationAccessKey(accessKey))
        {
            return false;
        }

        RefreshCurrentAnimationFrame(bypassThrottle: true);
        return true;
    }
}

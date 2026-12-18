// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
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

public partial class SKSvg : IDisposable
{
    private enum SourceFormat
    {
        Svg,
        VectorDrawable
    }

    public static bool CacheOriginalStream { get; set; }

    public static SKSvg CreateFromStream(System.IO.Stream stream, SvgParameters? parameters = null)
    {
        var skSvg = new SKSvg();
        skSvg.Load(stream, parameters);
        return skSvg;
    }

    public static SKSvg CreateFromStream(System.IO.Stream stream) => CreateFromStream(stream, null);

    public static SKSvg CreateFromFile(string path, SvgParameters? parameters = null)
    {
        var skSvg = new SKSvg();
        skSvg.Load(path, parameters);
        return skSvg;
    }

    public static SKSvg CreateFromFile(string path) => CreateFromFile(path, null);

    public static SKSvg CreateFromVectorDrawable(string path, SvgParameters? parameters = null)
    {
        var skSvg = new SKSvg();
        skSvg.LoadVectorDrawable(path, parameters);
        return skSvg;
    }

    public static SKSvg CreateFromVectorDrawable(System.IO.Stream stream, SvgParameters? parameters = null)
    {
        var skSvg = new SKSvg();
        skSvg.LoadVectorDrawable(stream, parameters);
        return skSvg;
    }

    public static SKSvg CreateFromVectorDrawable(XmlReader reader)
    {
        var skSvg = new SKSvg();
        skSvg.LoadVectorDrawable(reader);
        return skSvg;
    }

    public static SKSvg CreateFromXmlReader(XmlReader reader)
    {
        var skSvg = new SKSvg();
        skSvg.Load(reader);
        return skSvg;
    }

    public static SKSvg CreateFromSvg(string svg)
    {
        var skSvg = new SKSvg();
        skSvg.FromSvg(svg);
        return skSvg;
    }

    public static SKSvg CreateFromSvgDocument(SvgDocument svgDocument)
    {
        var skSvg = new SKSvg();
        skSvg.FromSvgDocument(svgDocument);
        return skSvg;
    }

    public static SkiaSharp.SKPicture? ToPicture(SvgFragment svgFragment, SkiaModel skiaModel, ISvgAssetLoader assetLoader)
    {
        using var processingScope = SvgProcessingLimits.Enter("SVG picture creation");
        SvgProcessingLimits.ValidateElementTree(svgFragment);
        using var documentFontScope = PushDocumentFonts(svgFragment as SvgDocument ?? svgFragment.OwnerDocument, assetLoader);
        var picture = SvgSceneRuntime.CreateModel(
            svgFragment,
            assetLoader,
            DrawAttributes.None,
            GetStandaloneViewport(skiaModel.Settings));
        return skiaModel.ToSKPicture(picture);
    }

    public static void Draw(SkiaSharp.SKCanvas skCanvas, SvgFragment svgFragment, SkiaModel skiaModel, ISvgAssetLoader assetLoader)
    {
        using var processingScope = SvgProcessingLimits.Enter("SVG drawing");
        SvgProcessingLimits.ValidateElementTree(svgFragment);
        using var documentFontScope = PushDocumentFonts(svgFragment as SvgDocument ?? svgFragment.OwnerDocument, assetLoader);
        var picture = SvgSceneRuntime.CreateModel(
            svgFragment,
            assetLoader,
            DrawAttributes.None,
            GetStandaloneViewport(skiaModel.Settings));
        if (picture is { })
        {
            skiaModel.Draw(picture, skCanvas);
        }
    }

    public static void Draw(SkiaSharp.SKCanvas skCanvas, string path, SkiaModel skiaModel, ISvgAssetLoader assetLoader)
    {
        var svgDocument = SvgService.Open(path);
        if (svgDocument is { })
        {
            Draw(skCanvas, svgDocument, skiaModel, assetLoader);
        }
    }

    private SvgParameters? _originalParameters;
    private string? _originalPath;
    private System.IO.Stream? _originalStream;
    private Uri? _originalBaseUri;
    private SourceFormat _originalSourceFormat;
    private int _activeDraws;
    private SvgDocument? _animatedDocument;
    private SvgAnimationFrameState? _lastRenderedAnimationFrameState;
    private SvgAnimationFrameState? _pendingAnimationFrameState;
    private TimeSpan _lastRenderedAnimationTime = TimeSpan.MinValue;
    private TimeSpan _animationMinimumRenderInterval;
    private ISKSvgJavaScriptRuntime? _javaScriptRuntime;
    private bool _isDispatchingAnimationTimelineCallbacks;
    private bool _animationTimelineChangedDuringDispatch;
    private TimeSpan? _animationTimelineCallbackTime;
    private readonly List<SvgTextSelectionRange> _textSelections = new();
    private bool _suspendTextSelectionRefresh;

    public object Sync { get; } = new();

    public SKSvgSettings Settings { get; }

    public ISvgAssetLoader AssetLoader { get; }

    public SkiaModel SkiaModel { get; }

    public SKPicture? Model { get; private set; }

    public SvgDocument? SourceDocument { get; private set; }

    public SvgAnimationController? AnimationController { get; private set; }

    public SvgTextSelectionRange[] TextSelections
    {
        get
        {
            lock (Sync)
            {
                return _textSelections.ToArray();
            }
        }
    }

    public bool HasTextSelection
    {
        get
        {
            lock (Sync)
            {
                return _textSelections.Count > 0;
            }
        }
    }

    public bool HasAnimations => AnimationController?.HasAnimations == true;

    public TimeSpan AnimationTime => AnimationController?.Clock.CurrentTime ?? TimeSpan.Zero;

    public TimeSpan AnimationMinimumRenderInterval
    {
        get => _animationMinimumRenderInterval;
        set => _animationMinimumRenderInterval = value < TimeSpan.Zero ? TimeSpan.Zero : value;
    }

    public bool HasPendingAnimationFrame => _pendingAnimationFrameState is not null;

    public int LastAnimationDirtyTargetCount { get; private set; }

    public enum SvgTextSelectionDirection
    {
        None,
        Forward,
        Backward
    }

    public readonly struct SvgTextSelectionRange
    {
        public SvgTextSelectionRange(string? elementId, int charnum, int nchars, IReadOnlyList<SKRect> extents)
            : this(
                elementId,
                elementAddress: null,
                textContentElement: null,
                charnum,
                nchars,
                startCharnum: charnum,
                endCharnum: GetRequestedEndCharnum(charnum, nchars),
                anchorCharnum: charnum,
                focusCharnum: GetRequestedFocusCharnum(charnum, nchars),
                direction: SvgTextSelectionDirection.Forward,
                hasCaret: false,
                caretPosition: default,
                caretExtent: default,
                extents)
        {
        }

        internal SvgTextSelectionRange(string? elementId, string? elementAddress, int charnum, int nchars, IReadOnlyList<SKRect> extents)
            : this(
                elementId,
                elementAddress,
                textContentElement: null,
                charnum,
                nchars,
                startCharnum: charnum,
                endCharnum: GetRequestedEndCharnum(charnum, nchars),
                anchorCharnum: charnum,
                focusCharnum: GetRequestedFocusCharnum(charnum, nchars),
                direction: SvgTextSelectionDirection.Forward,
                hasCaret: false,
                caretPosition: default,
                caretExtent: default,
                extents)
        {
        }

        private SvgTextSelectionRange(
            string? elementId,
            string? elementAddress,
            SvgTextBase? textContentElement,
            int charnum,
            int nchars,
            int startCharnum,
            int endCharnum,
            int anchorCharnum,
            int focusCharnum,
            SvgTextSelectionDirection direction,
            bool hasCaret,
            SKPoint caretPosition,
            SKRect caretExtent,
            IReadOnlyList<SKRect> extents)
        {
            ElementId = elementId;
            ElementAddress = elementAddress;
            TextContentElement = textContentElement;
            Charnum = charnum;
            NChars = nchars;
            StartCharnum = startCharnum;
            EndCharnum = endCharnum;
            AnchorCharnum = anchorCharnum;
            FocusCharnum = focusCharnum;
            Direction = direction;
            HasCaret = hasCaret;
            CaretPosition = caretPosition;
            CaretExtent = caretExtent;
            Extents = CopySelectionExtents(extents);
            VisualExtents = CopySelectionExtentsInVisualOrder(extents);
        }

        public string? ElementId { get; }

        public string? ElementAddress { get; }

        internal SvgTextBase? TextContentElement { get; }

        public int Charnum { get; }

        public int NChars { get; }

        public int StartCharnum { get; }

        public int EndCharnum { get; }

        public int SelectedNChars => Math.Max(0, EndCharnum - StartCharnum);

        public bool IsCollapsed => SelectedNChars == 0 && HasCaret;

        public int AnchorCharnum { get; }

        public int FocusCharnum { get; }

        public SvgTextSelectionDirection Direction { get; }

        public bool HasCaret { get; }

        public SKPoint CaretPosition { get; }

        public SKRect CaretExtent { get; }

        public IReadOnlyList<SKRect> Extents { get; }

        public IReadOnlyList<SKRect> VisualExtents { get; }

        internal static SvgTextSelectionRange Create(
            SvgTextBase textContentElement,
            int charnum,
            int nchars,
            int anchorCharnum,
            int focusCharnum,
            SvgTextSelectionDirection direction,
            SvgSceneTextCompiler.SvgTextContentMetrics metrics,
            IReadOnlyList<SKRect> extents)
        {
            var startCharnum = charnum;
            var endCharnum = GetBoundedEndCharnum(charnum, nchars, metrics.NumberOfChars);
            var hasCaret = TryGetCaretMetadata(metrics, startCharnum, endCharnum, direction, out var caretPosition, out var caretExtent);

            return new SvgTextSelectionRange(
                textContentElement.ID,
                SvgSceneCompiler.TryGetElementAddressKey(textContentElement),
                textContentElement,
                charnum,
                nchars,
                startCharnum,
                endCharnum,
                anchorCharnum,
                focusCharnum,
                direction,
                hasCaret,
                caretPosition,
                caretExtent,
                extents);
        }

        private static IReadOnlyList<SKRect> CopySelectionExtents(IReadOnlyList<SKRect> extents)
        {
            if (extents is null)
            {
                throw new ArgumentNullException(nameof(extents));
            }

            if (extents.Count == 0)
            {
                return Array.Empty<SKRect>();
            }

            var copy = new SKRect[extents.Count];
            for (var i = 0; i < extents.Count; i++)
            {
                copy[i] = extents[i];
            }

            return Array.AsReadOnly(copy);
        }

        private static IReadOnlyList<SKRect> CopySelectionExtentsInVisualOrder(IReadOnlyList<SKRect> extents)
        {
            if (extents is null)
            {
                throw new ArgumentNullException(nameof(extents));
            }

            if (extents.Count == 0)
            {
                return Array.Empty<SKRect>();
            }

            var copy = new SKRect[extents.Count];
            for (var i = 0; i < extents.Count; i++)
            {
                copy[i] = extents[i];
            }

            Array.Sort(copy, CompareSelectionExtentsInVisualOrder);
            return Array.AsReadOnly(copy);
        }

        private static int CompareSelectionExtentsInVisualOrder(SKRect left, SKRect right)
        {
            if (AreSameVisualSelectionLine(left, right))
            {
                return left.Left.CompareTo(right.Left);
            }

            var topComparison = left.Top.CompareTo(right.Top);
            return topComparison != 0 ? topComparison : left.Left.CompareTo(right.Left);
        }

        private static bool AreSameVisualSelectionLine(SKRect left, SKRect right)
        {
            var verticalOverlap = Math.Min(left.Bottom, right.Bottom) - Math.Max(left.Top, right.Top);
            var minHeight = Math.Min(Math.Abs(left.Height), Math.Abs(right.Height));
            return minHeight > 0f && verticalOverlap >= minHeight * 0.5f;
        }

        private static int GetRequestedEndCharnum(int charnum, int nchars)
        {
            if (nchars <= 0)
            {
                return charnum;
            }

            var requestedEnd = (long)charnum + nchars;
            return requestedEnd >= int.MaxValue ? int.MaxValue : (int)requestedEnd;
        }

        private static int GetBoundedEndCharnum(int charnum, int nchars, int numberOfChars)
        {
            if (nchars <= 0)
            {
                return charnum;
            }

            var requestedEnd = (long)charnum + nchars;
            return requestedEnd >= numberOfChars ? numberOfChars : (int)requestedEnd;
        }

        private static int GetRequestedFocusCharnum(int charnum, int nchars)
        {
            return nchars <= 0 ? charnum : GetRequestedEndCharnum(charnum, nchars) - 1;
        }

        private static bool TryGetCaretMetadata(
            SvgSceneTextCompiler.SvgTextContentMetrics metrics,
            int startCharnum,
            int endCharnum,
            SvgTextSelectionDirection direction,
            out SKPoint caretPosition,
            out SKRect caretExtent)
        {
            caretPosition = default;
            caretExtent = default;

            if (metrics.NumberOfChars == 0 ||
                startCharnum < 0 ||
                endCharnum < startCharnum ||
                endCharnum > metrics.NumberOfChars)
            {
                return false;
            }

            if (startCharnum == endCharnum)
            {
                return metrics.TryGetCaretMetadata(startCharnum, out caretPosition, out caretExtent);
            }

            if (direction == SvgTextSelectionDirection.Backward)
            {
                caretPosition = metrics.GetStartPositionOfChar(startCharnum);
                caretExtent = metrics.GetExtentOfChar(startCharnum);
                return true;
            }

            var focusCharnum = endCharnum - 1;
            caretPosition = metrics.GetEndPositionOfChar(focusCharnum);
            caretExtent = metrics.GetExtentOfChar(focusCharnum);
            return true;
        }
    }

    private SkiaSharp.SKPicture? _picture;
    public virtual SkiaSharp.SKPicture? Picture
    {
        get
        {
            SkiaSharp.SKPicture? picture;
            SKPicture? model;
            lock (Sync)
            {
                picture = _picture;
                if (picture is { })
                {
                    return picture;
                }

                model = Model;
                if (model is null)
                {
                    return null;
                }
            }

            using var documentFontScope = PushDocumentFonts(SourceDocument, AssetLoader);
            var newPicture = SkiaModel.ToSKPicture(model);
            if (newPicture is null)
            {
                return null;
            }

            lock (Sync)
            {
                if (!ReferenceEquals(Model, model))
                {
                    newPicture.Dispose();
                    return _picture;
                }

                if (_picture is { } existing)
                {
                    newPicture.Dispose();
                    return existing;
                }

                _picture = newPicture;
                return newPicture;
            }
        }
        protected set => _picture = value;
    }

    public SkiaSharp.SKPicture? WireframePicture { get; protected set; }

    private bool _wireframe;
    public bool Wireframe
    {
        get => _wireframe;
        set
        {
            _wireframe = value;
            ClearWireframePicture();
        }
    }

    private DrawAttributes _ignoreAttributes;
    public DrawAttributes IgnoreAttributes
    {
        get => _ignoreAttributes;
        set => _ignoreAttributes = value;
    }

    public void ClearWireframePicture()
    {
        lock (Sync)
        {
            WaitForDrawsLocked();
            WireframePicture?.Dispose();
            WireframePicture = null;
        }
    }

    public event EventHandler<SKSvgDrawEventArgs>? OnDraw;

    public event EventHandler<SvgAnimationFrameChangedEventArgs>? AnimationInvalidated;

    protected virtual void RaiseOnDraw(SKSvgDrawEventArgs e)
    {
        OnDraw?.Invoke(this, e);
    }

    protected virtual void RaiseAnimationInvalidated(SvgAnimationFrameChangedEventArgs e)
    {
        AnimationInvalidated?.Invoke(this, e);
    }
}

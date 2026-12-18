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

    private readonly record struct AlignedSequentialCompileRun(
        SvgTextBase StyleSource,
        string Text,
        PositionedCodepointPlacement[] Placements,
        IReadOnlyList<string> Codepoints,
        float Advance,
        float BoundaryAdvance);

    private readonly record struct SimplePositionedSequentialCompileRun(
        SvgTextBase StyleSource,
        string Text,
        SKPoint[] Points,
        SKTypeface Typeface,
        SKRect RelativeBounds,
        float Advance,
        float BoundaryAdvance);

    private readonly record struct SimpleScaledTextLengthSequentialCompileRun(
        SvgTextBase StyleSource,
        string Text,
        SKTypeface Typeface,
        float ScaleX,
        SKRect RelativeBounds,
        float Advance);

    private readonly record struct LogicalBidiRun(int StartCharIndex, int Length, SvgTextDirection Direction);

    private readonly record struct TextPathRun(SvgTextBase StyleSource, SvgTextBase TextPathSource, string Text, float Dx, float Dy, float? X, float? Y);

    private readonly record struct InlineSizeTextPathFragment(
        SvgTextPath TextPath,
        TextPathRun[] Runs,
        IReadOnlyList<PathSample> PathSamples,
        bool IsClosedLoop,
        SKRect GeometryBounds,
        float PathOffset,
        float VerticalOffset,
        float AnchorX,
        float BaselineY,
        float FinalX,
        float FinalY,
        float TotalAdvance);

    private enum InlineSizeTextPathFlowRunKind
    {
        Text,
        TextPath
    }

    private readonly record struct InlineSizeTextPathFlowRun(
        InlineSizeTextPathFlowRunKind Kind,
        SvgTextBase StyleSource,
        string Text,
        float Advance,
        SvgTextPath? TextPath = null,
        TextPathRun[]? TextPathRuns = null,
        IReadOnlyList<PathSample>? PathSamples = null,
        bool IsClosedLoop = false,
        SKRect GeometryBounds = default,
        float PathLength = 0f,
        float ResolvedStartOffset = 0f,
        float? SpecifiedLengthOverride = null);

    private readonly record struct InlineSizeTextPathFlowSegment(int[] RunIndexes, float Advance, bool IsWhitespace, bool ForcesLineBreak);

    private readonly record struct InlineSizeTextPathFlowLine(int[] RunIndexes, float Advance, float StartX, float BaselineY);

    private sealed class InlineSizeTextPathFlowLayout
    {
        public InlineSizeTextPathFlowLayout(
            InlineSizeTextPathFlowRun[] runs,
            InlineSizeTextPathFlowLine[] lines,
            float finalX,
            float finalY)
        {
            Runs = runs;
            Lines = lines;
            FinalX = finalX;
            FinalY = finalY;
        }

        public IReadOnlyList<InlineSizeTextPathFlowRun> Runs { get; }

        public IReadOnlyList<InlineSizeTextPathFlowLine> Lines { get; }

        public float FinalX { get; }

        public float FinalY { get; }
    }

    private readonly record struct PositionedTextPathRun(
        SvgTextBase StyleSource,
        string Text,
        PositionedCodepointPlacement[] Placements,
        SKRect FastBounds,
        bool HasFastBounds);

    private readonly record struct DirectTextPathRenderGroup(SKRect GeometryBounds, List<PositionedTextPathRun> Runs);

    private readonly record struct StretchedTextPathRun(SvgTextBase StyleSource, SvgTextBase CommandSource, SvgTextBase FilterSource, string Text, SKPath Path, IReadOnlyList<StretchedTextPathDecorationRun> Decorations);

    private readonly record struct StretchedTextPathDecorationRun(TextDecorationLayer Layer, SKPath Path, SvgTextDecoration Kind);

    private readonly record struct StretchedTextPathCluster(string Text, float NaturalOffset, float NaturalAdvance, SKPath? NaturalPath = null);

    private readonly record struct PositionedCodepointRun(SvgTextBase StyleSource, string Text, PositionedCodepointPlacement[] Placements);

    private struct WrappedTextLengthRunGroup
    {
        public WrappedTextLengthRunGroup(SvgTextBase styleSource, int start, int end, int renderedCount)
        {
            StyleSource = styleSource;
            Start = start;
            End = end;
            CharCount = 0;
            PlacementIndex = 0;
            Placements = new PositionedCodepointPlacement[renderedCount];
        }

        public SvgTextBase StyleSource { get; }

        public int Start { get; }

        public int End { get; }

        public int CharCount { get; private set; }

        public int PlacementIndex { get; private set; }

        public PositionedCodepointPlacement[] Placements { get; }

        public void AddPlacement(int charLength, PositionedCodepointPlacement placement)
        {
            CharCount += charLength;
            Placements[PlacementIndex] = placement;
            PlacementIndex++;
        }
    }

    private sealed class FlattenedCodepointTextList : IReadOnlyList<string>
    {
        private readonly IReadOnlyList<FlattenedTextCodepoint> _codepoints;
        private readonly int _start;
        private readonly int _count;

        public FlattenedCodepointTextList(IReadOnlyList<FlattenedTextCodepoint> codepoints)
            : this(codepoints, 0, codepoints.Count)
        {
        }

        public FlattenedCodepointTextList(IReadOnlyList<FlattenedTextCodepoint> codepoints, int start, int count)
        {
            _codepoints = codepoints;
            _start = start;
            _count = count;
        }

        public int Count => _count;

        public string this[int index]
        {
            get
            {
                if ((uint)index >= (uint)_count)
                {
                    throw new ArgumentOutOfRangeException(nameof(index));
                }

                return _codepoints[_start + index].Codepoint;
            }
        }

        public IEnumerator<string> GetEnumerator()
        {
            var end = _start + _count;
            for (var i = _start; i < end; i++)
            {
                yield return _codepoints[i].Codepoint;
            }
        }

        IEnumerator IEnumerable.GetEnumerator()
        {
            return GetEnumerator();
        }
    }

    private readonly record struct PathSample(SKPoint Point, float Distance, bool StartsSubpath, bool ClosesSubpath);

    private enum TextPathGeometrySourceKind
    {
        InlinePathData,
        ReferencedElement
    }

    private readonly struct TextPathGeometryCacheKey : IEquatable<TextPathGeometryCacheKey>
    {
        private readonly TextPathGeometrySourceKind _sourceKind;
        private readonly object _sourceIdentity;
        private readonly long _geometrySignature;
        private readonly SKMatrix _transform;
        private readonly SvgTextPathSide _side;
        private readonly float _samplingScale;
        private readonly float _viewportLeft;
        private readonly float _viewportTop;
        private readonly float _viewportRight;
        private readonly float _viewportBottom;
        private readonly int _hashCode;

        public TextPathGeometryCacheKey(
            TextPathGeometrySourceKind sourceKind,
            object sourceIdentity,
            long geometrySignature,
            SKMatrix transform,
            SvgTextPathSide side,
            float samplingScale,
            SKRect viewport)
        {
            _sourceKind = sourceKind;
            _sourceIdentity = sourceIdentity;
            _geometrySignature = geometrySignature;
            _transform = transform;
            _side = side;
            _samplingScale = samplingScale;
            _viewportLeft = viewport.Left;
            _viewportTop = viewport.Top;
            _viewportRight = viewport.Right;
            _viewportBottom = viewport.Bottom;
            _hashCode = CreateHashCode(
                sourceKind,
                sourceIdentity,
                geometrySignature,
                transform,
                side,
                samplingScale,
                viewport);
        }

        public bool Equals(TextPathGeometryCacheKey other)
        {
            return _sourceKind == other._sourceKind &&
                   ReferenceEquals(_sourceIdentity, other._sourceIdentity) &&
                   _geometrySignature == other._geometrySignature &&
                   SvgSceneTextCompiler.MatrixEquals(_transform, other._transform) &&
                   _side == other._side &&
                   _samplingScale == other._samplingScale &&
                   _viewportLeft == other._viewportLeft &&
                   _viewportTop == other._viewportTop &&
                   _viewportRight == other._viewportRight &&
                   _viewportBottom == other._viewportBottom;
        }

        public override bool Equals(object? obj) => obj is TextPathGeometryCacheKey other && Equals(other);

        public override int GetHashCode() => _hashCode;

        private static int CreateHashCode(
            TextPathGeometrySourceKind sourceKind,
            object sourceIdentity,
            long geometrySignature,
            SKMatrix transform,
            SvgTextPathSide side,
            float samplingScale,
            SKRect viewport)
        {
            var hash = 17;
            hash = SvgSceneTextCompiler.CombineHash(hash, (int)sourceKind);
            hash = SvgSceneTextCompiler.CombineHash(hash, RuntimeHelpers.GetHashCode(sourceIdentity));
            hash = SvgSceneTextCompiler.CombineHash(hash, geometrySignature.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, transform.ScaleX.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, transform.SkewX.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, transform.TransX.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, transform.SkewY.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, transform.ScaleY.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, transform.TransY.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, transform.Persp0.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, transform.Persp1.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, transform.Persp2.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, (int)side);
            hash = SvgSceneTextCompiler.CombineHash(hash, samplingScale.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, viewport.Left.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, viewport.Top.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, viewport.Right.GetHashCode());
            hash = SvgSceneTextCompiler.CombineHash(hash, viewport.Bottom.GetHashCode());
            return hash;
        }
    }

    private sealed class TextPathGeometryCacheEntry
    {
        public TextPathGeometryCacheEntry(
            SvgPath? svgPath,
            SKPath skPath,
            SKRect geometryBounds,
            List<PathSample> pathSamples,
            float pathLength,
            bool isClosedLoop)
        {
            SvgPath = svgPath;
            SkPath = skPath;
            GeometryBounds = geometryBounds;
            PathSamples = pathSamples;
            PathLength = pathLength;
            IsClosedLoop = isClosedLoop;
        }

        public SvgPath? SvgPath { get; }

        public SKPath SkPath { get; }

        public SKRect GeometryBounds { get; }

        public List<PathSample> PathSamples { get; }

        public float PathLength { get; }

        public bool IsClosedLoop { get; }
    }

    private readonly struct FallbackCodepointCacheKey : IEquatable<FallbackCodepointCacheKey>
    {
        public FallbackCodepointCacheKey(SvgTextBase svgTextBase, string text, SKPaint paint)
        {
            Text = text;
            FontFamily = svgTextBase.FontFamily;
            FontVariant = svgTextBase.FontVariant;
            Style = paint.Style;
            IsAntialias = paint.IsAntialias;
            IsDither = paint.IsDither;
            StrokeWidth = paint.StrokeWidth;
            StrokeCap = paint.StrokeCap;
            StrokeJoin = paint.StrokeJoin;
            StrokeMiter = paint.StrokeMiter;
            IsStrokeNonScaling = paint.IsStrokeNonScaling;
            TextSize = paint.TextSize;
            TextAlign = paint.TextAlign;
            LcdRenderText = paint.LcdRenderText;
            SubpixelText = paint.SubpixelText;
            TextEncoding = paint.TextEncoding;
            FontFeatureSettings = paint.FontFeatureSettings;
            FontKerning = paint.FontKerning;
            FontVariantLigatures = paint.FontVariantLigatures;
            Color = paint.Color;
            Shader = paint.Shader;
            ColorFilter = paint.ColorFilter;
            ImageFilter = paint.ImageFilter;
            PathEffect = paint.PathEffect;
            BlendMode = paint.BlendMode;
            FilterQuality = paint.FilterQuality;

            if (paint.Typeface is { } typeface)
            {
                HasTypeface = true;
                TypefaceFamilyName = typeface.FamilyName;
                TypefaceWeight = typeface.FontWeight;
                TypefaceWidth = typeface.FontWidth;
                TypefaceSlant = typeface.FontSlant;
            }
            else
            {
                HasTypeface = false;
                TypefaceFamilyName = null;
                TypefaceWeight = default;
                TypefaceWidth = default;
                TypefaceSlant = default;
            }
        }

        private string Text { get; }
        private string? FontFamily { get; }
        private SvgFontVariant FontVariant { get; }
        private SKPaintStyle Style { get; }
        private bool IsAntialias { get; }
        private bool IsDither { get; }
        private float StrokeWidth { get; }
        private SKStrokeCap StrokeCap { get; }
        private SKStrokeJoin StrokeJoin { get; }
        private float StrokeMiter { get; }
        private bool IsStrokeNonScaling { get; }
        private float TextSize { get; }
        private SKTextAlign TextAlign { get; }
        private bool LcdRenderText { get; }
        private bool SubpixelText { get; }
        private SKTextEncoding TextEncoding { get; }
        private string? FontFeatureSettings { get; }
        private string? FontKerning { get; }
        private string? FontVariantLigatures { get; }
        private SKColor? Color { get; }
        private SKShader? Shader { get; }
        private SKColorFilter? ColorFilter { get; }
        private SKImageFilter? ImageFilter { get; }
        private SKPathEffect? PathEffect { get; }
        private SKBlendMode BlendMode { get; }
        private SKFilterQuality FilterQuality { get; }
        private bool HasTypeface { get; }
        private string? TypefaceFamilyName { get; }
        private SKFontStyleWeight TypefaceWeight { get; }
        private SKFontStyleWidth TypefaceWidth { get; }
        private SKFontStyleSlant TypefaceSlant { get; }

        public bool Equals(FallbackCodepointCacheKey other)
        {
            return string.Equals(Text, other.Text, StringComparison.Ordinal) &&
                   string.Equals(FontFamily, other.FontFamily, StringComparison.Ordinal) &&
                   FontVariant == other.FontVariant &&
                   Style == other.Style &&
                   IsAntialias == other.IsAntialias &&
                   IsDither == other.IsDither &&
                   StrokeWidth.Equals(other.StrokeWidth) &&
                   StrokeCap == other.StrokeCap &&
                   StrokeJoin == other.StrokeJoin &&
                   StrokeMiter.Equals(other.StrokeMiter) &&
                   IsStrokeNonScaling == other.IsStrokeNonScaling &&
                   TextSize.Equals(other.TextSize) &&
                   TextAlign == other.TextAlign &&
                   LcdRenderText == other.LcdRenderText &&
                   SubpixelText == other.SubpixelText &&
                   TextEncoding == other.TextEncoding &&
                   string.Equals(FontFeatureSettings, other.FontFeatureSettings, StringComparison.Ordinal) &&
                   string.Equals(FontKerning, other.FontKerning, StringComparison.Ordinal) &&
                   string.Equals(FontVariantLigatures, other.FontVariantLigatures, StringComparison.Ordinal) &&
                   Color.Equals(other.Color) &&
                   ReferenceEquals(Shader, other.Shader) &&
                   ReferenceEquals(ColorFilter, other.ColorFilter) &&
                   ReferenceEquals(ImageFilter, other.ImageFilter) &&
                   ReferenceEquals(PathEffect, other.PathEffect) &&
                   BlendMode == other.BlendMode &&
                   FilterQuality == other.FilterQuality &&
                   HasTypeface == other.HasTypeface &&
                   string.Equals(TypefaceFamilyName, other.TypefaceFamilyName, StringComparison.Ordinal) &&
                   TypefaceWeight == other.TypefaceWeight &&
                   TypefaceWidth == other.TypefaceWidth &&
                   TypefaceSlant == other.TypefaceSlant;
        }

        public override bool Equals(object? obj)
        {
            return obj is FallbackCodepointCacheKey other && Equals(other);
        }

        public override int GetHashCode()
        {
            unchecked
            {
                var hash = StringComparer.Ordinal.GetHashCode(Text);
                hash = (hash * 397) ^ (FontFamily is null ? 0 : StringComparer.Ordinal.GetHashCode(FontFamily));
                hash = (hash * 397) ^ (int)FontVariant;
                hash = (hash * 397) ^ (int)Style;
                hash = (hash * 397) ^ (IsAntialias ? 1 : 0);
                hash = (hash * 397) ^ (IsDither ? 1 : 0);
                hash = (hash * 397) ^ StrokeWidth.GetHashCode();
                hash = (hash * 397) ^ (int)StrokeCap;
                hash = (hash * 397) ^ (int)StrokeJoin;
                hash = (hash * 397) ^ StrokeMiter.GetHashCode();
                hash = (hash * 397) ^ (IsStrokeNonScaling ? 1 : 0);
                hash = (hash * 397) ^ TextSize.GetHashCode();
                hash = (hash * 397) ^ (int)TextAlign;
                hash = (hash * 397) ^ (LcdRenderText ? 1 : 0);
                hash = (hash * 397) ^ (SubpixelText ? 1 : 0);
                hash = (hash * 397) ^ (int)TextEncoding;
                hash = (hash * 397) ^ (FontFeatureSettings is null ? 0 : StringComparer.Ordinal.GetHashCode(FontFeatureSettings));
                hash = (hash * 397) ^ (FontKerning is null ? 0 : StringComparer.Ordinal.GetHashCode(FontKerning));
                hash = (hash * 397) ^ (FontVariantLigatures is null ? 0 : StringComparer.Ordinal.GetHashCode(FontVariantLigatures));
                hash = (hash * 397) ^ Color.GetHashCode();
                hash = (hash * 397) ^ (Shader is null ? 0 : RuntimeHelpers.GetHashCode(Shader));
                hash = (hash * 397) ^ (ColorFilter is null ? 0 : RuntimeHelpers.GetHashCode(ColorFilter));
                hash = (hash * 397) ^ (ImageFilter is null ? 0 : RuntimeHelpers.GetHashCode(ImageFilter));
                hash = (hash * 397) ^ (PathEffect is null ? 0 : RuntimeHelpers.GetHashCode(PathEffect));
                hash = (hash * 397) ^ (int)BlendMode;
                hash = (hash * 397) ^ (int)FilterQuality;
                hash = (hash * 397) ^ (HasTypeface ? 1 : 0);
                hash = (hash * 397) ^ (TypefaceFamilyName is null ? 0 : StringComparer.Ordinal.GetHashCode(TypefaceFamilyName));
                hash = (hash * 397) ^ (int)TypefaceWeight;
                hash = (hash * 397) ^ (int)TypefaceWidth;
                hash = (hash * 397) ^ (int)TypefaceSlant;
                return hash;
            }
        }
    }

    private sealed class FallbackCodepointResolver
    {
        private readonly Dictionary<FallbackCodepointCacheKey, ResolvedFallbackCodepoint> _cache = new();
        private readonly object _lock = new();

        public bool TryGet(SvgTextBase svgTextBase, string codepoint, SKPaint paint, out ResolvedFallbackCodepoint resolved)
        {
            lock (_lock)
            {
                return _cache.TryGetValue(new FallbackCodepointCacheKey(svgTextBase, codepoint, paint), out resolved);
            }
        }

        public ResolvedFallbackCodepoint Resolve(
            SvgTextBase svgTextBase,
            string codepoint,
            SKPaint paint,
            ISvgAssetLoader assetLoader)
        {
            var key = new FallbackCodepointCacheKey(svgTextBase, codepoint, paint);
            lock (_lock)
            {
                if (_cache.TryGetValue(key, out var resolved))
                {
                    return resolved;
                }
            }

            var resolvedFallback = ResolveFallbackCodepoint(svgTextBase, codepoint, paint, assetLoader);
            lock (_lock)
            {
                _cache[key] = resolvedFallback;
                if (_cache.Count > FallbackCodepointCacheLimit)
                {
                    _cache.Clear();
                    _cache[key] = resolvedFallback;
                }
            }

            return resolvedFallback;
        }

        public ResolvedFallbackCodepoint ResolveWithLocalBounds(
            SvgTextBase svgTextBase,
            string codepoint,
            SKPaint paint,
            ISvgAssetLoader assetLoader)
        {
            var key = new FallbackCodepointCacheKey(svgTextBase, codepoint, paint);
            lock (_lock)
            {
                if (_cache.TryGetValue(key, out var resolved) && resolved.HasLocalBounds)
                {
                    return resolved;
                }

                if (_cache.TryGetValue(key, out resolved))
                {
                    var resolvedWithBounds = AddLocalBounds(resolved, assetLoader);
                    _cache[key] = resolvedWithBounds;
                    return resolvedWithBounds;
                }
            }

            var resolvedFallback = AddLocalBounds(ResolveFallbackCodepoint(svgTextBase, codepoint, paint, assetLoader), assetLoader);
            lock (_lock)
            {
                _cache[key] = resolvedFallback;
                if (_cache.Count > FallbackCodepointCacheLimit)
                {
                    _cache.Clear();
                    _cache[key] = resolvedFallback;
                }
            }

            return resolvedFallback;
        }
    }

    private static FallbackCodepointResolver GetFallbackCodepointResolver(SvgTextBase svgTextBase)
    {
        return svgTextBase.OwnerDocument is { } ownerDocument
            ? s_fallbackCodepointResolvers.GetValue(ownerDocument, static _ => new FallbackCodepointResolver())
            : new FallbackCodepointResolver();
    }

    private static ResolvedFallbackCodepoint AddLocalBounds(ResolvedFallbackCodepoint resolved, ISvgAssetLoader assetLoader)
    {
        return TryGetRenderedTextLocalBounds(resolved.Text, resolved.Paint, assetLoader, out var localBounds)
            ? resolved with { LocalBounds = localBounds, HasLocalBounds = true }
            : resolved;
    }
}

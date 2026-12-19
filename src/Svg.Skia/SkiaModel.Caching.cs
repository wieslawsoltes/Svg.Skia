// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.Skia.TypefaceProviders;

namespace Svg.Skia;

public partial class SkiaModel
{
    private const int TypefaceCacheLimit = 512;
    private const int ResolvedTypefaceCacheLimit = 512;
    private const int NativePathValueCacheLimit = 128;
    private const int ShapedTextLayoutCacheLimit = 1024;
    private const int ShapedTextLayoutCacheMaxTextLength = 8;
    private const int PositionedTextCacheRefTrimThreshold = 1024;
    private const int RevisionVisitedSetRetainLimit = 256;

    [ThreadStatic]
    private static HashSet<object>? s_revisionVisitedSet;

    private sealed class PictureReferenceEqualityComparer : IEqualityComparer<ShimSkiaSharp.SKPicture>
    {
        public static readonly PictureReferenceEqualityComparer Instance = new();

        public bool Equals(ShimSkiaSharp.SKPicture? x, ShimSkiaSharp.SKPicture? y) => ReferenceEquals(x, y);

        public int GetHashCode(ShimSkiaSharp.SKPicture obj) => RuntimeHelpers.GetHashCode(obj);
    }

    private sealed class ObjectReferenceEqualityComparer<T> : IEqualityComparer<T>
        where T : class
    {
        public static readonly ObjectReferenceEqualityComparer<T> Instance = new();

        public bool Equals(T? x, T? y) => ReferenceEquals(x, y);

        public int GetHashCode(T obj) => RuntimeHelpers.GetHashCode(obj);
    }

    /// <summary>
    /// Revision fingerprint: keyed SipHash-1-3 over the 32-bit hashes of the added values, with a per-process random
    /// key. The former <c>(h * 397) ^ x</c> combiner admitted constructible, key-independent collisions (flipping bit 31
    /// of two consecutive values cancels), so crafted content could validate a stale native object; with a secret key
    /// a collision cannot be built offline and only occurs by chance (2^-32 per comparison).
    /// </summary>
    private struct RevisionBuilder
    {
        private static readonly ulong s_key0;
        private static readonly ulong s_key1;

        private ulong _v0;
        private ulong _v1;
        private ulong _v2;
        private ulong _v3;
        private ulong _pending;
        private int _words;
        private bool _initialized;

        static RevisionBuilder()
        {
            // Guid.NewGuid draws from the platform's secure random source on every target (desktop, mobile, WASM).
            var key = Guid.NewGuid().ToByteArray();

            s_key0 = BitConverter.ToUInt64(key, 0);
            s_key1 = BitConverter.ToUInt64(key, 8);
        }

        public void Add<T>(T value)
        {
            if (value is double d)
            {
                var bits = BitConverter.DoubleToInt64Bits(d);
                AddWord(unchecked((uint)bits));
                AddWord(unchecked((uint)(bits >> 32)));
                return;
            }

            if (value is long l)
            {
                AddWord(unchecked((uint)l));
                AddWord(unchecked((uint)(l >> 32)));
                return;
            }

            if (value is ulong u)
            {
                AddWord(unchecked((uint)u));
                AddWord(unchecked((uint)(u >> 32)));
                return;
            }

            AddWord(unchecked((uint)EqualityComparer<T>.Default.GetHashCode(value!)));
        }

        public int ToRevision()
        {
            EnsureInitialized();
            var last = ((ulong)(uint)(_words * 4) << 56) | ((_words & 1) == 1 ? _pending : 0UL);
            var v0 = _v0;
            var v1 = _v1;
            var v2 = _v2;
            var v3 = _v3 ^ last;
            Round(ref v0, ref v1, ref v2, ref v3);
            v0 ^= last;
            v2 ^= 0xff;
            Round(ref v0, ref v1, ref v2, ref v3);
            Round(ref v0, ref v1, ref v2, ref v3);
            Round(ref v0, ref v1, ref v2, ref v3);
            var hash = v0 ^ v1 ^ v2 ^ v3;
            return unchecked((int)(hash ^ (hash >> 32)));
        }

        private void AddWord(uint word)
        {
            EnsureInitialized();
            if ((_words & 1) == 0)
            {
                _pending = word;
            }
            else
            {
                var m = _pending | ((ulong)word << 32);
                _v3 ^= m;
                Round(ref _v0, ref _v1, ref _v2, ref _v3);
                _v0 ^= m;
            }

            _words++;
        }

        private void EnsureInitialized()
        {
            if (_initialized)
            {
                return;
            }

            _v0 = s_key0 ^ 0x736f6d6570736575UL;
            _v1 = s_key1 ^ 0x646f72616e646f6dUL;
            _v2 = s_key0 ^ 0x6c7967656e657261UL;
            _v3 = s_key1 ^ 0x7465646279746573UL;
            _initialized = true;
        }

        private static ulong RotateLeft(ulong value, int count) => (value << count) | (value >> (64 - count));

        private static void Round(ref ulong v0, ref ulong v1, ref ulong v2, ref ulong v3)
        {
            unchecked
            {
                v0 += v1;
                v1 = RotateLeft(v1, 13);
                v1 ^= v0;
                v0 = RotateLeft(v0, 32);
                v2 += v3;
                v3 = RotateLeft(v3, 16);
                v3 ^= v2;
                v0 += v3;
                v3 = RotateLeft(v3, 21);
                v3 ^= v0;
                v2 += v1;
                v1 = RotateLeft(v1, 17);
                v1 ^= v2;
                v2 = RotateLeft(v2, 32);
            }
        }
    }

    private readonly struct RevisionVisitedSetLease : IDisposable
    {
        public RevisionVisitedSetLease(HashSet<object> visited)
        {
            Visited = visited;
        }

        public HashSet<object> Visited { get; }

        public void Dispose()
        {
            if (Visited.Count > RevisionVisitedSetRetainLimit)
            {
                Visited.Clear();
                return;
            }

            Visited.Clear();
            s_revisionVisitedSet = Visited;
        }
    }

    private readonly struct TypefaceKey : IEquatable<TypefaceKey>
    {
        public TypefaceKey(
            string? familyName,
            SkiaSharp.SKFontStyleWeight weight,
            SkiaSharp.SKFontStyleWidth width,
            SkiaSharp.SKFontStyleSlant slant)
        {
            FamilyName = familyName;
            Weight = weight;
            Width = width;
            Slant = slant;
        }

        public string? FamilyName { get; }
        public SkiaSharp.SKFontStyleWeight Weight { get; }
        public SkiaSharp.SKFontStyleWidth Width { get; }
        public SkiaSharp.SKFontStyleSlant Slant { get; }

        public bool Equals(TypefaceKey other)
        {
            return string.Equals(FamilyName, other.FamilyName, StringComparison.Ordinal)
                && Weight == other.Weight
                && Width == other.Width
                && Slant == other.Slant;
        }

        public override bool Equals(object? obj)
        {
            return obj is TypefaceKey other && Equals(other);
        }

        public override int GetHashCode()
        {
            unchecked
            {
                var hash = FamilyName?.GetHashCode() ?? 0;
                hash = (hash * 397) ^ (int)Weight;
                hash = (hash * 397) ^ (int)Width;
                hash = (hash * 397) ^ (int)Slant;
                return hash;
            }
        }
    }

    private readonly struct TypefaceResolution
    {
        public TypefaceResolution(SkiaSharp.SKTypeface typeface, bool suppressSyntheticBold)
        {
            Typeface = typeface;
            SuppressSyntheticBold = suppressSyntheticBold;
        }

        public SkiaSharp.SKTypeface Typeface { get; }
        public bool SuppressSyntheticBold { get; }
    }

    private readonly struct FontSignature : IEquatable<FontSignature>
    {
        public FontSignature(SkiaSharp.SKFont font)
        {
            TypefaceHandle = font.Typeface?.Handle ?? IntPtr.Zero;
            Size = font.Size;
            ScaleX = font.ScaleX;
            SkewX = font.SkewX;
            Edging = font.Edging;
            Subpixel = font.Subpixel;
            Embolden = font.Embolden;
        }

        public IntPtr TypefaceHandle { get; }
        public float Size { get; }
        public float ScaleX { get; }
        public float SkewX { get; }
        public SkiaSharp.SKFontEdging Edging { get; }
        public bool Subpixel { get; }
        public bool Embolden { get; }

        public bool Equals(FontSignature other)
        {
            return TypefaceHandle == other.TypefaceHandle
                && Size.Equals(other.Size)
                && ScaleX.Equals(other.ScaleX)
                && SkewX.Equals(other.SkewX)
                && Edging == other.Edging
                && Subpixel == other.Subpixel
                && Embolden == other.Embolden;
        }

        public override bool Equals(object? obj)
        {
            return obj is FontSignature other && Equals(other);
        }

        public override int GetHashCode()
        {
            unchecked
            {
                var hash = TypefaceHandle.GetHashCode();
                hash = (hash * 397) ^ Size.GetHashCode();
                hash = (hash * 397) ^ ScaleX.GetHashCode();
                hash = (hash * 397) ^ SkewX.GetHashCode();
                hash = (hash * 397) ^ Edging.GetHashCode();
                hash = (hash * 397) ^ Subpixel.GetHashCode();
                hash = (hash * 397) ^ Embolden.GetHashCode();
                return hash;
            }
        }
    }

    private readonly struct SmallPolyPathCacheKey : IEquatable<SmallPolyPathCacheKey>
    {
        public const int MaxPointCount = 4;

        public SmallPolyPathCacheKey(SKPathFillType fillType, bool close, IList<SKPoint> points)
        {
            FillType = fillType;
            Close = close;
            Count = points.Count;
            X0 = points[0].X;
            Y0 = points[0].Y;
            X1 = points[1].X;
            Y1 = points[1].Y;
            X2 = points[2].X;
            Y2 = points[2].Y;
            X3 = Count > 3 ? points[3].X : 0f;
            Y3 = Count > 3 ? points[3].Y : 0f;
        }

        public SKPathFillType FillType { get; }
        public bool Close { get; }
        public int Count { get; }
        public float X0 { get; }
        public float Y0 { get; }
        public float X1 { get; }
        public float Y1 { get; }
        public float X2 { get; }
        public float Y2 { get; }
        public float X3 { get; }
        public float Y3 { get; }

        public bool Equals(SmallPolyPathCacheKey other)
        {
            return FillType == other.FillType
                && Close == other.Close
                && Count == other.Count
                && X0.Equals(other.X0)
                && Y0.Equals(other.Y0)
                && X1.Equals(other.X1)
                && Y1.Equals(other.Y1)
                && X2.Equals(other.X2)
                && Y2.Equals(other.Y2)
                && X3.Equals(other.X3)
                && Y3.Equals(other.Y3);
        }

        public override bool Equals(object? obj)
        {
            return obj is SmallPolyPathCacheKey other && Equals(other);
        }

        public override int GetHashCode()
        {
            unchecked
            {
                var hash = (int)FillType;
                hash = (hash * 397) ^ Close.GetHashCode();
                hash = (hash * 397) ^ Count;
                hash = (hash * 397) ^ X0.GetHashCode();
                hash = (hash * 397) ^ Y0.GetHashCode();
                hash = (hash * 397) ^ X1.GetHashCode();
                hash = (hash * 397) ^ Y1.GetHashCode();
                hash = (hash * 397) ^ X2.GetHashCode();
                hash = (hash * 397) ^ Y2.GetHashCode();
                hash = (hash * 397) ^ X3.GetHashCode();
                hash = (hash * 397) ^ Y3.GetHashCode();
                return hash;
            }
        }
    }

    private sealed class PositionedTextCache
    {
        public PositionedTextCache(FontSignature signature, SkiaSharp.SKTextBlob textBlob)
        {
            Signature = signature;
            TextBlob = textBlob;
        }

        public FontSignature Signature { get; }
        public SkiaSharp.SKTextBlob TextBlob { get; }
    }

    private readonly struct ShapedTextSignature : IEquatable<ShapedTextSignature>
    {
        public ShapedTextSignature(
            FontSignature font,
            string? fontFeatureSettings,
            string? fontKerning,
            string? fontVariantLigatures)
        {
            Font = font;
            FontFeatureSettings = fontFeatureSettings;
            FontKerning = fontKerning;
            FontVariantLigatures = fontVariantLigatures;
        }

        public FontSignature Font { get; }
        public string? FontFeatureSettings { get; }
        public string? FontKerning { get; }
        public string? FontVariantLigatures { get; }

        public bool Equals(ShapedTextSignature other)
        {
            return Font.Equals(other.Font) &&
                   string.Equals(FontFeatureSettings, other.FontFeatureSettings, StringComparison.Ordinal) &&
                   string.Equals(FontKerning, other.FontKerning, StringComparison.Ordinal) &&
                   string.Equals(FontVariantLigatures, other.FontVariantLigatures, StringComparison.Ordinal);
        }

        public override bool Equals(object? obj)
        {
            return obj is ShapedTextSignature other && Equals(other);
        }

        public override int GetHashCode()
        {
            unchecked
            {
                var hash = Font.GetHashCode();
                hash = (hash * 397) ^ (FontFeatureSettings?.GetHashCode() ?? 0);
                hash = (hash * 397) ^ (FontKerning?.GetHashCode() ?? 0);
                hash = (hash * 397) ^ (FontVariantLigatures?.GetHashCode() ?? 0);
                return hash;
            }
        }
    }

    private sealed class ShapedTextCache
    {
        public ShapedTextCache(ShapedTextSignature signature, SkiaSharp.SKTextBlob textBlob, float width)
        {
            Signature = signature;
            TextBlob = textBlob;
            Width = width;
        }

        public ShapedTextSignature Signature { get; }
        public SkiaSharp.SKTextBlob TextBlob { get; }
        public float Width { get; }
    }

    private readonly struct ShapedTextLayoutCacheKey : IEquatable<ShapedTextLayoutCacheKey>
    {
        public ShapedTextLayoutCacheKey(string text, ShapedTextSignature signature)
        {
            Text = text;
            Signature = signature;
        }

        public string Text { get; }
        public ShapedTextSignature Signature { get; }

        public bool Equals(ShapedTextLayoutCacheKey other)
        {
            return string.Equals(Text, other.Text, StringComparison.Ordinal) &&
                   Signature.Equals(other.Signature);
        }

        public override bool Equals(object? obj)
        {
            return obj is ShapedTextLayoutCacheKey other && Equals(other);
        }

        public override int GetHashCode()
        {
            unchecked
            {
                return (StringComparer.Ordinal.GetHashCode(Text) * 397) ^ Signature.GetHashCode();
            }
        }
    }

    private sealed class NativePaintCacheEntry
    {
        public NativePaintCacheEntry(int version, SkiaSharp.SKPaint paint)
        {
            Version = version;
            Paint = paint;
        }

        public int Version { get; }
        public SkiaSharp.SKPaint Paint { get; }
    }

    private sealed class NativePathCacheEntry
    {
        public NativePathCacheEntry(int revision, SkiaSharp.SKPath path)
        {
            Revision = revision;
            Path = path;
        }

        public int Revision { get; }
        public SkiaSharp.SKPath Path { get; }
    }

    private sealed class NativeImageCacheEntry
    {
        public NativeImageCacheEntry(ShimSkiaSharp.SKImage source, SkiaSharp.SKImage image)
        {
            Version = source.Version;
            Data = source.Data;
            Snapshot = source.Data is { } data ? (byte[])data.Clone() : null;
            Image = image;
        }

        public int Version { get; }
        public byte[]? Data { get; }

        /// <summary>A copy of the encoded bytes the native image was made from (small next to the decoded image).</summary>
        public byte[]? Snapshot { get; }
        public SkiaSharp.SKImage Image { get; }

        /// <summary>
        /// Exact validation (#602): same version, same array and the same bytes, compared with a vectorized memory
        /// compare instead of a 32-bit hash, so a collision can never return a stale image. In-place edits of the
        /// encoded bytes are detected.
        /// </summary>
        public bool Matches(ShimSkiaSharp.SKImage source)
        {
            if (Version != source.Version || !ReferenceEquals(Data, source.Data))
            {
                return false;
            }

            return Data is null || Snapshot is not null && Data.AsSpan().SequenceEqual(Snapshot);
        }
    }

    private sealed class NativeShaderCacheEntry
    {
        public NativeShaderCacheEntry(int revision, SkiaSharp.SKShader shader)
        {
            Revision = revision;
            Shader = shader;
        }

        public int Revision { get; }
        public SkiaSharp.SKShader Shader { get; }
    }

    private sealed class NativeColorFilterCacheEntry
    {
        public NativeColorFilterCacheEntry(int revision, SkiaSharp.SKColorFilter colorFilter)
        {
            Revision = revision;
            ColorFilter = colorFilter;
        }

        public int Revision { get; }
        public SkiaSharp.SKColorFilter ColorFilter { get; }
    }

    private sealed class NativePathEffectCacheEntry
    {
        public NativePathEffectCacheEntry(int revision, SkiaSharp.SKPathEffect pathEffect)
        {
            Revision = revision;
            PathEffect = pathEffect;
        }

        public int Revision { get; }
        public SkiaSharp.SKPathEffect PathEffect { get; }
    }

    private sealed class NativeImageFilterCacheEntry
    {
        public NativeImageFilterCacheEntry(int revision, SkiaSharp.SKImageFilter imageFilter)
        {
            Revision = revision;
            ImageFilter = imageFilter;
        }

        public int Revision { get; }
        public SkiaSharp.SKImageFilter ImageFilter { get; }
    }

    private sealed class NativePictureCacheEntry
    {
        public NativePictureCacheEntry(int revision, SkiaSharp.SKPicture picture)
        {
            Revision = revision;
            Picture = picture;
        }

        public int Revision { get; }
        public SkiaSharp.SKPicture Picture { get; }
    }

    private readonly SecondChanceCache<TypefaceKey, TypefaceResolution> _typefaceCache = new();
    private readonly SecondChanceCache<TypefaceKey, SkiaSharp.SKTypeface?> _resolvedTypefaceCache = new();
    private readonly object _positionedTextCacheLock = new();
    private readonly object _pictureCacheLock = new();
    private readonly object _nativeObjectCacheLock = new();
    private ConditionalWeakTable<DrawTextBlobCanvasCommand, PositionedTextCache> _positionedTextCache = new();
    private ConditionalWeakTable<DrawTextCanvasCommand, ShapedTextCache>? _shapedTextCache;
    private readonly SecondChanceCache<ShapedTextLayoutCacheKey, ShapedTextResult> _shapedTextLayoutCache = new();
    private ConditionalWeakTable<ShimSkiaSharp.SKPaint, NativePaintCacheEntry> _nativePaintCache = new();
    private ConditionalWeakTable<ShimSkiaSharp.SKPath, NativePathCacheEntry> _nativePathCache = new();
    private ConditionalWeakTable<ShimSkiaSharp.SKImage, NativeImageCacheEntry> _nativeImageCache = new();
    private ConditionalWeakTable<ShimSkiaSharp.SKShader, NativeShaderCacheEntry> _nativeShaderCache = new();
    private ConditionalWeakTable<ShimSkiaSharp.SKColorFilter, NativeColorFilterCacheEntry> _nativeColorFilterCache = new();
    private ConditionalWeakTable<ShimSkiaSharp.SKPathEffect, NativePathEffectCacheEntry> _nativePathEffectCache = new();
    private ConditionalWeakTable<ShimSkiaSharp.SKImageFilter, NativeImageFilterCacheEntry> _nativeImageFilterCache = new();
    private ConditionalWeakTable<ShimSkiaSharp.SKPicture, NativePictureCacheEntry> _nativePictureCache = new();
    private readonly List<WeakReference<SkiaSharp.SKTextBlob>> _positionedTextCacheRefs = new();
    private readonly SecondChanceCache<SmallPolyPathCacheKey, SkiaSharp.SKPath> _smallPolyNativePathCache = new();
    private readonly Dictionary<ShimSkiaSharp.SKPicture, SkiaSharp.SKPicture> _pictureCache = new(PictureReferenceEqualityComparer.Instance);
    private IList<ITypefaceProvider>? _providerStateList;
    private int _providerStateHash;
    private ShimSkiaSharp.SKPicture? _lastConvertedPicture;
    private ShimSkiaSharp.SKPicture? _previousConvertedPicture;
    private bool _cacheShapedTextBlobsForCurrentPicture;
    private bool _cacheComplexRenderPaintsForCurrentPicture;

    private static bool CanCacheRenderPaint(ShimSkiaSharp.SKPaint paint)
    {
        return paint.Shader is null
            && paint.ColorFilter is null
            && paint.ImageFilter is null
            && paint.PathEffect is null;
    }

    private static bool CanCacheShapedTextLayout(string text)
    {
        return text.Length <= ShapedTextLayoutCacheMaxTextLength;
    }

    private bool TryGetCachedShapedTextLayout(
        string text,
        ShapedTextSignature signature,
        out ShapedTextResult result)
    {
        result = default;
        if (!CanCacheShapedTextLayout(text))
        {
            return false;
        }

        var key = new ShapedTextLayoutCacheKey(text, signature);
        lock (_positionedTextCacheLock)
        {
            if (!_shapedTextLayoutCache.TryGetValue(key, out var cached))
            {
                return false;
            }

            result = cached;
            return true;
        }
    }

    private void CacheShapedTextLayout(
        string text,
        ShapedTextSignature signature,
        ShapedTextResult result)
    {
        if (!CanCacheShapedTextLayout(text) || result.Codepoints.Length == 0)
        {
            return;
        }

        var key = new ShapedTextLayoutCacheKey(text, signature);
        lock (_positionedTextCacheLock)
        {
            if (_shapedTextLayoutCache.ContainsKey(key))
            {
                _ = _shapedTextLayoutCache.Remove(key);
            }
            else
            {
                // Keep the layouts used since the last sweep instead of clearing everything (#603).
                _shapedTextLayoutCache.TrimIfOver(ShapedTextLayoutCacheLimit - 1);
            }

            _shapedTextLayoutCache[key] = result;
        }
    }
}

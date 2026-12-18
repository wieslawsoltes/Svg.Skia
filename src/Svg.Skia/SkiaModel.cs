// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
using System;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.Skia.TypefaceProviders;

namespace Svg.Skia;

public partial class SkiaModel
{
    // Match Avalonia's SkiaTypeface.CreateSKFont simulation for regular-only fonts.
    private const float SyntheticObliqueSkewX = -0.3f;

    private static readonly char[] s_fontFamilyTrimChars = { '\'', '"' };

    private sealed class DrawPictureState
    {
        private int _saveDepth;
        private int _saveLayerDepth;
        private int _singleLayerSaveDepth;
        private List<int>? _nestedLayerSaveDepths;

        public int SaveLayerDepth => _saveLayerDepth;

        public int SaveDepth => _saveDepth;

        public void Save(bool isLayer)
        {
            _saveDepth++;
            if (isLayer)
            {
                _saveLayerDepth++;
                if (_saveLayerDepth == 1)
                {
                    _singleLayerSaveDepth = _saveDepth;
                }
                else
                {
                    (_nestedLayerSaveDepths ??= new List<int>(2)).Add(_saveDepth);
                }
            }
        }

        public void Restore()
        {
            if (_saveDepth == 0)
            {
                return;
            }

            if (_saveLayerDepth > 0 && CurrentLayerSaveDepth == _saveDepth)
            {
                if (_saveLayerDepth == 1)
                {
                    _singleLayerSaveDepth = 0;
                }
                else
                {
                    _nestedLayerSaveDepths!.RemoveAt(_saveLayerDepth - 2);
                }

                _saveLayerDepth--;
            }

            _saveDepth--;
        }

        private int CurrentLayerSaveDepth
            => _saveLayerDepth == 1 ? _singleLayerSaveDepth : _nestedLayerSaveDepths![_saveLayerDepth - 2];
    }

    private static readonly Dictionary<string, string[]> s_genericFontFamilyMap = new(StringComparer.OrdinalIgnoreCase)
    {
        ["sans-serif"] = new[] { "sans-serif", "Helvetica Neue", "Helvetica", "Arial", "Roboto", "Segoe UI", "DejaVu Sans" },
        ["serif"] = new[] { "serif", "Times New Roman", "Times", "Georgia", "Droid Serif", "DejaVu Serif" },
        ["monospace"] = new[] { "monospace", "Courier New", "Courier", "Menlo", "Consolas", "Roboto Mono", "DejaVu Sans Mono" },
        ["cursive"] = new[] { "cursive", "Snell Roundhand", "Comic Sans MS", "Apple Chancery" },
        ["fantasy"] = new[] { "fantasy", "Impact", "Papyrus" }
    };

    private static readonly Dictionary<string, string[]> s_browserCompatibleGenericFontFamilyMap = new(StringComparer.OrdinalIgnoreCase)
    {
        ["sans-serif"] = new[] { "sans-serif", "Helvetica", "Helvetica Neue", "Arial", "Roboto", "Segoe UI", "DejaVu Sans" },
        ["serif"] = new[] { "serif", "Times", "Times New Roman", "Georgia", "Droid Serif", "DejaVu Serif" },
        ["monospace"] = new[] { "monospace", "Courier New", "Courier", "Menlo", "Consolas", "Roboto Mono", "DejaVu Sans Mono" },
        ["cursive"] = new[] { "cursive", "Snell Roundhand", "Comic Sans MS", "Apple Chancery" },
        ["fantasy"] = new[] { "fantasy", "Impact", "Papyrus" }
    };
    public SKSvgSettings Settings { get; }

    public SkiaModel(SKSvgSettings settings)
    {
        Settings = settings;
    }

    public SkiaSharp.SKPoint ToSKPoint(SKPoint point)
    {
        return new(point.X, point.Y);
    }

    public SkiaSharp.SKPoint3 ToSKPoint3(SKPoint3 point3)
    {
        return new(point3.X, point3.Y, point3.Z);
    }

    public SkiaSharp.SKPoint[] ToSKPoints(IList<SKPoint> points)
    {
        var skPoints = new SkiaSharp.SKPoint[points.Count];

        for (var i = 0; i < points.Count; i++)
        {
            skPoints[i] = ToSKPoint(points[i]);
        }

        return skPoints;
    }

    public SkiaSharp.SKPointI ToSKPointI(SKPointI pointI)
    {
        return new(pointI.X, pointI.Y);
    }

    public SkiaSharp.SKSize ToSKSize(SKSize size)
    {
        return new(size.Width, size.Height);
    }

    public SkiaSharp.SKSizeI ToSKSizeI(SKSizeI sizeI)
    {
        return new(sizeI.Width, sizeI.Height);
    }

    public SkiaSharp.SKRect ToSKRect(SKRect rect)
    {
        return new(rect.Left, rect.Top, rect.Right, rect.Bottom);
    }

    public SkiaSharp.SKMatrix ToSKMatrix(SKMatrix matrix)
    {
        return new(
            matrix.ScaleX,
            matrix.SkewX,
            matrix.TransX,
            matrix.SkewY,
            matrix.ScaleY,
            matrix.TransY,
            matrix.Persp0,
            matrix.Persp1,
            matrix.Persp2);
    }

    public SkiaSharp.SKImage ToSKImage(SKImage image)
    {
        return DecodeColorManagedImage(image.Data) ?? SkiaSharp.SKImage.FromEncodedData(image.Data);
    }

    /// <summary>
    /// SVG 1.1 14.4 (masking.Masking#2) and browsers: an image's transfer curve (PNG gAMA, iCCP,
    /// or an embedded ICC profile) must be taken into account. Images tagged with a colour space
    /// other than sRGB are decoded into sRGB, as Chrome does (a grey of 128 with gAMA 1.0 becomes
    /// 188); untagged and sRGB images are returned as null so they keep the lazy, unconverted path.
    /// </summary>
    internal static SkiaSharp.SKImage? DecodeColorManagedImage(byte[]? data)
    {
        if (data is null || data.Length == 0)
        {
            return null;
        }

        using var stream = new SkiaSharp.SKMemoryStream(data);
        using var codec = SkiaSharp.SKCodec.Create(stream);
        var colorSpace = codec?.Info.ColorSpace;
        if (codec is null || colorSpace is null || colorSpace.IsSrgb)
        {
            return null;
        }

        var info = codec.Info;
        var alphaType = info.AlphaType == SkiaSharp.SKAlphaType.Opaque
            ? SkiaSharp.SKAlphaType.Opaque
            : SkiaSharp.SKAlphaType.Premul;
        var target = new SkiaSharp.SKImageInfo(info.Width, info.Height, SkiaSharp.SKColorType.Rgba8888, alphaType, SkiaSharp.SKColorSpace.CreateSrgb());
        using var bitmap = new SkiaSharp.SKBitmap(target);
        var result = codec.GetPixels(target, bitmap.GetPixels());
        if (result != SkiaSharp.SKCodecResult.Success && result != SkiaSharp.SKCodecResult.IncompleteInput)
        {
            return null;
        }

        bitmap.SetImmutable();
        return SkiaSharp.SKImage.FromBitmap(bitmap);
    }

    public SkiaSharp.SKPaintStyle ToSKPaintStyle(SKPaintStyle paintStyle)
    {
        return paintStyle switch
        {
            SKPaintStyle.Fill => SkiaSharp.SKPaintStyle.Fill,
            SKPaintStyle.Stroke => SkiaSharp.SKPaintStyle.Stroke,
            SKPaintStyle.StrokeAndFill => SkiaSharp.SKPaintStyle.StrokeAndFill,
            _ => SkiaSharp.SKPaintStyle.Fill
        };
    }

    public SkiaSharp.SKStrokeCap ToSKStrokeCap(SKStrokeCap strokeCap)
    {
        return strokeCap switch
        {
            SKStrokeCap.Butt => SkiaSharp.SKStrokeCap.Butt,
            SKStrokeCap.Round => SkiaSharp.SKStrokeCap.Round,
            SKStrokeCap.Square => SkiaSharp.SKStrokeCap.Square,
            _ => SkiaSharp.SKStrokeCap.Butt
        };
    }

    public SkiaSharp.SKStrokeJoin ToSKStrokeJoin(SKStrokeJoin strokeJoin)
    {
        return strokeJoin switch
        {
            SKStrokeJoin.Miter => SkiaSharp.SKStrokeJoin.Miter,
            SKStrokeJoin.Round => SkiaSharp.SKStrokeJoin.Round,
            SKStrokeJoin.Bevel => SkiaSharp.SKStrokeJoin.Bevel,
            _ => SkiaSharp.SKStrokeJoin.Miter
        };
    }

    public SkiaSharp.SKTextAlign ToSKTextAlign(SKTextAlign textAlign)
    {
        return textAlign switch
        {
            SKTextAlign.Left => SkiaSharp.SKTextAlign.Left,
            SKTextAlign.Center => SkiaSharp.SKTextAlign.Center,
            SKTextAlign.Right => SkiaSharp.SKTextAlign.Right,
            _ => SkiaSharp.SKTextAlign.Left
        };
    }

    public SkiaSharp.SKTextEncoding ToSKTextEncoding(SKTextEncoding textEncoding)
    {
        return textEncoding switch
        {
            SKTextEncoding.Utf8 => SkiaSharp.SKTextEncoding.Utf8,
            SKTextEncoding.Utf16 => SkiaSharp.SKTextEncoding.Utf16,
            SKTextEncoding.Utf32 => SkiaSharp.SKTextEncoding.Utf32,
            SKTextEncoding.GlyphId => SkiaSharp.SKTextEncoding.GlyphId,
            _ => SkiaSharp.SKTextEncoding.Utf8
        };
    }

    public SkiaSharp.SKFontEdging ToSKFontEdging(SKFontEdging edging)
    {
        return edging switch
        {
            SKFontEdging.Alias => SkiaSharp.SKFontEdging.Alias,
            SKFontEdging.Antialias => SkiaSharp.SKFontEdging.Antialias,
            SKFontEdging.SubpixelAntialias => SkiaSharp.SKFontEdging.SubpixelAntialias,
            _ => SkiaSharp.SKFontEdging.Antialias
        };
    }

    private static SkiaSharp.SKFontEdging ToSKFontEdging(SKPaint paint)
    {
        if (!paint.IsAntialias)
        {
            return SkiaSharp.SKFontEdging.Alias;
        }

        return paint.LcdRenderText
            ? SkiaSharp.SKFontEdging.SubpixelAntialias
            : SkiaSharp.SKFontEdging.Antialias;
    }

    public SkiaSharp.SKFontStyleWeight ToSKFontStyleWeight(SKFontStyleWeight fontStyleWeight)
    {
        return fontStyleWeight switch
        {
            SKFontStyleWeight.Invisible => SkiaSharp.SKFontStyleWeight.Invisible,
            SKFontStyleWeight.Thin => SkiaSharp.SKFontStyleWeight.Thin,
            SKFontStyleWeight.ExtraLight => SkiaSharp.SKFontStyleWeight.ExtraLight,
            SKFontStyleWeight.Light => SkiaSharp.SKFontStyleWeight.Light,
            SKFontStyleWeight.Normal => SkiaSharp.SKFontStyleWeight.Normal,
            SKFontStyleWeight.Medium => SkiaSharp.SKFontStyleWeight.Medium,
            SKFontStyleWeight.SemiBold => SkiaSharp.SKFontStyleWeight.SemiBold,
            SKFontStyleWeight.Bold => SkiaSharp.SKFontStyleWeight.Bold,
            SKFontStyleWeight.ExtraBold => SkiaSharp.SKFontStyleWeight.ExtraBold,
            SKFontStyleWeight.Black => SkiaSharp.SKFontStyleWeight.Black,
            SKFontStyleWeight.ExtraBlack => SkiaSharp.SKFontStyleWeight.ExtraBlack,
            _ => SkiaSharp.SKFontStyleWeight.Invisible
        };
    }

    public SkiaSharp.SKFontStyleWidth ToSKFontStyleWidth(SKFontStyleWidth fontStyleWidth)
    {
        return fontStyleWidth switch
        {
            SKFontStyleWidth.UltraCondensed => SkiaSharp.SKFontStyleWidth.UltraCondensed,
            SKFontStyleWidth.ExtraCondensed => SkiaSharp.SKFontStyleWidth.ExtraCondensed,
            SKFontStyleWidth.Condensed => SkiaSharp.SKFontStyleWidth.Condensed,
            SKFontStyleWidth.SemiCondensed => SkiaSharp.SKFontStyleWidth.SemiCondensed,
            SKFontStyleWidth.Normal => SkiaSharp.SKFontStyleWidth.Normal,
            SKFontStyleWidth.SemiExpanded => SkiaSharp.SKFontStyleWidth.SemiExpanded,
            SKFontStyleWidth.Expanded => SkiaSharp.SKFontStyleWidth.Expanded,
            SKFontStyleWidth.ExtraExpanded => SkiaSharp.SKFontStyleWidth.ExtraExpanded,
            SKFontStyleWidth.UltraExpanded => SkiaSharp.SKFontStyleWidth.UltraExpanded,
            _ => SkiaSharp.SKFontStyleWidth.UltraCondensed
        };
    }

    public SkiaSharp.SKFontStyleSlant ToSKFontStyleSlant(SKFontStyleSlant fontStyleSlant)
    {
        return fontStyleSlant switch
        {
            SKFontStyleSlant.Upright => SkiaSharp.SKFontStyleSlant.Upright,
            SKFontStyleSlant.Italic => SkiaSharp.SKFontStyleSlant.Italic,
            SKFontStyleSlant.Oblique => SkiaSharp.SKFontStyleSlant.Oblique,
            _ => SkiaSharp.SKFontStyleSlant.Upright
        };
    }

    internal static IEnumerable<string> EnumerateFontFamilyCandidates(
        string? fontFamily,
        bool browserCompatible = false,
        bool expandGenericFamilies = true)
    {
        var genericFontFamilyMap = browserCompatible
            ? s_browserCompatibleGenericFontFamilyMap
            : s_genericFontFamilyMap;
        var yielded = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        if (!string.IsNullOrWhiteSpace(fontFamily))
        {
            foreach (var rawFamily in fontFamily!.Split(','))
            {
                var candidate = rawFamily.Trim();
                if (candidate.Length == 0)
                {
                    continue;
                }

                candidate = candidate.Trim(s_fontFamilyTrimChars);
                if (candidate.Length == 0 || !yielded.Add(candidate))
                {
                    continue;
                }

                yield return candidate;

                if (expandGenericFamilies && genericFontFamilyMap.TryGetValue(candidate, out var mappedFamilies))
                {
                    foreach (var mapped in mappedFamilies)
                    {
                        if (yielded.Add(mapped))
                        {
                            yield return mapped;
                        }
                    }
                }
            }
        }

        if (expandGenericFamilies && yielded.Count == 0 && genericFontFamilyMap.TryGetValue("sans-serif", out var fallbackFamilies))
        {
            foreach (var mapped in fallbackFamilies)
            {
                if (yielded.Add(mapped))
                {
                    yield return mapped;
                }
            }
        }
    }

    private void EnsureTypefaceProviderCaches()
    {
        var providers = Settings.TypefaceProviders;
        var documentProviders = Settings.DocumentTypefaceProviders;
        var hash = ComputeTypefaceProviderHash(documentProviders, providers);
        if (!ReferenceEquals(providers, _providerStateList) || hash != _providerStateHash)
        {
            _providerStateList = providers;
            _providerStateHash = hash;
            _typefaceCache.Clear();
            _resolvedTypefaceCache.Clear();
            ClearPositionedTextCache();
            ClearReusableRenderCaches();
        }
    }

    private static int ComputeTypefaceProviderHash(params IList<ITypefaceProvider>?[] providerLists)
    {
        unchecked
        {
            var hash = 17;
            for (var listIndex = 0; listIndex < providerLists.Length; listIndex++)
            {
                var providers = providerLists[listIndex];
                if (providers is null)
                {
                    hash = (hash * 397) ^ -1;
                    continue;
                }

                hash = (hash * 397) ^ providers.Count;
                for (var i = 0; i < providers.Count; i++)
                {
                    var provider = providers[i];
                    if (provider is null)
                    {
                        continue;
                    }

                    hash = (hash * 397) ^ RuntimeHelpers.GetHashCode(provider);
                    hash = (hash * 397) ^ provider.GetHashCode();
                    if (provider is CustomTypefaceProvider custom)
                    {
                        hash = (hash * 397) ^ (custom.Typeface?.Handle.GetHashCode() ?? 0);
                    }
                    else if (provider is FontManagerTypefaceProvider fontManagerProvider &&
                             fontManagerProvider.TryGetFontManagerHandle(out var handle))
                    {
                        hash = (hash * 397) ^ handle.GetHashCode();
                    }
                }
            }

            return hash;
        }
    }

    internal IEnumerable<ITypefaceProvider> EnumerateEffectiveTypefaceProviders()
    {
        if (Settings.DocumentTypefaceProviders is { } documentProviders)
        {
            for (var i = 0; i < documentProviders.Count; i++)
            {
                yield return documentProviders[i];
            }
        }

        if (Settings.TypefaceProviders is { } providers)
        {
            for (var i = 0; i < providers.Count; i++)
            {
                yield return providers[i];
            }
        }
    }

    private void ClearPositionedTextCache()
    {
        lock (_positionedTextCacheLock)
        {
            foreach (var weak in _positionedTextCacheRefs)
            {
                if (weak.TryGetTarget(out var textBlob) && textBlob.Handle != IntPtr.Zero)
                {
                    textBlob.Dispose();
                }
            }

            _positionedTextCacheRefs.Clear();
            _positionedTextCache = new ConditionalWeakTable<DrawTextBlobCanvasCommand, PositionedTextCache>();
            _shapedTextCache = null;
            _lastConvertedPicture = null;
            _previousConvertedPicture = null;
        }
    }

    private void TrimPositionedTextCacheRefsIfNeeded()
    {
        if (_positionedTextCacheRefs.Count <= PositionedTextCacheRefTrimThreshold)
        {
            return;
        }

        for (var i = _positionedTextCacheRefs.Count - 1; i >= 0; i--)
        {
            var weak = _positionedTextCacheRefs[i];
            if (!weak.TryGetTarget(out var textBlob) || textBlob.Handle == IntPtr.Zero)
            {
                _positionedTextCacheRefs.RemoveAt(i);
            }
        }
    }

    private void TrimTypefaceCachesIfNeeded()
    {
        if (_typefaceCache.Count > TypefaceCacheLimit)
        {
            _typefaceCache.Clear();
        }

        if (_resolvedTypefaceCache.Count > ResolvedTypefaceCacheLimit)
        {
            _resolvedTypefaceCache.Clear();
        }
    }

    private SkiaSharp.SKTypeface? ResolveTypeface(string candidate, SkiaSharp.SKFontStyle style)
    {
        if (string.IsNullOrEmpty(candidate))
        {
            return null;
        }

        var weight = (SkiaSharp.SKFontStyleWeight)style.Weight;
        var width = (SkiaSharp.SKFontStyleWidth)style.Width;
        var slant = (SkiaSharp.SKFontStyleSlant)style.Slant;
        var cacheKey = new TypefaceKey(
            candidate,
            weight,
            width,
            slant);
        if (_resolvedTypefaceCache.TryGetValue(cacheKey, out var cached))
        {
            if (cached is not null && cached.Handle != IntPtr.Zero)
            {
                return cached;
            }

            _resolvedTypefaceCache.TryRemove(cacheKey, out _);
        }

        if (SharedTypefaceCache.TryGetResolvedTypeface(candidate, weight, width, slant, out var sharedCached))
        {
            if (sharedCached is not null)
            {
                _resolvedTypefaceCache.TryAdd(cacheKey, sharedCached);
                TrimTypefaceCachesIfNeeded();
            }

            return sharedCached;
        }

        var fontManager = SkiaSharp.SKFontManager.Default;
        var resolved = default(SkiaSharp.SKTypeface);

        var matched = fontManager.MatchFamily(candidate, style);
        if (matched is { } && matched.Handle != IntPtr.Zero)
        {
            if (IsGenericFontFamilyName(candidate) ||
                string.Equals(matched.FamilyName, candidate, StringComparison.OrdinalIgnoreCase))
            {
                resolved = RecoverRequestedStyle(matched, style);
            }
            else
            {
                matched.Dispose();
            }
        }

        if (resolved is null)
        {
            var requested = SkiaSharp.SKTypeface.FromFamilyName(candidate, style.Weight, style.Width, style.Slant);
            if (requested is { } && requested.Handle != IntPtr.Zero &&
                (IsGenericFontFamilyName(candidate) ||
                  string.Equals(requested.FamilyName, candidate, StringComparison.OrdinalIgnoreCase)))
            {
                resolved = RecoverRequestedStyle(requested, style);
            }
            else
            {
                requested?.Dispose();
            }
        }

        if (resolved is not null)
        {
            _resolvedTypefaceCache.TryAdd(cacheKey, resolved);
            TrimTypefaceCachesIfNeeded();
        }

        SharedTypefaceCache.AddResolvedTypeface(candidate, weight, width, slant, resolved);
        return resolved;
    }

    private static SkiaSharp.SKTypeface? ResolveProviderTypeface(
        ITypefaceProvider typefaceProvider,
        string candidate,
        SkiaSharp.SKFontStyleWeight fontWeight,
        SkiaSharp.SKFontStyleWidth fontWidth,
        SkiaSharp.SKFontStyleSlant fontStyle)
    {
        var typeface = SharedTypefaceCache.TryGetOrAddProviderTypeface(
            typefaceProvider,
            candidate,
            fontWeight,
            fontWidth,
            fontStyle,
            out var cached)
            ? cached
            : typefaceProvider.FromFamilyName(candidate, fontWeight, fontWidth, fontStyle);

        return typeface is { } && typeface.Handle == IntPtr.Zero
            ? null
            : typeface;
    }

    public SkiaSharp.SKTypeface? ToSKTypeface(SKTypeface? typeface)
    {
        return ResolveSKTypeface(typeface).Typeface;
    }

}

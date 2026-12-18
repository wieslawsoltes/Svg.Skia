using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.Skia.TypefaceProviders;

namespace Svg.Skia;

public partial class SkiaModel
{

    private static bool TryAddPaintRevision(ref RevisionBuilder hash, ShimSkiaSharp.SKPaint? paint, HashSet<object> visited)
    {
        if (paint is null)
        {
            hash.Add(0);
            return true;
        }

        if (!TryGetPaintRevision(paint, visited, out var paintRevision))
        {
            return false;
        }

        hash.Add(paintRevision);
        return true;
    }

    private SkiaSharp.SKPaint? CreateRenderPaint(ShimSkiaSharp.SKPaint paint)
    {
        var style = ToSKPaintStyle(paint.Style);
        var strokeCap = ToSKStrokeCap(paint.StrokeCap);
        var strokeJoin = ToSKStrokeJoin(paint.StrokeJoin);
        var color = paint.Color is null
            ? SkiaSharp.SKColor.Empty
            : ToSKColor(paint.Color.Value);
        var shader = GetRenderShader(paint.Shader);
        var colorFilter = GetRenderColorFilter(paint.ColorFilter);
        var imageFilter = GetRenderImageFilter(paint.ImageFilter);
        var pathEffect = GetRenderPathEffect(paint.PathEffect);
        var blendMode = ToSKBlendMode(paint.BlendMode);
        var skPaint = new SkiaSharp.SKPaint
        {
            Style = style,
            IsAntialias = paint.IsAntialias,
            StrokeWidth = paint.StrokeWidth,
            StrokeCap = strokeCap,
            StrokeJoin = strokeJoin,
            StrokeMiter = paint.StrokeMiter,
            Color = color,
            Shader = shader,
            ColorFilter = colorFilter,
            ImageFilter = imageFilter,
            PathEffect = pathEffect,
            BlendMode = blendMode
        };

        return skPaint;
    }

    internal SkiaSharp.SKPaint? GetRenderPaint(ShimSkiaSharp.SKPaint? paint)
    {
        if (paint is null)
        {
            return null;
        }

        var canCacheSimplePaint = CanCacheRenderPaint(paint);
        if (!canCacheSimplePaint && !_cacheComplexRenderPaintsForCurrentPicture)
        {
            return CreateRenderPaint(paint);
        }

        var revision = paint.Version;
        if (!canCacheSimplePaint && !TryGetPaintRevision(paint, out revision))
        {
            return CreateRenderPaint(paint);
        }

        lock (_nativeObjectCacheLock)
        {
            if (_nativePaintCache.TryGetValue(paint, out var cached) &&
                cached.Version == revision &&
                cached.Paint.Handle != IntPtr.Zero)
            {
                return cached.Paint;
            }

            var created = CreateRenderPaint(paint);
            if (created is null)
            {
                return null;
            }

            _nativePaintCache.Remove(paint);
            _nativePaintCache.Add(paint, new NativePaintCacheEntry(revision, created));
            return created;
        }
    }

    internal SkiaSharp.SKShader? GetRenderShader(ShimSkiaSharp.SKShader? shader)
    {
        if (shader is null)
        {
            return null;
        }

        if (!TryGetShaderRevision(shader, out var revision))
        {
            return ToSKShader(shader);
        }

        lock (_nativeObjectCacheLock)
        {
            if (_nativeShaderCache.TryGetValue(shader, out var cached) &&
                cached.Revision == revision &&
                cached.Shader.Handle != IntPtr.Zero)
            {
                return cached.Shader;
            }

            var created = ToSKShader(shader);
            if (created is null)
            {
                return null;
            }

            _nativeShaderCache.Remove(shader);
            _nativeShaderCache.Add(shader, new NativeShaderCacheEntry(revision, created));
            return created;
        }
    }

    internal SkiaSharp.SKColorFilter? GetRenderColorFilter(ShimSkiaSharp.SKColorFilter? colorFilter)
    {
        if (colorFilter is null)
        {
            return null;
        }

        if (!TryGetColorFilterRevision(colorFilter, out var revision))
        {
            return ToSKColorFilter(colorFilter);
        }

        lock (_nativeObjectCacheLock)
        {
            if (_nativeColorFilterCache.TryGetValue(colorFilter, out var cached) &&
                cached.Revision == revision &&
                cached.ColorFilter.Handle != IntPtr.Zero)
            {
                return cached.ColorFilter;
            }

            var created = ToSKColorFilter(colorFilter);
            if (created is null)
            {
                return null;
            }

            _nativeColorFilterCache.Remove(colorFilter);
            _nativeColorFilterCache.Add(colorFilter, new NativeColorFilterCacheEntry(revision, created));
            return created;
        }
    }

    internal SkiaSharp.SKPathEffect? GetRenderPathEffect(ShimSkiaSharp.SKPathEffect? pathEffect)
    {
        if (pathEffect is null)
        {
            return null;
        }

        if (!TryGetPathEffectRevision(pathEffect, out var revision))
        {
            return ToSKPathEffect(pathEffect);
        }

        lock (_nativeObjectCacheLock)
        {
            if (_nativePathEffectCache.TryGetValue(pathEffect, out var cached) &&
                cached.Revision == revision &&
                cached.PathEffect.Handle != IntPtr.Zero)
            {
                return cached.PathEffect;
            }

            var created = ToSKPathEffect(pathEffect);
            if (created is null)
            {
                return null;
            }

            _nativePathEffectCache.Remove(pathEffect);
            _nativePathEffectCache.Add(pathEffect, new NativePathEffectCacheEntry(revision, created));
            return created;
        }
    }

    internal SkiaSharp.SKImageFilter? GetRenderImageFilter(ShimSkiaSharp.SKImageFilter? imageFilter)
    {
        if (imageFilter is null)
        {
            return null;
        }

        if (!TryGetImageFilterRevision(imageFilter, out var revision))
        {
            return ToSKImageFilter(imageFilter);
        }

        lock (_nativeObjectCacheLock)
        {
            if (_nativeImageFilterCache.TryGetValue(imageFilter, out var cached) &&
                cached.Revision == revision &&
                cached.ImageFilter.Handle != IntPtr.Zero)
            {
                return cached.ImageFilter;
            }

            var created = ToSKImageFilter(imageFilter);
            if (created is null)
            {
                return null;
            }

            _nativeImageFilterCache.Remove(imageFilter);
            _nativeImageFilterCache.Add(imageFilter, new NativeImageFilterCacheEntry(revision, created));
            return created;
        }
    }

    internal SkiaSharp.SKPath? GetRenderPath(ShimSkiaSharp.SKPath? path)
    {
        if (path is null)
        {
            return null;
        }

        var canUseValueCache = TryCreateSmallPolyPathCacheKey(path, out var valueKey);
        var revision = canUseValueCache
            ? GetSmallPolyPathRevision(path, valueKey)
            : GetRenderPathCacheRevision(path);

        lock (_nativeObjectCacheLock)
        {
            if (_nativePathCache.TryGetValue(path, out var cached) &&
                cached.Revision == revision &&
                cached.Path.Handle != IntPtr.Zero)
            {
                return cached.Path;
            }

            if (canUseValueCache &&
                _smallPolyNativePathCache.TryGetValue(valueKey, out var cachedValuePath))
            {
                if (cachedValuePath.Handle != IntPtr.Zero)
                {
                    _nativePathCache.Remove(path);
                    _nativePathCache.Add(path, new NativePathCacheEntry(revision, cachedValuePath));
                    return cachedValuePath;
                }

                _ = _smallPolyNativePathCache.Remove(valueKey);
            }

            var created = ToSKPath(path);
            _nativePathCache.Remove(path);
            _nativePathCache.Add(path, new NativePathCacheEntry(revision, created));
            if (canUseValueCache)
            {
                CacheSmallPolyRenderPath(valueKey, created);
            }
            return created;
        }
    }

    internal SkiaSharp.SKImage? GetRenderImage(ShimSkiaSharp.SKImage? image)
    {
        if (image is null)
        {
            return null;
        }

        lock (_nativeObjectCacheLock)
        {
            // Exact validation against the bytes the native image was made from (#602).
            if (_nativeImageCache.TryGetValue(image, out var cached) &&
                cached.Matches(image) &&
                cached.Image.Handle != IntPtr.Zero)
            {
                return cached.Image;
            }

            var created = ToSKImage(image);
            _nativeImageCache.Remove(image);
            _nativeImageCache.Add(image, new NativeImageCacheEntry(image, created));
            return created;
        }
    }

    internal SkiaSharp.SKPicture? GetRenderPicture(ShimSkiaSharp.SKPicture? picture)
    {
        if (picture is null)
        {
            return null;
        }

        if (TryGetCachedPicture(picture, out var registeredPicture) &&
            registeredPicture.Handle != IntPtr.Zero)
        {
            return registeredPicture;
        }

        if (!TryGetPictureRevision(picture, out var revision))
        {
            return ToSKPicture(picture);
        }

        lock (_nativeObjectCacheLock)
        {
            if (_nativePictureCache.TryGetValue(picture, out var cached) &&
                cached.Revision == revision &&
                cached.Picture.Handle != IntPtr.Zero)
            {
                return cached.Picture;
            }

            var created = ToSKPicture(picture);
            if (created is null)
            {
                return null;
            }

            _nativePictureCache.Remove(picture);
            _nativePictureCache.Add(picture, new NativePictureCacheEntry(revision, created));
            return created;
        }
    }

    internal bool TryGetReusableRenderPicture(ShimSkiaSharp.SKPicture? picture, bool createIfMissing, out SkiaSharp.SKPicture? nativePicture)
    {
        nativePicture = null;
        if (picture is null)
        {
            return false;
        }

        if (TryGetCachedPicture(picture, out var registeredPicture) &&
            registeredPicture.Handle != IntPtr.Zero)
        {
            nativePicture = registeredPicture;
            return true;
        }

        if (!TryGetPictureRevision(picture, out var revision))
        {
            return false;
        }

        lock (_nativeObjectCacheLock)
        {
            if (_nativePictureCache.TryGetValue(picture, out var cached) &&
                cached.Revision == revision &&
                cached.Picture.Handle != IntPtr.Zero)
            {
                nativePicture = cached.Picture;
                return true;
            }

            if (!createIfMissing)
            {
                return false;
            }

            var created = ToSKPicture(picture);
            if (created is null)
            {
                return false;
            }

            _nativePictureCache.Remove(picture);
            _nativePictureCache.Add(picture, new NativePictureCacheEntry(revision, created));
            nativePicture = created;
            return true;
        }
    }

    internal void ClearReusableRenderCaches()
    {
        lock (_nativeObjectCacheLock)
        {
            _nativePaintCache = new ConditionalWeakTable<ShimSkiaSharp.SKPaint, NativePaintCacheEntry>();
            _nativePathCache = new ConditionalWeakTable<ShimSkiaSharp.SKPath, NativePathCacheEntry>();
            _nativeImageCache = new ConditionalWeakTable<ShimSkiaSharp.SKImage, NativeImageCacheEntry>();
            _nativeShaderCache = new ConditionalWeakTable<ShimSkiaSharp.SKShader, NativeShaderCacheEntry>();
            _nativeColorFilterCache = new ConditionalWeakTable<ShimSkiaSharp.SKColorFilter, NativeColorFilterCacheEntry>();
            _nativePathEffectCache = new ConditionalWeakTable<ShimSkiaSharp.SKPathEffect, NativePathEffectCacheEntry>();
            _nativeImageFilterCache = new ConditionalWeakTable<ShimSkiaSharp.SKImageFilter, NativeImageFilterCacheEntry>();
            _nativePictureCache = new ConditionalWeakTable<ShimSkiaSharp.SKPicture, NativePictureCacheEntry>();
            _smallPolyNativePathCache.Clear();
        }
    }

    internal void RegisterCachedPicture(ShimSkiaSharp.SKPicture picture, SkiaSharp.SKPicture skPicture)
    {
        lock (_pictureCacheLock)
        {
            _pictureCache[picture] = skPicture;
        }
    }

    internal void UnregisterCachedPicture(ShimSkiaSharp.SKPicture? picture)
    {
        if (picture is null)
        {
            return;
        }

        lock (_pictureCacheLock)
        {
            _ = _pictureCache.Remove(picture);
        }
    }

    internal bool TryGetCachedPicture(ShimSkiaSharp.SKPicture picture, out SkiaSharp.SKPicture skPicture)
    {
        lock (_pictureCacheLock)
        {
            return _pictureCache.TryGetValue(picture, out skPicture!);
        }
    }

    internal void ClearCachedPictures()
    {
        lock (_pictureCacheLock)
        {
            _pictureCache.Clear();
        }
    }
}

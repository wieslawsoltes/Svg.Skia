using System;
using System.Collections.Generic;
using System.Globalization;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.DataTypes;
using Svg.FilterEffects;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal sealed partial class SvgSceneFilterContext
{

    private SKImageFilter? CreateFlood(SvgFlood svgFlood, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        var floodColor = GetFilterPrimitiveColor(svgFlood, svgFlood.FloodColor);
        if (floodColor is null)
        {
            return default;
        }

        var floodOpacity = svgFlood.FloodOpacity;
        var floodAlpha = PaintingService.CombineWithOpacity(floodColor.Value.Alpha, floodOpacity);
        floodColor = new SKColor(floodColor.Value.Red, floodColor.Value.Green, floodColor.Value.Blue, floodAlpha);

        if (cropRect is null)
        {
            cropRect = _skFilterRegion;
        }

        var floodRect = cropRect.Value;
        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(floodRect);
        var paint = new SKPaint
        {
            IsAntialias = true,
            Style = SKPaintStyle.Fill,
            Color = floodColor.Value
        };
        var path = new SKPath();
        path.AddRect(floodRect);
        canvas.DrawPath(path, paint);
        var picture = recorder.EndRecording();
        return SKImageFilter.CreatePicture(picture, floodRect);
    }

    private SKImageFilter? CreateBlur(SvgGaussianBlur svgGaussianBlur, SKImageFilter? input = default, SKRect? cropRect = default)
    {
        TransformsService.GetOptionalNumbers(svgGaussianBlur.StdDeviation, 0f, 0f, out var sigmaX, out var sigmaY);

        if (_primitiveUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            var value = TransformsService.CalculateOtherPercentageValue(_skBounds);
            sigmaX *= value;
            sigmaY *= value;
        }

        if (!IsFinite(sigmaX) || !IsFinite(sigmaY) || sigmaX < 0f || sigmaY < 0f)
        {
            return default;
        }

        if (sigmaX <= 0f && sigmaY <= 0f && input is { })
        {
            return input;
        }

        return SKImageFilter.CreateBlur(sigmaX, sigmaY, input, cropRect);
    }

    private SKImageFilter? CreateImage(
        FilterEffects.SvgImage svgImage,
        ISvgAssetLoader assetLoader,
        SKRect skFilterPrimitiveRegion,
        out bool hasLinearPngGamma,
        SKRect? cropRect = default)
    {
        hasLinearPngGamma = false;
        var href = SvgService.GetEffectiveHrefString(svgImage, svgImage.Href);
        if (string.IsNullOrWhiteSpace(href))
        {
            return default;
        }

        var imageUri = SvgService.GetImageUri(href!, svgImage);
        if (TryCreateLocalFragmentImage(svgImage, href!, imageUri, assetLoader, skFilterPrimitiveRegion, out var localFragmentImageFilter))
        {
            return localFragmentImageFilter ?? GetTransparentBlackImage(skFilterPrimitiveRegion);
        }

        var uri = SvgService.GetImageDocumentUri(imageUri);
        if (ContainsFeImageDocumentReference(uri) ||
            IsActiveFeImageDocumentReference(uri))
        {
            return GetTransparentBlackImage(skFilterPrimitiveRegion);
        }

        using var activeDocumentReferences = PushActiveFeImageDocumentReferences(uri);
        var image = GetCachedFeImageResource(href!, imageUri, svgImage, assetLoader);
        var skImage = image as SKImage;
        var svgDocument = image as SvgDocument;
        if (skImage is null && svgDocument is null)
        {
            return GetTransparentBlackImage(skFilterPrimitiveRegion);
        }

        var srcRect = default(SKRect);

        if (skImage is { })
        {
            srcRect = SKRect.Create(0f, 0f, skImage.Width, skImage.Height);
            if (srcRect.IsEmpty)
            {
                return GetTransparentBlackImage(skFilterPrimitiveRegion);
            }

            if (HasLinearPngGamma(skImage))
            {
                hasLinearPngGamma = true;
            }
        }

        var rootSubregion = SKRect.Create(0f, 0f, skFilterPrimitiveRegion.Width, skFilterPrimitiveRegion.Height);

        if (svgDocument is { })
        {
            var skSize = SvgService.GetDimensions(svgDocument, skFilterPrimitiveRegion);
            srcRect = SKRect.Create(0f, 0f, skSize.Width, skSize.Height);
            if (srcRect.IsEmpty)
            {
                return GetTransparentBlackImage(skFilterPrimitiveRegion);
            }
        }

        var destRect = TransformsService.CalculateRect(svgImage.AspectRatio, srcRect, rootSubregion);

        if (skImage is { })
        {
            return CreateFeImagePictureFilter(
                skFilterPrimitiveRegion,
                canvas => canvas.DrawImage(
                    skImage,
                    srcRect,
                    destRect,
                    new SKPaint
                    {
                        IsAntialias = true,
                        FilterQuality = SKFilterQuality.High
                    }));
        }

        if (svgDocument is { })
        {
            if (!SvgSceneCompiler.TryCompile(svgDocument, srcRect, assetLoader, _sceneDocument.IgnoreAttributes, out var sceneDocument) ||
                sceneDocument is null)
            {
                return GetTransparentBlackImage(skFilterPrimitiveRegion);
            }

            var skPicture = SvgSceneRenderer.Render(sceneDocument);
            if (skPicture is null)
            {
                return GetTransparentBlackImage(skFilterPrimitiveRegion);
            }

            var contentMatrix = CreateRectMapping(srcRect, destRect);
            return CreateFeImagePictureFilter(
                skFilterPrimitiveRegion,
                canvas =>
                {
                    canvas.Save();
                    canvas.SetMatrix(contentMatrix);
                    canvas.DrawPicture(skPicture);
                    canvas.Restore();
                });
        }

        return default;
    }

    private object? GetCachedFeImageResource(string href, Uri imageUri, FilterEffects.SvgImage svgImage, ISvgAssetLoader assetLoader)
    {
        var cacheKey = CreateFeImageResourceCacheKey(imageUri);
        _feImageResourceCache ??= new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase);
        if (_feImageResourceCache.TryGetValue(cacheKey, out var cached))
        {
            return cached;
        }

        var image = SvgService.GetImage(href, svgImage, assetLoader);
        _feImageResourceCache[cacheKey] = image;
        return image;
    }

    private static string CreateFeImageResourceCacheKey(Uri imageUri)
    {
        var documentUri = SvgService.GetImageDocumentUri(imageUri);
        if (!string.IsNullOrEmpty(imageUri.Fragment))
        {
            return documentUri.OriginalString + imageUri.Fragment;
        }

        return documentUri.OriginalString;
    }

    private bool ContainsFeImageDocumentReference(Uri documentUri)
    {
        var documentReferenceKey = CreateFeImageDocumentReferenceKey(documentUri);
        if (_initialReferenceUri is { } initialReferenceUri &&
            string.Equals(CreateFeImageDocumentReferenceKey(initialReferenceUri), documentReferenceKey, StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        if (_references is null)
        {
            return false;
        }

        foreach (var reference in _references)
        {
            if (string.Equals(CreateFeImageDocumentReferenceKey(reference), documentReferenceKey, StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }
        }

        return false;
    }

    private static bool IsActiveFeImageDocumentReference(Uri documentUri)
    {
        return s_activeFeImageDocumentReferences?.Contains(CreateFeImageDocumentReferenceKey(documentUri)) == true;
    }

    private ActiveFeImageDocumentReferenceScope PushActiveFeImageDocumentReferences(Uri documentUri)
    {
        s_activeFeImageDocumentReferences ??= new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var activeReferences = s_activeFeImageDocumentReferences;
        List<string>? added = null;

        if (_references is { })
        {
            foreach (var reference in _references)
            {
                AddReference(reference);
            }
        }

        if (_initialReferenceUri is { } initialReferenceUri)
        {
            AddReference(initialReferenceUri);
        }

        AddReference(documentUri);
        return new ActiveFeImageDocumentReferenceScope(added);

        void AddReference(Uri reference)
        {
            var key = CreateFeImageDocumentReferenceKey(reference);
            if (activeReferences.Add(key))
            {
                added ??= new List<string>();
                added.Add(key);
            }
        }
    }

    private static string CreateFeImageDocumentReferenceKey(Uri uri)
    {
        var documentUri = SvgService.GetImageDocumentUri(uri);
        return documentUri.IsAbsoluteUri
            ? documentUri.AbsoluteUri
            : documentUri.OriginalString;
    }

    private readonly struct ActiveFeImageDocumentReferenceScope : IDisposable
    {
        private readonly List<string>? _added;

        public ActiveFeImageDocumentReferenceScope(List<string>? added)
        {
            _added = added;
        }

        public void Dispose()
        {
            if (_added is null)
            {
                return;
            }

            for (var i = 0; i < _added.Count; i++)
            {
                s_activeFeImageDocumentReferences?.Remove(_added[i]);
            }
        }
    }

    private static bool HasLinearPngGamma(SKImage image)
    {
        var data = image.Data;
        if (data is null ||
            data.Length < 33 ||
            data[0] != 0x89 ||
            data[1] != (byte)'P' ||
            data[2] != (byte)'N' ||
            data[3] != (byte)'G')
        {
            return false;
        }

        var offset = 8;
        while (offset + 12 <= data.Length)
        {
            var length = ReadBigEndianInt32(data, offset);
            if (length < 0 || offset + 12 + length > data.Length)
            {
                return false;
            }

            var typeOffset = offset + 4;
            if (data[typeOffset] == (byte)'g' &&
                data[typeOffset + 1] == (byte)'A' &&
                data[typeOffset + 2] == (byte)'M' &&
                data[typeOffset + 3] == (byte)'A')
            {
                return length == 4 &&
                       ReadBigEndianInt32(data, offset + 8) == 100000;
            }

            offset += 12 + length;
        }

        return false;
    }

    private static int ReadBigEndianInt32(byte[] data, int offset)
    {
        return (data[offset] << 24) |
               (data[offset + 1] << 16) |
               (data[offset + 2] << 8) |
               data[offset + 3];
    }

    private bool TryCreateLocalFragmentImage(FilterEffects.SvgImage svgImage, string href, Uri imageUri, ISvgAssetLoader assetLoader, SKRect skFilterPrimitiveRegion, out SKImageFilter? imageFilter)
    {
        imageFilter = default;

        if (string.IsNullOrWhiteSpace(href) || !href.TrimStart().StartsWith("#", StringComparison.Ordinal))
        {
            return false;
        }

        using var activeReference = PushActiveLocalFeImageReference(svgImage, href);
        if (!activeReference.IsEntered)
        {
            return true;
        }

        var measureViewport = _skViewport.IsEmpty ? skFilterPrimitiveRegion : _skViewport;
        if (!TryCreateLocalFragmentDocument(svgImage, href, imageUri, measureViewport, out var fragmentDocument, out var measurementElementId, out var translateToPrimitiveRegion) ||
            fragmentDocument is null)
        {
            return true;
        }

        if (measureViewport.IsEmpty ||
            !SvgSceneCompiler.TryCompile(fragmentDocument, measureViewport, assetLoader, _sceneDocument.IgnoreAttributes, out var measuredSceneDocument) ||
            measuredSceneDocument is null)
        {
            return true;
        }

        var measuredBounds = FindNodeBoundsById(measuredSceneDocument.Root, measurementElementId)
            ?? measuredSceneDocument.Root.TransformedBounds;
        if (measuredBounds.IsEmpty)
        {
            return true;
        }

        if (!SvgSceneCompiler.TryCompile(fragmentDocument, measureViewport, assetLoader, _sceneDocument.IgnoreAttributes, out var sceneDocument) ||
            sceneDocument is null)
        {
            return true;
        }

        var skPicture = SvgSceneRenderer.Render(sceneDocument);
        if (skPicture is null)
        {
            return true;
        }

        imageFilter = CreateFeImagePictureFilter(
            skFilterPrimitiveRegion,
            canvas => canvas.DrawPicture(skPicture),
            translateToPrimitiveRegion);
        return true;
    }

    private static ActiveLocalFeImageReferenceScope PushActiveLocalFeImageReference(FilterEffects.SvgImage svgImage, string href)
    {
        var key = CreateLocalFeImageReferenceKey(svgImage, href);
        s_activeLocalFeImageReferences ??= new HashSet<string>(StringComparer.Ordinal);
        return s_activeLocalFeImageReferences.Add(key)
            ? new ActiveLocalFeImageReferenceScope(key)
            : default;
    }

    private static string CreateLocalFeImageReferenceKey(FilterEffects.SvgImage svgImage, string href)
    {
        var documentKey = svgImage.OwnerDocument?.BaseUri?.OriginalString ?? string.Empty;
        var owningFilterKey = GetAncestorFilter(svgImage)?.ID ?? string.Empty;
        return string.Join("|", documentKey, owningFilterKey, href.Trim());
    }

    private readonly struct ActiveLocalFeImageReferenceScope : IDisposable
    {
        private readonly string? _key;

        public ActiveLocalFeImageReferenceScope(string key)
        {
            _key = key;
            IsEntered = true;
        }

        public bool IsEntered { get; }

        public void Dispose()
        {
            if (IsEntered && _key is { } key)
            {
                s_activeLocalFeImageReferences?.Remove(key);
            }
        }
    }

    private SKImageFilter? CreateFeImagePictureFilter(SKRect primitiveRegion, Action<SKCanvas> drawContent, bool translateToPrimitiveRegion = true)
    {
        var isAxisAlignedScaleTranslate = IsAxisAlignedScaleTranslate(_targetTransform);
        var globalFilterRegion = _targetTransform.MapRect(_skFilterRegion);
        var globalPrimitiveRegion = _targetTransform.MapRect(primitiveRegion);

        if (!IsUsableRegion(globalFilterRegion) ||
            !IsUsableRegion(globalPrimitiveRegion) ||
            !_targetTransform.TryInvert(out var inverseTargetTransform))
        {
            return default;
        }

        _usesGlobalFeImageCoordinates = true;
        _usesNonAxisFeImageCoordinates |= !isAxisAlignedScaleTranslate;
        var useGlobalLayer = !isAxisAlignedScaleTranslate &&
            _primitives.Count == 1 &&
            _primitives[0].FilterPrimitive is FilterEffects.SvgImage;
        _usesGlobalLayer |= useGlobalLayer;

        var localCullRect = useGlobalLayer
            ? globalFilterRegion
            : inverseTargetTransform.MapRect(globalFilterRegion);
        if (!IsUsableRegion(localCullRect))
        {
            localCullRect = primitiveRegion;
        }

        if (!isAxisAlignedScaleTranslate && !useGlobalLayer)
        {
            var inflation = Math.Max(localCullRect.Width, localCullRect.Height) * 16f;
            localCullRect = SKRect.Create(
                localCullRect.Left - inflation,
                localCullRect.Top - inflation,
                localCullRect.Width + (inflation * 2f),
                localCullRect.Height + (inflation * 2f));
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(localCullRect);
        if (isAxisAlignedScaleTranslate)
        {
            canvas.ClipPath(CreateInverseMappedRectClip(globalPrimitiveRegion, inverseTargetTransform), SKClipOperation.Intersect, true);
            canvas.SetMatrix(CreateFeImageRootTransform(globalPrimitiveRegion, inverseTargetTransform, translateToPrimitiveRegion));
        }
        else if (useGlobalLayer)
        {
            canvas.ClipRect(globalPrimitiveRegion, SKClipOperation.Intersect, true);
            canvas.SetMatrix(CreateFeImageGlobalRootTransform(globalPrimitiveRegion, translateToPrimitiveRegion));
        }
        else
        {
            canvas.ClipRect(globalPrimitiveRegion, SKClipOperation.Intersect, true);
            canvas.SetMatrix(CreateFeImageRootTransform(globalPrimitiveRegion, inverseTargetTransform, translateToPrimitiveRegion));
        }

        drawContent(canvas);
        var picture = recorder.EndRecording();

        return SKImageFilter.CreatePicture(picture, localCullRect);
    }

    private SKMatrix CreateFeImageRootTransform(SKRect globalPrimitiveRegion, SKMatrix inverseTargetTransform, bool translateToPrimitiveRegion)
    {
        DecomposeScale(_targetTransform, out var scaleX, out var scaleY);
        var globalRootTransform = new SKMatrix
        {
            ScaleX = scaleX,
            ScaleY = scaleY,
            TransX = translateToPrimitiveRegion ? globalPrimitiveRegion.Left : 0f,
            TransY = translateToPrimitiveRegion ? globalPrimitiveRegion.Top : 0f,
            Persp2 = 1f
        };

        return inverseTargetTransform.PreConcat(globalRootTransform);
    }

    private SKMatrix CreateFeImageGlobalRootTransform(SKRect globalPrimitiveRegion, bool translateToPrimitiveRegion)
    {
        DecomposeScale(_targetTransform, out var scaleX, out var scaleY);
        return new SKMatrix
        {
            ScaleX = scaleX,
            ScaleY = scaleY,
            TransX = translateToPrimitiveRegion ? globalPrimitiveRegion.Left : 0f,
            TransY = translateToPrimitiveRegion ? globalPrimitiveRegion.Top : 0f,
            Persp2 = 1f
        };
    }

    private static ClipPath CreateInverseMappedRectClip(SKRect rect, SKMatrix inverseTransform)
    {
        var path = new SKPath();
        var topLeft = inverseTransform.MapPoint(new SKPoint(rect.Left, rect.Top));
        var topRight = inverseTransform.MapPoint(new SKPoint(rect.Right, rect.Top));
        var bottomRight = inverseTransform.MapPoint(new SKPoint(rect.Right, rect.Bottom));
        var bottomLeft = inverseTransform.MapPoint(new SKPoint(rect.Left, rect.Bottom));

        path.MoveTo(topLeft.X, topLeft.Y);
        path.LineTo(topRight.X, topRight.Y);
        path.LineTo(bottomRight.X, bottomRight.Y);
        path.LineTo(bottomLeft.X, bottomLeft.Y);
        path.Close();

        var clipPath = new ClipPath();
        clipPath.Clips!.Add(new PathClip
        {
            Path = path,
            Transform = SKMatrix.Identity
        });

        return clipPath;
    }

    private static SKMatrix CreateRectMapping(SKRect source, SKRect destination)
    {
        var scaleX = source.Width > 0f ? destination.Width / source.Width : 1f;
        var scaleY = source.Height > 0f ? destination.Height / source.Height : 1f;

        return new SKMatrix
        {
            ScaleX = scaleX,
            ScaleY = scaleY,
            TransX = destination.Left - (source.Left * scaleX),
            TransY = destination.Top - (source.Top * scaleY),
            Persp2 = 1f
        };
    }

    private static void DecomposeScale(SKMatrix matrix, out float scaleX, out float scaleY)
    {
        scaleX = (float)Math.Sqrt((matrix.ScaleX * matrix.ScaleX) + (matrix.SkewX * matrix.SkewX));
        scaleY = (float)Math.Sqrt((matrix.SkewY * matrix.SkewY) + (matrix.ScaleY * matrix.ScaleY));

        if (scaleX <= 0f)
        {
            scaleX = 1f;
        }

        if (scaleY <= 0f)
        {
            scaleY = 1f;
        }
    }
}

using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using ShimSkiaSharp;
using Svg.Skia.TypefaceProviders;

namespace Svg.Skia;

public partial class SkiaModel
{

    private static void AddValues<T>(ref RevisionBuilder hash, T[]? values)
    {
        if (values is null)
        {
            hash.Add(0);
            return;
        }

        hash.Add(values.Length);
        for (var i = 0; i < values.Length; i++)
        {
            hash.Add(values[i]);
        }
    }

    /// <summary>
    /// Hashes encoded bytes eight at a time (#602). Images may be edited in place (a supported use), so every byte is
    /// still read, but in a word-wise pass instead of one generic hash step per byte.
    /// </summary>
    private static void AddBytes(ref RevisionBuilder hash, byte[]? bytes)
    {
        if (bytes is null)
        {
            hash.Add(0);
            return;
        }

        hash.Add(bytes.Length);
        var span = bytes.AsSpan();
        var words = MemoryMarshal.Cast<byte, ulong>(span);
        for (var i = 0; i < words.Length; i++)
        {
            hash.Add(words[i]);
        }

        for (var i = words.Length * sizeof(ulong); i < span.Length; i++)
        {
            hash.Add(span[i]);
        }
    }

    private static void AddPoints(ref RevisionBuilder hash, IList<SKPoint>? points)
    {
        if (points is null)
        {
            hash.Add(0);
            return;
        }

        hash.Add(points.Count);
        for (var i = 0; i < points.Count; i++)
        {
            hash.Add(points[i].X);
            hash.Add(points[i].Y);
        }
    }

    private static int GetPathRevision(ShimSkiaSharp.SKPath path)
    {
        var hash = new RevisionBuilder();
        hash.Add(path.Version);

        var commands = path.Commands;
        if (commands is null)
        {
            hash.Add(0);
            return hash.ToRevision();
        }

        hash.Add(commands.Count);
        for (var i = 0; i < commands.Count; i++)
        {
            hash.Add(commands[i].GetType());

            switch (commands[i])
            {
                case AddCirclePathCommand addCirclePathCommand:
                    hash.Add(addCirclePathCommand.X);
                    hash.Add(addCirclePathCommand.Y);
                    hash.Add(addCirclePathCommand.Radius);
                    break;
                case AddOvalPathCommand addOvalPathCommand:
                    hash.Add(addOvalPathCommand.Rect);
                    break;
                case AddPolyPathCommand addPolyPathCommand:
                    hash.Add(addPolyPathCommand.Close);
                    AddPoints(ref hash, addPolyPathCommand.Points);
                    break;
                case AddRectPathCommand addRectPathCommand:
                    hash.Add(addRectPathCommand.Rect);
                    break;
                case AddRoundRectPathCommand addRoundRectPathCommand:
                    hash.Add(addRoundRectPathCommand.Rect);
                    hash.Add(addRoundRectPathCommand.Rx);
                    hash.Add(addRoundRectPathCommand.Ry);
                    break;
                case ArcToPathCommand arcToPathCommand:
                    hash.Add(arcToPathCommand.Rx);
                    hash.Add(arcToPathCommand.Ry);
                    hash.Add(arcToPathCommand.XAxisRotate);
                    hash.Add(arcToPathCommand.LargeArc);
                    hash.Add(arcToPathCommand.Sweep);
                    hash.Add(arcToPathCommand.X);
                    hash.Add(arcToPathCommand.Y);
                    break;
                case ClosePathCommand:
                    break;
                case CubicToPathCommand cubicToPathCommand:
                    hash.Add(cubicToPathCommand.X0);
                    hash.Add(cubicToPathCommand.Y0);
                    hash.Add(cubicToPathCommand.X1);
                    hash.Add(cubicToPathCommand.Y1);
                    hash.Add(cubicToPathCommand.X2);
                    hash.Add(cubicToPathCommand.Y2);
                    break;
                case LineToPathCommand lineToPathCommand:
                    hash.Add(lineToPathCommand.X);
                    hash.Add(lineToPathCommand.Y);
                    break;
                case MoveToPathCommand moveToPathCommand:
                    hash.Add(moveToPathCommand.X);
                    hash.Add(moveToPathCommand.Y);
                    break;
                case QuadToPathCommand quadToPathCommand:
                    hash.Add(quadToPathCommand.X0);
                    hash.Add(quadToPathCommand.Y0);
                    hash.Add(quadToPathCommand.X1);
                    hash.Add(quadToPathCommand.Y1);
                    break;
            }
        }

        return hash.ToRevision();
    }

    private static int GetRenderPathCacheRevision(ShimSkiaSharp.SKPath path)
    {
        var commands = path.Commands;
        if (commands is null)
        {
            return path.Version;
        }

        for (var i = 0; i < commands.Count; i++)
        {
            if (commands[i] is AddPolyPathCommand)
            {
                return GetPathRevision(path);
            }
        }

        return path.Version;
    }

    private static bool TryCreateSmallPolyPathCacheKey(ShimSkiaSharp.SKPath path, out SmallPolyPathCacheKey key)
    {
        key = default;

        if (path.Commands is not { Count: 1 } commands ||
            commands[0] is not AddPolyPathCommand addPoly ||
            addPoly.Points is not { } points ||
            points.Count < 3 ||
            points.Count > SmallPolyPathCacheKey.MaxPointCount)
        {
            return false;
        }

        key = new SmallPolyPathCacheKey(path.FillType, addPoly.Close, points);
        return true;
    }

    private static int GetSmallPolyPathRevision(ShimSkiaSharp.SKPath path, SmallPolyPathCacheKey key)
    {
        var hash = new RevisionBuilder();
        hash.Add(path.Version);
        hash.Add(1);
        hash.Add(typeof(AddPolyPathCommand));
        hash.Add(key.Close);
        hash.Add(key.Count);
        hash.Add(key.X0);
        hash.Add(key.Y0);
        hash.Add(key.X1);
        hash.Add(key.Y1);
        hash.Add(key.X2);
        hash.Add(key.Y2);
        if (key.Count > 3)
        {
            hash.Add(key.X3);
            hash.Add(key.Y3);
        }

        return hash.ToRevision();
    }

    private void CacheSmallPolyRenderPath(SmallPolyPathCacheKey key, SkiaSharp.SKPath path)
    {
        // Second-chance eviction keeps the paths in use (#603).
        _smallPolyNativePathCache.TrimIfOver(NativePathValueCacheLimit - 1);
        _smallPolyNativePathCache[key] = path;
    }

    private static int GetImageRevision(ShimSkiaSharp.SKImage image)
    {
        var hash = new RevisionBuilder();
        hash.Add(image.Version);
        hash.Add(image.Width);
        hash.Add(image.Height);
        AddBytes(ref hash, image.Data);
        return hash.ToRevision();
    }

    private static int GetTypefaceRevision(ShimSkiaSharp.SKTypeface? typeface)
    {
        if (typeface is null)
        {
            return 0;
        }

        var hash = new RevisionBuilder();
        hash.Add(typeface.FamilyName);
        hash.Add(typeface.FontWeight);
        hash.Add(typeface.FontWidth);
        hash.Add(typeface.FontSlant);
        return hash.ToRevision();
    }

    private static RevisionVisitedSetLease RentRevisionVisitedSet()
    {
        var visited = s_revisionVisitedSet;
        if (visited is null)
        {
            return new RevisionVisitedSetLease(new HashSet<object>(ObjectReferenceEqualityComparer<object>.Instance));
        }

        s_revisionVisitedSet = null;
        return new RevisionVisitedSetLease(visited);
    }

    private static bool TryGetPaintRevision(ShimSkiaSharp.SKPaint paint, out int revision)
    {
        using var visited = RentRevisionVisitedSet();
        return TryGetPaintRevision(paint, visited.Visited, out revision);
    }

    private static bool TryGetShaderRevision(ShimSkiaSharp.SKShader shader, out int revision)
    {
        using var visited = RentRevisionVisitedSet();
        return TryGetShaderRevision(shader, visited.Visited, out revision);
    }

    private static bool TryGetColorFilterRevision(ShimSkiaSharp.SKColorFilter colorFilter, out int revision)
    {
        using var visited = RentRevisionVisitedSet();
        return TryGetColorFilterRevision(colorFilter, visited.Visited, out revision);
    }

    private static bool TryGetPathEffectRevision(ShimSkiaSharp.SKPathEffect pathEffect, out int revision)
    {
        using var visited = RentRevisionVisitedSet();
        return TryGetPathEffectRevision(pathEffect, visited.Visited, out revision);
    }

    private static bool TryGetImageFilterRevision(ShimSkiaSharp.SKImageFilter imageFilter, out int revision)
    {
        using var visited = RentRevisionVisitedSet();
        return TryGetImageFilterRevision(imageFilter, visited.Visited, out revision);
    }

    private static bool TryGetPictureRevision(ShimSkiaSharp.SKPicture picture, out int revision)
    {
        using var visited = RentRevisionVisitedSet();
        return TryGetPictureRevision(picture, visited.Visited, out revision);
    }

    private static bool TryGetFontRevision(ShimSkiaSharp.SKFont? font, HashSet<object> visited, out int revision)
    {
        if (font is null)
        {
            revision = 0;
            return true;
        }

        if (!visited.Add(font))
        {
            revision = 0;
            return false;
        }

        try
        {
            var hash = new RevisionBuilder();
            hash.Add(font.Version);
            hash.Add(GetTypefaceRevision(font.Typeface));
            hash.Add(font.Size);
            hash.Add(font.ScaleX);
            hash.Add(font.SkewX);
            hash.Add(font.Subpixel);
            hash.Add(font.Embolden);
            hash.Add(font.Edging);
            revision = hash.ToRevision();
            return true;
        }
        finally
        {
            visited.Remove(font);
        }
    }

    private static bool TryGetTextBlobRevision(ShimSkiaSharp.SKTextBlob? textBlob, HashSet<object> visited, out int revision)
    {
        if (textBlob is null)
        {
            revision = 0;
            return true;
        }

        if (!visited.Add(textBlob))
        {
            revision = 0;
            return false;
        }

        try
        {
            if (!TryGetFontRevision(textBlob.Font, visited, out var fontRevision))
            {
                revision = 0;
                return false;
            }

            var hash = new RevisionBuilder();
            hash.Add(textBlob.Text);
            AddValues(ref hash, textBlob.Glyphs);
            AddValues(ref hash, textBlob.Points);
            hash.Add(fontRevision);
            revision = hash.ToRevision();
            return true;
        }
        finally
        {
            visited.Remove(textBlob);
        }
    }

    private static bool TryGetClipPathRevision(ShimSkiaSharp.ClipPath? clipPath, HashSet<object> visited, out int revision)
    {
        using var processingScope = SvgProcessingLimits.Enter("render resource traversal");
        if (clipPath is null)
        {
            revision = 0;
            return true;
        }

        if (!visited.Add(clipPath))
        {
            revision = 0;
            return false;
        }

        try
        {
            var hash = new RevisionBuilder();
            hash.Add(clipPath.Transform);

            if (!TryGetClipPathRevision(clipPath.Clip, visited, out var nestedClipRevision))
            {
                revision = 0;
                return false;
            }

            hash.Add(nestedClipRevision);

            if (clipPath.Clips is null)
            {
                hash.Add(0);
            }
            else
            {
                hash.Add(clipPath.Clips.Count);
                for (var i = 0; i < clipPath.Clips.Count; i++)
                {
                    if (!TryGetPathClipRevision(clipPath.Clips[i], visited, out var pathClipRevision))
                    {
                        revision = 0;
                        return false;
                    }

                    hash.Add(pathClipRevision);
                }
            }

            revision = hash.ToRevision();
            return true;
        }
        finally
        {
            visited.Remove(clipPath);
        }
    }

    private static bool TryGetPathClipRevision(ShimSkiaSharp.PathClip? pathClip, HashSet<object> visited, out int revision)
    {
        using var processingScope = SvgProcessingLimits.Enter("render resource traversal");
        if (pathClip is null)
        {
            revision = 0;
            return true;
        }

        if (!visited.Add(pathClip))
        {
            revision = 0;
            return false;
        }

        try
        {
            if (!TryGetClipPathRevision(pathClip.Clip, visited, out var nestedClipRevision))
            {
                revision = 0;
                return false;
            }

            var hash = new RevisionBuilder();
            hash.Add(pathClip.Path is null ? 0 : GetPathRevision(pathClip.Path));
            hash.Add(pathClip.Transform);
            hash.Add(nestedClipRevision);
            revision = hash.ToRevision();
            return true;
        }
        finally
        {
            visited.Remove(pathClip);
        }
    }

    private static bool TryGetShaderRevision(ShimSkiaSharp.SKShader? shader, HashSet<object> visited, out int revision)
    {
        using var processingScope = SvgProcessingLimits.Enter("render resource traversal");
        if (shader is null)
        {
            revision = 0;
            return true;
        }

        if (!visited.Add(shader))
        {
            revision = 0;
            return false;
        }

        try
        {
            var hash = new RevisionBuilder();
            hash.Add(shader.GetType());

            switch (shader)
            {
                case ColorShader colorShader:
                    hash.Add(colorShader.Color);
                    hash.Add(colorShader.ColorSpace);
                    break;
                case LinearGradientShader linearGradientShader:
                    hash.Add(linearGradientShader.Start);
                    hash.Add(linearGradientShader.End);
                    hash.Add(linearGradientShader.ColorSpace);
                    hash.Add(linearGradientShader.Mode);
                    hash.Add(linearGradientShader.LocalMatrix);
                    AddValues(ref hash, linearGradientShader.Colors);
                    AddValues(ref hash, linearGradientShader.ColorPos);
                    break;
                case PerlinNoiseFractalNoiseShader perlinNoiseFractalNoiseShader:
                    hash.Add(perlinNoiseFractalNoiseShader.BaseFrequencyX);
                    hash.Add(perlinNoiseFractalNoiseShader.BaseFrequencyY);
                    hash.Add(perlinNoiseFractalNoiseShader.NumOctaves);
                    hash.Add(perlinNoiseFractalNoiseShader.Seed);
                    hash.Add(perlinNoiseFractalNoiseShader.TileSize);
                    break;
                case PerlinNoiseTurbulenceShader perlinNoiseTurbulenceShader:
                    hash.Add(perlinNoiseTurbulenceShader.BaseFrequencyX);
                    hash.Add(perlinNoiseTurbulenceShader.BaseFrequencyY);
                    hash.Add(perlinNoiseTurbulenceShader.NumOctaves);
                    hash.Add(perlinNoiseTurbulenceShader.Seed);
                    hash.Add(perlinNoiseTurbulenceShader.TileSize);
                    break;
                case PictureShader pictureShader:
                    hash.Add(pictureShader.TmX);
                    hash.Add(pictureShader.TmY);
                    hash.Add(pictureShader.LocalMatrix);
                    hash.Add(pictureShader.Tile);
                    if (!TryGetPictureRevision(pictureShader.Src, visited, out var pictureRevision))
                    {
                        revision = 0;
                        return false;
                    }
                    hash.Add(pictureRevision);
                    break;
                case RadialGradientShader radialGradientShader:
                    hash.Add(radialGradientShader.Center);
                    hash.Add(radialGradientShader.Radius);
                    hash.Add(radialGradientShader.ColorSpace);
                    hash.Add(radialGradientShader.Mode);
                    hash.Add(radialGradientShader.LocalMatrix);
                    AddValues(ref hash, radialGradientShader.Colors);
                    AddValues(ref hash, radialGradientShader.ColorPos);
                    break;
                case TwoPointConicalGradientShader twoPointConicalGradientShader:
                    hash.Add(twoPointConicalGradientShader.Start);
                    hash.Add(twoPointConicalGradientShader.StartRadius);
                    hash.Add(twoPointConicalGradientShader.End);
                    hash.Add(twoPointConicalGradientShader.EndRadius);
                    hash.Add(twoPointConicalGradientShader.ColorSpace);
                    hash.Add(twoPointConicalGradientShader.Mode);
                    hash.Add(twoPointConicalGradientShader.LocalMatrix);
                    AddValues(ref hash, twoPointConicalGradientShader.Colors);
                    AddValues(ref hash, twoPointConicalGradientShader.ColorPos);
                    break;
                default:
                    revision = 0;
                    return false;
            }

            revision = hash.ToRevision();
            return true;
        }
        finally
        {
            visited.Remove(shader);
        }
    }

    private static bool TryGetColorFilterRevision(ShimSkiaSharp.SKColorFilter? colorFilter, HashSet<object> visited, out int revision)
    {
        if (colorFilter is null)
        {
            revision = 0;
            return true;
        }

        if (!visited.Add(colorFilter))
        {
            revision = 0;
            return false;
        }

        try
        {
            var hash = new RevisionBuilder();
            hash.Add(colorFilter.GetType());

            switch (colorFilter)
            {
                case BlendModeColorFilter blendModeColorFilter:
                    hash.Add(blendModeColorFilter.Color);
                    hash.Add(blendModeColorFilter.Mode);
                    break;
                case ColorMatrixColorFilter colorMatrixColorFilter:
                    AddValues(ref hash, colorMatrixColorFilter.Matrix);
                    break;
                case LumaColorColorFilter:
                    break;
                case GammaColorFilter gammaColorFilter:
                    hash.Add(gammaColorFilter.SrgbToLinear);
                    break;
                case TableColorFilter tableColorFilter:
                    AddValues(ref hash, tableColorFilter.TableA);
                    AddValues(ref hash, tableColorFilter.TableR);
                    AddValues(ref hash, tableColorFilter.TableG);
                    AddValues(ref hash, tableColorFilter.TableB);
                    break;
                default:
                    revision = 0;
                    return false;
            }

            revision = hash.ToRevision();
            return true;
        }
        finally
        {
            visited.Remove(colorFilter);
        }
    }
}

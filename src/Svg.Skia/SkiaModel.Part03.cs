using System;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.Skia.TypefaceProviders;

namespace Svg.Skia;

public partial class SkiaModel
{
    /// <summary>
    /// Skia's rounded-rectangle point index for (left + rx, top) when added clockwise; the shim's
    /// <see cref="AddRoundRectPathCommand"/> starts there (SVG 1.1 rect outline, §9.2).
    /// </summary>
    internal const uint RoundRectStartIndex = 0;


    private void ApplyTypefaceAdjustments(SKTypeface? sourceTypeface, SkiaSharp.SKFont targetFont, bool suppressSyntheticBold)
    {
        if (ShouldEmboldenTypeface(sourceTypeface, targetFont.Typeface, suppressSyntheticBold))
        {
            targetFont.Embolden = true;
        }

        // Embedded families may have only upright font data even when their platform
        // typeface simulates italic. Preserve an explicit skew and never shear a real
        // italic/oblique face a second time.
        if (targetFont.SkewX == 0f &&
            sourceTypeface?.FontSlant is SKFontStyleSlant.Italic or SKFontStyleSlant.Oblique &&
            targetFont.Typeface?.FontSlant == SkiaSharp.SKFontStyleSlant.Upright)
        {
            targetFont.SkewX = SyntheticObliqueSkewX;
        }
    }

    private bool ShouldEmboldenTypeface(SKTypeface? sourceTypeface, SkiaSharp.SKTypeface? targetTypeface, bool suppressSyntheticBold)
    {
        if (suppressSyntheticBold || sourceTypeface is null)
        {
            return false;
        }

        var desiredWeight = (int)ToSKFontStyleWeight(sourceTypeface.FontWeight);
        if (targetTypeface is null)
        {
            return !HasExplicitTypeface(sourceTypeface) &&
                   desiredWeight > (int)SkiaSharp.SKFontStyleWeight.Normal;
        }

        return targetTypeface.FontWeight < desiredWeight;
    }

    private SkiaSharp.SKTextBlob? GetCachedPositionedTextBlob(
        DrawTextBlobCanvasCommand command,
        SkiaSharp.SKFont font)
    {
        var textBlob = command.TextBlob;
        if (textBlob?.Points is null)
        {
            return null;
        }

        var signature = new FontSignature(font);
        lock (_positionedTextCacheLock)
        {
            PositionedTextCache? cached = null;
            if (_positionedTextCache.TryGetValue(command, out var existing))
            {
                if (existing.Signature.Equals(signature))
                {
                    if (existing.TextBlob.Handle != IntPtr.Zero)
                    {
                        return existing.TextBlob;
                    }

                    cached = existing;
                }
                else
                {
                    cached = existing;
                }

                _positionedTextCache.Remove(command);
            }

            var points = ToSKPoints(textBlob.Points);
            SkiaSharp.SKTextBlob? created;
            if (textBlob.Glyphs is { Length: > 0 })
            {
                using var builder = new SkiaSharp.SKTextBlobBuilder();
                builder.AddPositionedRun(textBlob.Glyphs, font, points);
                created = builder.Build();
            }
            else if (textBlob.Text is not null)
            {
                created = SkiaSharp.SKTextBlob.CreatePositioned(textBlob.Text, font, points);
            }
            else
            {
                return null;
            }

            if (created is null)
            {
                return null;
            }

            if (cached is not null && cached.TextBlob.Handle != IntPtr.Zero)
            {
                cached.TextBlob.Dispose();
            }

            _positionedTextCache.Add(command, new PositionedTextCache(signature, created));
            _positionedTextCacheRefs.Add(new WeakReference<SkiaSharp.SKTextBlob>(created));
            TrimPositionedTextCacheRefsIfNeeded();
            return created;
        }
    }

    private bool TryGetOrCreateShapedTextBlob(
        DrawTextCanvasCommand command,
        SkiaSharp.SKFont font,
        string? fontFeatureSettings,
        string? fontKerning,
        string? fontVariantLigatures,
        out SkiaSharp.SKTextBlob textBlob,
        out float width,
        out bool disposeAfterUse)
    {
        textBlob = null!;
        width = 0f;
        disposeAfterUse = false;
        if (string.IsNullOrEmpty(command.Text) || font.Typeface is null)
        {
            return false;
        }

        var signature = new ShapedTextSignature(
            new FontSignature(font),
            fontFeatureSettings,
            fontKerning,
            fontVariantLigatures);

        if (!_cacheShapedTextBlobsForCurrentPicture)
        {
            if (!TryCreateShapedTextBlob(
                    command,
                    font,
                    fontFeatureSettings,
                    fontKerning,
                    fontVariantLigatures,
                    signature,
                    useLayoutCache: true,
                    out textBlob,
                    out width))
            {
                return false;
            }

            disposeAfterUse = true;
            return true;
        }

        lock (_positionedTextCacheLock)
        {
            ShapedTextCache? cached = null;
            var shapedTextCache = _shapedTextCache ??= new ConditionalWeakTable<DrawTextCanvasCommand, ShapedTextCache>();
            if (shapedTextCache.TryGetValue(command, out var existing))
            {
                if (existing.Signature.Equals(signature))
                {
                    if (existing.TextBlob.Handle != IntPtr.Zero)
                    {
                        textBlob = existing.TextBlob;
                        width = existing.Width;
                        return true;
                    }

                    cached = existing;
                }
                else
                {
                    cached = existing;
                }

                shapedTextCache.Remove(command);
            }

            if (!TryCreateShapedTextBlob(
                    command,
                    font,
                    fontFeatureSettings,
                    fontKerning,
                    fontVariantLigatures,
                    signature,
                    useLayoutCache: false,
                    out var created,
                    out var createdWidth))
            {
                DisposeCachedTextBlob(cached?.TextBlob);
                return false;
            }

            DisposeCachedTextBlob(cached?.TextBlob);
            shapedTextCache.Add(command, new ShapedTextCache(signature, created, createdWidth));
            _positionedTextCacheRefs.Add(new WeakReference<SkiaSharp.SKTextBlob>(created));
            TrimPositionedTextCacheRefsIfNeeded();
            textBlob = created;
            width = createdWidth;
            return true;
        }
    }

    private bool TryCreateShapedTextBlob(
        DrawTextCanvasCommand command,
        SkiaSharp.SKFont font,
        string? fontFeatureSettings,
        string? fontKerning,
        string? fontVariantLigatures,
        ShapedTextSignature signature,
        bool useLayoutCache,
        out SkiaSharp.SKTextBlob textBlob,
        out float width)
    {
        textBlob = null!;
        width = 0f;
        if (useLayoutCache &&
            TryGetCachedShapedTextLayout(command.Text, signature, out var cachedResult))
        {
            return TryCreatePositionedShapedTextBlob(cachedResult, command.X, command.Y, font, out textBlob, out width);
        }

        if (!TryShapeText(
                command.Text,
                useLayoutCache ? 0f : command.X,
                useLayoutCache ? 0f : command.Y,
                font,
                rightToLeft: null,
                fontFeatureSettings,
                fontKerning,
                fontVariantLigatures,
                out var result))
        {
            return false;
        }

        if (useLayoutCache)
        {
            CacheShapedTextLayout(command.Text, signature, result);
            return TryCreatePositionedShapedTextBlob(result, command.X, command.Y, font, out textBlob, out width);
        }

        return TryCreatePositionedShapedTextBlob(result, 0f, 0f, font, out textBlob, out width);
    }

    private static bool TryCreatePositionedShapedTextBlob(
        ShapedTextResult result,
        float x,
        float y,
        SkiaSharp.SKFont font,
        out SkiaSharp.SKTextBlob textBlob,
        out float width)
    {
        textBlob = null!;
        width = 0f;
        using var builder = new SkiaSharp.SKTextBlobBuilder();
        var points = x == 0f && y == 0f ? result.Points : OffsetShapedTextPoints(result.Points, x, y);
        builder.AddPositionedRun(result.Codepoints, font, points);
        var created = builder.Build();
        if (created is null)
        {
            return false;
        }

        textBlob = created;
        width = result.Width;
        return true;
    }

    private static SkiaSharp.SKPoint[] OffsetShapedTextPoints(SkiaSharp.SKPoint[] source, float x, float y)
    {
        var points = new SkiaSharp.SKPoint[source.Length];
        for (var i = 0; i < source.Length; i++)
        {
            points[i] = new SkiaSharp.SKPoint(source[i].X + x, source[i].Y + y);
        }

        return points;
    }

    private static void DisposeCachedTextBlob(SkiaSharp.SKTextBlob? textBlob)
    {
        if (textBlob is not null && textBlob.Handle != IntPtr.Zero)
        {
            textBlob.Dispose();
        }
    }

    public SkiaSharp.SKClipOperation ToSKClipOperation(SKClipOperation clipOperation)
    {
        return clipOperation switch
        {
            SKClipOperation.Difference => SkiaSharp.SKClipOperation.Difference,
            SKClipOperation.Intersect => SkiaSharp.SKClipOperation.Intersect,
            _ => SkiaSharp.SKClipOperation.Difference
        };
    }

    public SkiaSharp.SKPathFillType ToSKPathFillType(SKPathFillType pathFillType)
    {
        return pathFillType switch
        {
            SKPathFillType.Winding => SkiaSharp.SKPathFillType.Winding,
            SKPathFillType.EvenOdd => SkiaSharp.SKPathFillType.EvenOdd,
            _ => SkiaSharp.SKPathFillType.Winding
        };
    }

    public SKPathFillType FromSKPathFillType(SkiaSharp.SKPathFillType pathFillType)
    {
        return pathFillType switch
        {
            SkiaSharp.SKPathFillType.EvenOdd => SKPathFillType.EvenOdd,
            _ => SKPathFillType.Winding
        };
    }

    public SkiaSharp.SKPathArcSize ToSKPathArcSize(SKPathArcSize pathArcSize)
    {
        return pathArcSize switch
        {
            SKPathArcSize.Small => SkiaSharp.SKPathArcSize.Small,
            SKPathArcSize.Large => SkiaSharp.SKPathArcSize.Large,
            _ => SkiaSharp.SKPathArcSize.Small
        };
    }

    public SkiaSharp.SKPathDirection ToSKPathDirection(SKPathDirection pathDirection)
    {
        return pathDirection switch
        {
            SKPathDirection.Clockwise => SkiaSharp.SKPathDirection.Clockwise,
            SKPathDirection.CounterClockwise => SkiaSharp.SKPathDirection.CounterClockwise,
            _ => SkiaSharp.SKPathDirection.Clockwise
        };
    }

    public void ToSKPath(PathCommand pathCommand, SkiaSharp.SKPath skPath)
    {
        switch (pathCommand)
        {
            case MoveToPathCommand moveToPathCommand:
                {
                    var x = moveToPathCommand.X;
                    var y = moveToPathCommand.Y;
                    skPath.MoveTo(x, y);
                    break;
                }
            case LineToPathCommand lineToPathCommand:
                {
                    var x = lineToPathCommand.X;
                    var y = lineToPathCommand.Y;
                    skPath.LineTo(x, y);
                    break;
                }
            case ArcToPathCommand arcToPathCommand:
                {
                    var rx = arcToPathCommand.Rx;
                    var ry = arcToPathCommand.Ry;
                    var xAxisRotate = arcToPathCommand.XAxisRotate;
                    var largeArc = ToSKPathArcSize(arcToPathCommand.LargeArc);
                    var sweep = ToSKPathDirection(arcToPathCommand.Sweep);
                    var x = arcToPathCommand.X;
                    var y = arcToPathCommand.Y;
                    skPath.ArcTo(rx, ry, xAxisRotate, largeArc, sweep, x, y);
                    break;
                }
            case QuadToPathCommand quadToPathCommand:
                {
                    var x0 = quadToPathCommand.X0;
                    var y0 = quadToPathCommand.Y0;
                    var x1 = quadToPathCommand.X1;
                    var y1 = quadToPathCommand.Y1;
                    skPath.QuadTo(x0, y0, x1, y1);
                    break;
                }
            case CubicToPathCommand cubicToPathCommand:
                {
                    var x0 = cubicToPathCommand.X0;
                    var y0 = cubicToPathCommand.Y0;
                    var x1 = cubicToPathCommand.X1;
                    var y1 = cubicToPathCommand.Y1;
                    var x2 = cubicToPathCommand.X2;
                    var y2 = cubicToPathCommand.Y2;
                    skPath.CubicTo(x0, y0, x1, y1, x2, y2);
                    break;
                }
            case ClosePathCommand _:
                {
                    skPath.Close();
                    break;
                }
            case AddRectPathCommand addRectPathCommand:
                {
                    var rect = ToSKRect(addRectPathCommand.Rect);
                    skPath.AddRect(rect);
                    break;
                }
            case AddRoundRectPathCommand addRoundRectPathCommand:
                {
                    var rect = ToSKRect(addRoundRectPathCommand.Rect);
                    var rx = addRoundRectPathCommand.Rx;
                    var ry = addRoundRectPathCommand.Ry;
                    // SVG 1.1 §9.2 / §11.4: a rounded rect's outline starts at (x + rx, y) and runs clockwise,
                    // so dashes start there. SkiaSharp's default start (index 6) is on the left edge.
                    skPath.AddRoundRect(new SkiaSharp.SKRoundRect(rect, rx, ry), SkiaSharp.SKPathDirection.Clockwise, RoundRectStartIndex);
                    break;
                }
            case AddOvalPathCommand addOvalPathCommand:
                {
                    var rect = ToSKRect(addOvalPathCommand.Rect);
                    skPath.AddOval(rect);
                    break;
                }
            case AddCirclePathCommand addCirclePathCommand:
                {
                    var x = addCirclePathCommand.X;
                    var y = addCirclePathCommand.Y;
                    var radius = addCirclePathCommand.Radius;
                    skPath.AddCircle(x, y, radius);
                    break;
                }
            case AddPolyPathCommand addPolyPathCommand:
                {
                    if (addPolyPathCommand.Points is { })
                    {
                        var points = ToSKPoints(addPolyPathCommand.Points);
                        var close = addPolyPathCommand.Close;
                        skPath.AddPoly(points, close);
                    }
                    break;
                }
        }
    }

    public SkiaSharp.SKPath ToSKPath(SKPath path)
    {
        var skPath = new SkiaSharp.SKPath
        {
            FillType = ToSKPathFillType(path.FillType)
        };

        if (path.Commands is null)
        {
            return skPath;
        }

        foreach (var pathCommand in path.Commands)
        {
            ToSKPath(pathCommand, skPath);
        }

        return skPath;
    }

    public SKPath FromSKPath(SkiaSharp.SKPath skPath)
    {
        var path = new SKPath
        {
            FillType = FromSKPathFillType(skPath.FillType)
        };

        using var iter = skPath.CreateRawIterator();
        var pts = new SkiaSharp.SKPoint[4];
        while (true)
        {
            var verb = iter.Next(pts);
            switch (verb)
            {
                case SkiaSharp.SKPathVerb.Move:
                    path.Commands?.Add(new MoveToPathCommand(pts[0].X, pts[0].Y));
                    break;
                case SkiaSharp.SKPathVerb.Line:
                    path.Commands?.Add(new LineToPathCommand(pts[1].X, pts[1].Y));
                    break;
                case SkiaSharp.SKPathVerb.Quad:
                case SkiaSharp.SKPathVerb.Conic:
                    path.Commands?.Add(new QuadToPathCommand(pts[1].X, pts[1].Y, pts[2].X, pts[2].Y));
                    break;
                case SkiaSharp.SKPathVerb.Cubic:
                    path.Commands?.Add(new CubicToPathCommand(pts[1].X, pts[1].Y, pts[2].X, pts[2].Y, pts[3].X, pts[3].Y));
                    break;
                case SkiaSharp.SKPathVerb.Close:
                    path.Commands?.Add(new ClosePathCommand());
                    break;
                case SkiaSharp.SKPathVerb.Done:
                    return path;
            }
        }
    }

    public SkiaSharp.SKPath? ToSKPath(ClipPath? clipPath)
    {
        using var processingScope = SvgProcessingLimits.Enter("native clip path conversion");
        if (clipPath?.Clips is null)
        {
            return null;
        }

        var skPathResult = default(SkiaSharp.SKPath);

        foreach (var clip in clipPath.Clips)
        {
            if (clip.Path is null)
            {
                return null;
            }

            var skPath = ToSKPath(clip.Path);
            var skPathClip = ToSKPath(clip.Clip);
            if (skPathClip is { })
                skPath = skPath.Op(skPathClip, SkiaSharp.SKPathOp.Intersect);

            if (clip.Transform is { })
            {
                var skMatrix = ToSKMatrix(clip.Transform.Value);
                skPath.Transform(skMatrix);
            }

            if (skPathResult is null)
            {
                skPathResult = skPath;
            }
            else
            {
                var result = skPathResult.Op(skPath, SkiaSharp.SKPathOp.Union);
                skPathResult = result;
            }
        }

        if (skPathResult is null && clipPath.Clip?.Clips is { })
        {
            skPathResult = ToSKPath(clipPath.Clip);
        }
        else if (skPathResult is { })
        {
            if (clipPath.Clip?.Clips is { })
            {
                var skPathClip = ToSKPath(clipPath.Clip);
                if (skPathClip is { })
                    skPathResult = skPathResult.Op(skPathClip, SkiaSharp.SKPathOp.Intersect);
            }
        }

        if (skPathResult is { } && clipPath.Transform is { })
        {
            var skMatrix = ToSKMatrix(clipPath.Transform.Value);
            skPathResult.Transform(skMatrix);
        }

        return skPathResult;
    }

    public SkiaSharp.SKPicture? ToSKPicture(SKPicture? picture)
    {
        using var processingScope = SvgProcessingLimits.Enter("native picture conversion");
        if (picture is null)
        {
            return null;
        }

        var skRect = ToSKRect(picture.CullRect);
        var commands = picture.Commands;
        using var skPictureRecorder = new SkiaSharp.SKPictureRecorder();
        using var skCanvas = skPictureRecorder.BeginRecording(skRect);

        var previousCacheShapedTextBlobs = _cacheShapedTextBlobsForCurrentPicture;
        var previousCacheComplexRenderPaints = _cacheComplexRenderPaintsForCurrentPicture;
        var cacheRepeatedPictureObjects = ShouldCacheRepeatedPictureObjects(picture);
        _cacheShapedTextBlobsForCurrentPicture = cacheRepeatedPictureObjects;
        _cacheComplexRenderPaintsForCurrentPicture = cacheRepeatedPictureObjects;
        try
        {
            if (commands is { Count: > 0 })
            {
                DrawPictureCommandsCore(picture, skCanvas, state: new DrawPictureState());
            }
            else
            {
                PreserveCullRect(skCanvas, skRect);
            }
        }
        finally
        {
            _cacheShapedTextBlobsForCurrentPicture = previousCacheShapedTextBlobs;
            _cacheComplexRenderPaintsForCurrentPicture = previousCacheComplexRenderPaints;
        }

        return skPictureRecorder.EndRecording();
    }
}

using System;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg;
using Svg.DataTypes;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal static partial class SvgScenePaintingService
{

    private static SKShader? CreateLinearGradient(
        SvgLinearGradientServer svgLinearGradientServer,
        SKRect skBounds,
        SvgVisualElement svgVisualElement,
        float opacity,
        DrawAttributes ignoreAttributes,
        SKColorSpace skColorSpace,
        GradientPaintCache? gradientPaintCache)
    {
        var svgReferencedGradientServers = GetLinkedGradientServers(svgLinearGradientServer, svgVisualElement);

        SvgGradientServer? firstSpreadMethod = null;
        SvgGradientServer? firstGradientTransform = null;
        SvgGradientServer? firstGradientUnits = null;
        SvgLinearGradientServer? firstX1 = null;
        SvgLinearGradientServer? firstY1 = null;
        SvgLinearGradientServer? firstX2 = null;
        SvgLinearGradientServer? firstY2 = null;

        for (var i = 0; i < svgReferencedGradientServers.Count; i++)
        {
            var p = svgReferencedGradientServers[i];
            if (firstSpreadMethod is null && SvgService.TryGetAttribute(p, "spreadMethod", out _))
            {
                firstSpreadMethod = p;
            }

            if (firstGradientTransform is null && p.GradientTransform is { Count: > 0 })
            {
                firstGradientTransform = p;
            }

            if (firstGradientUnits is null && SvgService.TryGetAttribute(p, "gradientUnits", out _))
            {
                firstGradientUnits = p;
            }

            if (p is not SvgLinearGradientServer gradientServerHref)
            {
                continue;
            }

            if (firstX1 is null && gradientServerHref.X1 != SvgUnit.None && SvgService.TryGetAttribute(gradientServerHref, "x1", out _))
            {
                firstX1 = gradientServerHref;
            }

            if (firstY1 is null && gradientServerHref.Y1 != SvgUnit.None && SvgService.TryGetAttribute(gradientServerHref, "y1", out _))
            {
                firstY1 = gradientServerHref;
            }

            var x2UnitCandidate = gradientServerHref.X2;
            if (firstX2 is null && x2UnitCandidate != SvgUnit.None && SvgService.TryGetAttribute(gradientServerHref, "x2", out _))
            {
                firstX2 = gradientServerHref;
            }

            if (firstY2 is null && gradientServerHref.Y2 != SvgUnit.None && SvgService.TryGetAttribute(gradientServerHref, "y2", out _))
            {
                firstY2 = gradientServerHref;
            }
        }

        var svgSpreadMethod = firstSpreadMethod?.SpreadMethod ?? SvgGradientSpreadMethod.Pad;
        var svgGradientTransform = firstGradientTransform?.GradientTransform;
        var svgGradientUnits = firstGradientUnits?.GradientUnits ?? SvgCoordinateUnits.ObjectBoundingBox;
        var x1Unit = firstX1?.X1 ?? new SvgUnit(SvgUnitType.Percentage, 0f);
        var y1Unit = firstY1?.Y1 ?? new SvgUnit(SvgUnitType.Percentage, 0f);
        var x2Unit = firstX2?.X2 ?? new SvgUnit(SvgUnitType.Percentage, 100f);
        var y2Unit = firstY2?.Y2 ?? new SvgUnit(SvgUnitType.Percentage, 0f);

        var normalizedX1 = x1Unit.Normalize(svgGradientUnits);
        var normalizedY1 = y1Unit.Normalize(svgGradientUnits);
        var normalizedX2 = x2Unit.Normalize(svgGradientUnits);
        var normalizedY2 = y2Unit.Normalize(svgGradientUnits);

        var x1 = normalizedX1.ToDeviceValue(UnitRenderingType.Horizontal, svgLinearGradientServer, skBounds);
        var y1 = normalizedY1.ToDeviceValue(UnitRenderingType.Vertical, svgLinearGradientServer, skBounds);
        var x2 = normalizedX2.ToDeviceValue(UnitRenderingType.Horizontal, svgLinearGradientServer, skBounds);
        var y2 = normalizedY2.ToDeviceValue(UnitRenderingType.Vertical, svgLinearGradientServer, skBounds);

        if (!IsFinite(x1) || !IsFinite(y1) || !IsFinite(x2) || !IsFinite(y2))
        {
            return null;
        }

        var isLinearRgb = skColorSpace == SKColorSpace.SrgbLinear;
        if (!TryCreateGradientStops(
                svgLinearGradientServer,
                svgReferencedGradientServers,
                opacity,
                ignoreAttributes,
                isLinearRgb,
                gradientPaintCache,
                out var singleColor,
                out var skColorsF,
                out var skColorPos))
        {
            return null;
        }

        var shaderTileMode = svgSpreadMethod switch
        {
            SvgGradientSpreadMethod.Reflect => SKShaderTileMode.Mirror,
            SvgGradientSpreadMethod.Repeat => SKShaderTileMode.Repeat,
            _ => SKShaderTileMode.Clamp
        };

        if (skColorsF is null)
        {
            return SKShader.CreateColor(singleColor, skColorSpace);
        }

        var skStart = new SKPoint(x1, y1);
        var skEnd = new SKPoint(x2, y2);

        if (svgGradientUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            var skBoundingBoxTransform = new SKMatrix
            {
                ScaleX = skBounds.Width,
                ScaleY = skBounds.Height,
                TransX = skBounds.Left,
                TransY = skBounds.Top,
                Persp2 = 1
            };

            if (svgGradientTransform is { Count: > 0 })
            {
                skBoundingBoxTransform = skBoundingBoxTransform.PreConcat(TransformsService.ToMatrix(svgGradientTransform));
            }

            return SKShader.CreateLinearGradient(skStart, skEnd, skColorsF, skColorSpace, skColorPos, shaderTileMode, skBoundingBoxTransform);
        }

        if (svgGradientTransform is { Count: > 0 })
        {
            return SKShader.CreateLinearGradient(skStart, skEnd, skColorsF, skColorSpace, skColorPos, shaderTileMode, TransformsService.ToMatrix(svgGradientTransform));
        }

        return SKShader.CreateLinearGradient(skStart, skEnd, skColorsF, skColorSpace, skColorPos, shaderTileMode);
    }

    private static SKShader? CreateTwoPointConicalGradient(
        SvgRadialGradientServer svgRadialGradientServer,
        SKRect skBounds,
        SvgVisualElement svgVisualElement,
        float opacity,
        DrawAttributes ignoreAttributes,
        SKColorSpace skColorSpace,
        GradientPaintCache? gradientPaintCache)
    {
        var svgReferencedGradientServers = GetLinkedGradientServers(svgRadialGradientServer, svgVisualElement);

        SvgGradientServer? firstSpreadMethod = null;
        SvgGradientServer? firstGradientTransform = null;
        SvgGradientServer? firstGradientUnits = null;
        SvgRadialGradientServer? firstCenterX = null;
        SvgRadialGradientServer? firstCenterY = null;
        SvgRadialGradientServer? firstRadius = null;
        SvgRadialGradientServer? firstFocalX = null;
        SvgRadialGradientServer? firstFocalY = null;
        SvgRadialGradientServer? firstFocalRadius = null;

        for (var i = 0; i < svgReferencedGradientServers.Count; i++)
        {
            var p = svgReferencedGradientServers[i];
            if (firstSpreadMethod is null && SvgService.TryGetAttribute(p, "spreadMethod", out _))
            {
                firstSpreadMethod = p;
            }

            if (firstGradientTransform is null && p.GradientTransform is { Count: > 0 })
            {
                firstGradientTransform = p;
            }

            if (firstGradientUnits is null && SvgService.TryGetAttribute(p, "gradientUnits", out _))
            {
                firstGradientUnits = p;
            }

            if (p is not SvgRadialGradientServer gradientServerHref)
            {
                continue;
            }

            if (firstCenterX is null && gradientServerHref.CenterX != SvgUnit.None && SvgService.TryGetAttribute(gradientServerHref, "cx", out _))
            {
                firstCenterX = gradientServerHref;
            }

            if (firstCenterY is null && gradientServerHref.CenterY != SvgUnit.None && SvgService.TryGetAttribute(gradientServerHref, "cy", out _))
            {
                firstCenterY = gradientServerHref;
            }

            if (firstRadius is null && gradientServerHref.Radius != SvgUnit.None && SvgService.TryGetAttribute(gradientServerHref, "r", out _))
            {
                firstRadius = gradientServerHref;
            }

            if (firstFocalX is null && gradientServerHref.FocalX != SvgUnit.None && SvgService.TryGetAttribute(gradientServerHref, "fx", out _))
            {
                firstFocalX = gradientServerHref;
            }

            if (firstFocalY is null && gradientServerHref.FocalY != SvgUnit.None && SvgService.TryGetAttribute(gradientServerHref, "fy", out _))
            {
                firstFocalY = gradientServerHref;
            }

            if (firstFocalRadius is null && gradientServerHref.FocalRadius != SvgUnit.None && SvgService.TryGetAttribute(gradientServerHref, "fr", out _))
            {
                firstFocalRadius = gradientServerHref;
            }
        }

        var svgSpreadMethod = firstSpreadMethod?.SpreadMethod ?? SvgGradientSpreadMethod.Pad;
        var svgGradientTransform = firstGradientTransform?.GradientTransform;
        var svgGradientUnits = firstGradientUnits?.GradientUnits ?? SvgCoordinateUnits.ObjectBoundingBox;
        var centerXUnit = firstCenterX?.CenterX ?? new SvgUnit(SvgUnitType.Percentage, 50f);
        var centerYUnit = firstCenterY?.CenterY ?? new SvgUnit(SvgUnitType.Percentage, 50f);
        var radiusUnit = firstRadius?.Radius ?? new SvgUnit(SvgUnitType.Percentage, 50f);
        var focalXUnit = firstFocalX?.FocalX ?? centerXUnit;
        var focalYUnit = firstFocalY?.FocalY ?? centerYUnit;
        var focalRadiusUnit = firstFocalRadius?.FocalRadius ?? new SvgUnit(SvgUnitType.Percentage, 0f);

        var centerX = centerXUnit.Normalize(svgGradientUnits).ToDeviceValue(UnitRenderingType.Horizontal, svgRadialGradientServer, skBounds);
        var centerY = centerYUnit.Normalize(svgGradientUnits).ToDeviceValue(UnitRenderingType.Vertical, svgRadialGradientServer, skBounds);
        var radius = radiusUnit.Normalize(svgGradientUnits).ToDeviceValue(UnitRenderingType.Other, svgRadialGradientServer, skBounds);
        var focalX = focalXUnit.Normalize(svgGradientUnits).ToDeviceValue(UnitRenderingType.Horizontal, svgRadialGradientServer, skBounds);
        var focalY = focalYUnit.Normalize(svgGradientUnits).ToDeviceValue(UnitRenderingType.Vertical, svgRadialGradientServer, skBounds);
        var focalRadius = focalRadiusUnit.Normalize(svgGradientUnits).ToDeviceValue(UnitRenderingType.Other, svgRadialGradientServer, skBounds);

        if (!IsFinite(centerX) || !IsFinite(centerY) || !IsFinite(radius) ||
            !IsFinite(focalX) || !IsFinite(focalY) || !IsFinite(focalRadius) ||
            radius < 0f)
        {
            return null;
        }

        var isLinearRgb = skColorSpace == SKColorSpace.SrgbLinear;
        if (!TryCreateGradientStops(
                svgRadialGradientServer,
                svgReferencedGradientServers,
                opacity,
                ignoreAttributes,
                isLinearRgb,
                gradientPaintCache,
                out var singleColor,
                out var skColorsF,
                out var skColorPos))
        {
            return null;
        }

        var shaderTileMode = svgSpreadMethod switch
        {
            SvgGradientSpreadMethod.Reflect => SKShaderTileMode.Mirror,
            SvgGradientSpreadMethod.Repeat => SKShaderTileMode.Repeat,
            _ => SKShaderTileMode.Clamp
        };

        if (skColorsF is null)
        {
            return SKShader.CreateColor(singleColor, skColorSpace);
        }

        if (radius == 0f)
        {
            return SKShader.CreateColor((SKColor)skColorsF[skColorsF.Length - 1], skColorSpace);
        }

        var skCenter = new SKPoint(centerX, centerY);
        var skFocal = new SKPoint(focalX, focalY);
        focalRadius = Math.Max(0f, focalRadius);
        if (svgGradientUnits != SvgCoordinateUnits.ObjectBoundingBox)
        {
            skFocal = PaintingService.CorrectRadialGradientFocalPoint(skCenter, radius, skFocal, focalRadius);
        }

        var isRadialGradient = focalRadius == 0f && skCenter.X == skFocal.X && skCenter.Y == skFocal.Y;

        if (svgGradientUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            var skBoundingBoxTransform = new SKMatrix
            {
                ScaleX = skBounds.Width,
                ScaleY = skBounds.Height,
                TransX = skBounds.Left,
                TransY = skBounds.Top,
                Persp2 = 1
            };

            if (svgGradientTransform is { Count: > 0 })
            {
                skBoundingBoxTransform = skBoundingBoxTransform.PreConcat(TransformsService.ToMatrix(svgGradientTransform));
            }

            return isRadialGradient
                ? SKShader.CreateRadialGradient(skCenter, radius, skColorsF, skColorSpace, skColorPos, shaderTileMode, skBoundingBoxTransform)
                : SKShader.CreateTwoPointConicalGradient(skFocal, focalRadius, skCenter, radius, skColorsF, skColorSpace, skColorPos, shaderTileMode, skBoundingBoxTransform);
        }

        if (svgGradientTransform is { Count: > 0 })
        {
            var gradientTransform = TransformsService.ToMatrix(svgGradientTransform);
            return isRadialGradient
                ? SKShader.CreateRadialGradient(skCenter, radius, skColorsF, skColorSpace, skColorPos, shaderTileMode, gradientTransform)
                : SKShader.CreateTwoPointConicalGradient(skFocal, focalRadius, skCenter, radius, skColorsF, skColorSpace, skColorPos, shaderTileMode, gradientTransform);
        }

        return isRadialGradient
            ? SKShader.CreateRadialGradient(skCenter, radius, skColorsF, skColorSpace, skColorPos, shaderTileMode)
            : SKShader.CreateTwoPointConicalGradient(skFocal, focalRadius, skCenter, radius, skColorsF, skColorSpace, skColorPos, shaderTileMode);
    }

    private static SKShader? CreatePatternShader(
        SvgPatternServer svgPatternServer,
        SKRect skBounds,
        SvgVisualElement svgVisualElement,
        float opacity,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes)
    {
        using var processingScope = SvgProcessingLimits.Enter("pattern reference expansion");
        // Caller-created DOMs may assign a concrete pattern server directly, without
        // a deferred URL lookup. Its expansion still consumes the shared work budget.
        SvgProcessingLimits.CountReferenceResolution();
        if (!SvgPatternPaintStateResolver.TryCreate(svgPatternServer, svgVisualElement, skBounds, out var patternState) ||
            patternState is null)
        {
            return null;
        }

        if (IsActivePattern(svgPatternServer) || IsActivePattern(patternState.ContentSource))
        {
            return null;
        }

        using var activePatternScope = PushActivePattern(svgPatternServer, patternState.ContentSource);
        var patternScene = SvgSceneCompiler.CompileTemporaryChildrenScene(
            patternState.ContentSource,
            patternState.Children,
            patternState.PictureCullRect,
            patternState.PictureViewport,
            patternState.PictureTransform,
            opacity,
            assetLoader,
            ignoreAttributes);
        if (patternScene is null)
        {
            return null;
        }

        if (patternState.ClipTile)
        {
            patternScene.Root.Overflow = patternState.TileClip;
        }

        var picture = SvgSceneRenderer.Render(patternScene);
        if (picture is not null && !patternState.ClipTile)
        {
            picture = CreateVisibleOverflowPatternPicture(picture, patternState);
        }

        return picture is null
            ? null
            : SKShader.CreatePicture(picture, SKShaderTileMode.Repeat, SKShaderTileMode.Repeat, patternState.ShaderMatrix, patternState.ShaderTile);
    }

    private static SKPicture CreateVisibleOverflowPatternPicture(SKPicture picture, SvgPatternPaintState patternState)
    {
        var tile = patternState.ShaderTile;
        var sourceBounds = picture.CullRect;
        if (!HasPositiveArea(tile) || !HasPositiveArea(sourceBounds))
        {
            return picture;
        }

        var minX = GetRepeatStart(tile.Left, sourceBounds.Right, tile.Width);
        var maxX = GetRepeatEnd(tile.Right, sourceBounds.Left, tile.Width);
        var minY = GetRepeatStart(tile.Top, sourceBounds.Bottom, tile.Height);
        var maxY = GetRepeatEnd(tile.Bottom, sourceBounds.Top, tile.Height);
        if (IsRepeatSearchTooLarge(minX, maxX, minY, maxY))
        {
            return picture;
        }

        var repeatCount = CountIntersectingRepeats(sourceBounds, tile, tile.Width, tile.Height, minX, maxX, minY, maxY);
        if (repeatCount == 0 ||
            (repeatCount == 1 && Intersects(sourceBounds, tile)) ||
            repeatCount > MaxVisiblePatternOverflowCopies)
        {
            return picture;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(tile);
        for (var y = minY; y <= maxY; y++)
        {
            var offsetY = y * tile.Height;
            for (var x = minX; x <= maxX; x++)
            {
                var offsetX = x * tile.Width;
                var shiftedBounds = OffsetRect(sourceBounds, offsetX, offsetY);
                if (!Intersects(shiftedBounds, tile))
                {
                    continue;
                }

                if (x == 0 && y == 0)
                {
                    canvas.DrawPicture(picture);
                    continue;
                }

                canvas.Save();
                canvas.SetMatrix(SKMatrix.CreateTranslation(offsetX, offsetY));
                canvas.DrawPicture(picture);
                canvas.Restore();
            }
        }

        return recorder.EndRecording();
    }

    private static int CountIntersectingRepeats(
        SKRect sourceBounds,
        SKRect tile,
        float stepX,
        float stepY,
        int minX,
        int maxX,
        int minY,
        int maxY)
    {
        var count = 0;
        for (var y = minY; y <= maxY; y++)
        {
            var offsetY = y * stepY;
            for (var x = minX; x <= maxX; x++)
            {
                var offsetX = x * stepX;
                if (Intersects(OffsetRect(sourceBounds, offsetX, offsetY), tile))
                {
                    count++;
                }
            }
        }

        return count;
    }

    private static int GetRepeatStart(float tileStart, float sourceEnd, float step)
        => (int)Math.Floor((tileStart - sourceEnd) / step);

    private static int GetRepeatEnd(float tileEnd, float sourceStart, float step)
        => (int)Math.Ceiling((tileEnd - sourceStart) / step);

    private static bool IsRepeatSearchTooLarge(int minX, int maxX, int minY, int maxY)
    {
        var width = (long)maxX - minX + 1;
        var height = (long)maxY - minY + 1;
        return width <= 0 ||
               height <= 0 ||
               width * height > MaxVisiblePatternOverflowCopies;
    }

    private static SKRect OffsetRect(SKRect rect, float x, float y)
        => new(rect.Left + x, rect.Top + y, rect.Right + x, rect.Bottom + y);

    private static bool Intersects(SKRect a, SKRect b)
        => a.Left < b.Right && b.Left < a.Right && a.Top < b.Bottom && b.Top < a.Bottom;

    private static bool IsActivePattern(SvgPatternServer svgPatternServer)
        => s_activePatternServers?.Contains(svgPatternServer) == true;

    private static bool HasPositiveArea(SKRect rect)
        => rect.Width > 0f && rect.Height > 0f;

    private static bool IsFinite(float value)
        => !float.IsNaN(value) && !float.IsInfinity(value);

    private static ActivePatternScope PushActivePattern(SvgPatternServer svgPatternServer, SvgPatternServer contentSource)
    {
        s_activePatternServers ??= new HashSet<SvgPatternServer>();
        var addedPattern = s_activePatternServers.Add(svgPatternServer);
        var addedContentSource = !ReferenceEquals(svgPatternServer, contentSource) && s_activePatternServers.Add(contentSource);
        return new ActivePatternScope(svgPatternServer, contentSource, addedPattern, addedContentSource);
    }

    private readonly struct ActivePatternScope : IDisposable
    {
        private readonly SvgPatternServer _svgPatternServer;
        private readonly SvgPatternServer _contentSource;
        private readonly bool _addedPattern;
        private readonly bool _addedContentSource;

        public ActivePatternScope(
            SvgPatternServer svgPatternServer,
            SvgPatternServer contentSource,
            bool addedPattern,
            bool addedContentSource)
        {
            _svgPatternServer = svgPatternServer;
            _contentSource = contentSource;
            _addedPattern = addedPattern;
            _addedContentSource = addedContentSource;
        }

        public void Dispose()
        {
            if (s_activePatternServers is null)
            {
                return;
            }

            if (_addedContentSource)
            {
                s_activePatternServers.Remove(_contentSource);
            }

            if (_addedPattern)
            {
                s_activePatternServers.Remove(_svgPatternServer);
            }

            if (s_activePatternServers.Count == 0)
            {
                s_activePatternServers = null;
            }
        }
    }
}

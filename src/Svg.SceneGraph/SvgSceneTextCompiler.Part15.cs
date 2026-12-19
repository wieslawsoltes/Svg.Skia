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

    private static void TranslatePath(SKPath path, float dx, float dy)
    {
        if ((Math.Abs(dx) <= 0.001f && Math.Abs(dy) <= 0.001f) ||
            path.Commands is null ||
            path.Commands.Count == 0)
        {
            return;
        }

        static SKPoint TranslatePoint(SKPoint point, float dx, float dy)
        {
            return new SKPoint(point.X + dx, point.Y + dy);
        }

        static IList<SKPoint>? TranslatePoints(IList<SKPoint>? points, float dx, float dy)
        {
            if (points is null)
            {
                return null;
            }

            var translated = new SKPoint[points.Count];
            for (var i = 0; i < points.Count; i++)
            {
                translated[i] = TranslatePoint(points[i], dx, dy);
            }

            return translated;
        }

        static SKRect TranslateRect(SKRect rect, float dx, float dy)
        {
            return new SKRect(rect.Left + dx, rect.Top + dy, rect.Right + dx, rect.Bottom + dy);
        }

        for (var i = 0; i < path.Commands.Count; i++)
        {
            path.Commands[i] = path.Commands[i] switch
            {
                MoveToPathCommand moveTo => new MoveToPathCommand(moveTo.X + dx, moveTo.Y + dy),
                LineToPathCommand lineTo => new LineToPathCommand(lineTo.X + dx, lineTo.Y + dy),
                QuadToPathCommand quadTo => new QuadToPathCommand(
                    quadTo.X0 + dx,
                    quadTo.Y0 + dy,
                    quadTo.X1 + dx,
                    quadTo.Y1 + dy),
                CubicToPathCommand cubicTo => new CubicToPathCommand(
                    cubicTo.X0 + dx,
                    cubicTo.Y0 + dy,
                    cubicTo.X1 + dx,
                    cubicTo.Y1 + dy,
                    cubicTo.X2 + dx,
                    cubicTo.Y2 + dy),
                ArcToPathCommand arcTo => new ArcToPathCommand(
                    arcTo.Rx,
                    arcTo.Ry,
                    arcTo.XAxisRotate,
                    arcTo.LargeArc,
                    arcTo.Sweep,
                    arcTo.X + dx,
                    arcTo.Y + dy),
                AddPolyPathCommand poly => new AddPolyPathCommand(TranslatePoints(poly.Points, dx, dy), poly.Close),
                AddCirclePathCommand circle => new AddCirclePathCommand(circle.X + dx, circle.Y + dy, circle.Radius),
                AddRectPathCommand rect => new AddRectPathCommand(TranslateRect(rect.Rect, dx, dy)),
                AddRoundRectPathCommand roundRect => new AddRoundRectPathCommand(TranslateRect(roundRect.Rect, dx, dy), roundRect.Rx, roundRect.Ry),
                AddOvalPathCommand oval => new AddOvalPathCommand(TranslateRect(oval.Rect, dx, dy)),
                _ => path.Commands[i]
            };
        }
    }

    private static IList<SKPoint>? RotatePoints(IList<SKPoint>? points, SKPoint pivot, float cos, float sin)
    {
        if (points is null)
        {
            return null;
        }

        var rotated = new List<SKPoint>(points.Count);
        for (var i = 0; i < points.Count; i++)
        {
            rotated.Add(RotatePoint(points[i], pivot, cos, sin));
        }

        return rotated;
    }

    private static IList<SKPoint>? ScalePointsX(IList<SKPoint>? points, float pivotX, float scaleX)
    {
        if (points is null)
        {
            return null;
        }

        var scaled = new List<SKPoint>(points.Count);
        for (var i = 0; i < points.Count; i++)
        {
            scaled.Add(new SKPoint(pivotX + ((points[i].X - pivotX) * scaleX), points[i].Y));
        }

        return scaled;
    }

    private static float GetAlignedStartCoordinate(float anchorCoordinate, float totalAdvance, SKTextAlign textAlign)
    {
        return textAlign switch
        {
            SKTextAlign.Center => anchorCoordinate - (totalAdvance * 0.5f),
            SKTextAlign.Right => anchorCoordinate - totalAdvance,
            _ => anchorCoordinate
        };
    }

    private static float GetAlignedStartX(float anchorX, float totalAdvance, SKTextAlign textAlign)
    {
        return GetAlignedStartCoordinate(anchorX, totalAdvance, textAlign);
    }

    private static void DrawResolvedTextDecorations(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        float[]? rotations,
        bool forceLeftAlign,
        SvgSceneContextPaint? contextPaint)
    {
        var decorationLayers = ResolveTextDecorationLayers(svgTextBase);
        if (decorationLayers.Count == 0)
        {
            return;
        }

        var alignmentPaint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, alignmentPaint);
        var textAlign = forceLeftAlign ? SKTextAlign.Left : alignmentPaint.TextAlign;

        var isVertical = IsVerticalWritingMode(svgTextBase);
        if ((isVertical || HasPerGlyphLayoutAdjustments(svgTextBase, text)) &&
            TryCreateAlignedCodepointPlacements(svgTextBase, text, anchorX, anchorY, geometryBounds, textAlign, assetLoader, rotations, out var placements, out _))
        {
            DrawTextDecorations(decorationLayers, svgTextBase, text, placements, geometryBounds, ignoreAttributes, canvas, assetLoader, contextPaint);
            return;
        }

        var totalAdvance = MeasureNaturalTextAdvance(svgTextBase, text, geometryBounds, assetLoader);
        if (totalAdvance <= 0f)
        {
            return;
        }

        var startX = forceLeftAlign ? anchorX : GetAlignedStartX(anchorX, totalAdvance, textAlign);
        DrawTextDecorations(decorationLayers, startX, anchorY, totalAdvance, geometryBounds, ignoreAttributes, canvas, assetLoader, contextPaint);
    }

    private static void DrawTextDecorations(
        IReadOnlyList<TextDecorationLayer> decorationLayers,
        float startX,
        float baselineY,
        float advance,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        SvgSceneContextPaint? contextPaint)
    {
        if (advance <= 0f || decorationLayers.Count == 0)
        {
            return;
        }

        for (var i = 0; i < decorationLayers.Count; i++)
        {
            DrawTextDecorationLayer(decorationLayers[i], startX, baselineY, advance, geometryBounds, ignoreAttributes, canvas, assetLoader, contextPaint);
        }
    }

    private static void DrawTextDecorations(
        IReadOnlyList<TextDecorationLayer> decorationLayers,
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        SvgSceneContextPaint? contextPaint)
    {
        if (placements.Length == 0 || decorationLayers.Count == 0)
        {
            return;
        }

        if (HasLinearDecorations(placements))
        {
            var decorationBounds = MeasureCodepointPlacementBounds(svgTextBase, text, placements, geometryBounds, assetLoader, out _);
            var totalAdvance = decorationBounds.Right - decorationBounds.Left;
            if (!decorationBounds.IsEmpty && totalAdvance > 0f)
            {
                DrawTextDecorations(decorationLayers, decorationBounds.Left, placements[0].Point.Y, totalAdvance, geometryBounds, ignoreAttributes, canvas, assetLoader, contextPaint);
            }

            return;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0 || codepoints.Count != placements.Length)
        {
            return;
        }

        for (var layerIndex = 0; layerIndex < decorationLayers.Count; layerIndex++)
        {
            DrawPositionedTextDecorationLayer(decorationLayers[layerIndex], svgTextBase, text, placements, geometryBounds, ignoreAttributes, canvas, assetLoader, contextPaint);
        }
    }

    private static SKPoint TransformDecorationPoint(PositionedCodepointPlacement placement, float offsetX, float offsetY)
    {
        var point = new SKPoint(placement.Point.X + offsetX, placement.Point.Y + offsetY);
        if (placement.ScaleX != 1f)
        {
            var scalePivot = GetScalePivot(placement);
            var scaleMatrix = SKMatrix.CreateScale(placement.ScaleX, 1f, scalePivot.X, scalePivot.Y);
            point = scaleMatrix.MapPoint(point);
        }

        if (placement.RotationDegrees == 0f)
        {
            return point;
        }

        var radians = placement.RotationDegrees * ((float)Math.PI / 180f);
        return RotatePoint(point, placement.Point, (float)Math.Cos(radians), (float)Math.Sin(radians));
    }

    private static IReadOnlyList<TextDecorationLayer> ResolveTextDecorationLayers(SvgTextBase svgTextBase)
    {
        var layers = new Stack<TextDecorationLayer>();
        for (SvgElement? current = svgTextBase; current is not null; current = current.Parent)
        {
            if (current is not SvgVisualElement ||
                !TryGetOwnTextDecoration(current, out var decorations))
            {
                continue;
            }

            if (!ShouldApplyDecorationLayer(svgTextBase, current))
            {
                continue;
            }

            var paintSource = ResolveDecorationPaintSource(svgTextBase, current);
            var metricsSource = svgTextBase;
            layers.Push(new TextDecorationLayer(paintSource, metricsSource, decorations));
        }

        return layers.Count > 0
            ? layers.ToList()
            : Array.Empty<TextDecorationLayer>();
    }

    private static bool HasTextDecorationLayers(SvgTextBase svgTextBase)
    {
        for (SvgElement? current = svgTextBase; current is not null; current = current.Parent)
        {
            if (current is SvgVisualElement &&
                TryGetOwnTextDecoration(current, out _) &&
                ShouldApplyDecorationLayer(svgTextBase, current))
            {
                return true;
            }
        }

        return false;
    }

    private static bool ShouldApplyDecorationLayer(SvgTextBase leafTextBase, SvgElement decorator)
    {
        return true;
    }

    private static SvgTextBase ResolveDecorationPaintSource(SvgTextBase leafTextBase, SvgElement decorator)
    {
        if (decorator is SvgTextBase decoratorTextBase)
        {
            return decoratorTextBase;
        }

        for (SvgElement? current = leafTextBase; current is not null && !ReferenceEquals(current, decorator); current = current.Parent)
        {
            if (current is SvgTextBase textBase &&
                textBase is not SvgTextSpan)
            {
                return textBase;
            }
        }

        return leafTextBase;
    }

    private static bool TryGetOwnTextDecoration(SvgElement element, out SvgTextDecoration decorations)
    {
        decorations = SvgTextDecoration.None;
        if (element.CustomAttributes.TryGetValue(SvgStyleAttributeNames.RawTextDecorationAttributeKey, out var rawValue))
        {
            return TryParseTextDecorationValue(rawValue, out decorations) &&
                   HasRenderableDecorations(decorations);
        }

        return element.TryGetAttribute(TextDecorationAttributeName, out var attributeValue) &&
               (TryParseTextDecorationValue(attributeValue, out decorations) ||
                TryParseTextDecorationEnumValue(attributeValue, out decorations)) &&
               HasRenderableDecorations(decorations);
    }

    private static bool TryParseTextDecorationValue(string? rawValue, out SvgTextDecoration decorations)
    {
        decorations = SvgTextDecoration.None;
        if (string.IsNullOrWhiteSpace(rawValue))
        {
            return false;
        }

        if (rawValue!.IndexOf(',') >= 0)
        {
            return false;
        }

        var tokens = rawValue
            .Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
        if (tokens.Length == 0)
        {
            return false;
        }

        if (tokens.Length == 1 && string.Equals(tokens[0].Trim(), "inherit", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        for (var i = 0; i < tokens.Length; i++)
        {
            var token = tokens[i].Trim();
            if (string.Equals(token, "none", StringComparison.OrdinalIgnoreCase))
            {
                decorations = SvgTextDecoration.None;
                return tokens.Length == 1;
            }

            if (string.Equals(token, "inherit", StringComparison.OrdinalIgnoreCase))
            {
                return false;
            }

            if (string.Equals(token, "underline", StringComparison.OrdinalIgnoreCase))
            {
                decorations |= SvgTextDecoration.Underline;
                continue;
            }

            if (string.Equals(token, "overline", StringComparison.OrdinalIgnoreCase))
            {
                decorations |= SvgTextDecoration.Overline;
                continue;
            }

            if (string.Equals(token, "line-through", StringComparison.OrdinalIgnoreCase))
            {
                decorations |= SvgTextDecoration.LineThrough;
                continue;
            }

            if (string.Equals(token, "blink", StringComparison.OrdinalIgnoreCase))
            {
                decorations |= SvgTextDecoration.Blink;
                continue;
            }

            return false;
        }

        return decorations != SvgTextDecoration.None;
    }

    private static bool TryParseTextDecorationEnumValue(string? rawValue, out SvgTextDecoration decorations)
    {
        decorations = SvgTextDecoration.None;
        var value = rawValue?.Trim();
        if (string.IsNullOrEmpty(value) ||
            char.IsDigit(value![0]) ||
            value[0] == '+' ||
            value[0] == '-')
        {
            return false;
        }

        return Enum.TryParse(value, ignoreCase: true, out decorations) &&
               !decorations.HasFlag(SvgTextDecoration.None);
    }

    private static bool HasRenderableDecorations(SvgTextDecoration decorations)
    {
        return decorations.HasFlag(SvgTextDecoration.Underline) ||
               decorations.HasFlag(SvgTextDecoration.Overline) ||
               decorations.HasFlag(SvgTextDecoration.LineThrough);
    }

    private static void DrawTextDecorationLayer(
        TextDecorationLayer layer,
        float startX,
        float baselineY,
        float advance,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        SvgSceneContextPaint? contextPaint)
    {
        if (advance <= 0f)
        {
            return;
        }

        var metricsPaint = CreateTextMetricsPaint(layer.MetricsSource, geometryBounds);
        var metrics = assetLoader.GetFontMetrics(metricsPaint);
        var fillPaint = SvgScenePaintingService.IsValidFill(layer.PaintSource)
            ? SvgScenePaintingService.GetFillPaint(layer.PaintSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint)
            : null;
        var strokePaint = SvgScenePaintingService.IsValidStroke(layer.PaintSource, geometryBounds)
            ? SvgScenePaintingService.GetStrokePaint(layer.PaintSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint)
            : null;

        if (fillPaint is null && strokePaint is null)
        {
            return;
        }

        DrawLinearDecorationKinds(layer, startX, baselineY, advance, metricsPaint, metrics, fillPaint, strokePaint, canvas);
    }

    private static void DrawPositionedTextDecorationLayer(
        TextDecorationLayer layer,
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        SvgSceneContextPaint? contextPaint)
    {
        var metricsPaint = CreateTextMetricsPaint(layer.MetricsSource, geometryBounds);
        var metrics = assetLoader.GetFontMetrics(metricsPaint);
        var fillPaint = SvgScenePaintingService.IsValidFill(layer.PaintSource)
            ? SvgScenePaintingService.GetFillPaint(layer.PaintSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint)
            : null;
        var strokePaint = SvgScenePaintingService.IsValidStroke(layer.PaintSource, geometryBounds)
            ? SvgScenePaintingService.GetStrokePaint(layer.PaintSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint)
            : null;

        if ((fillPaint is null && strokePaint is null) || placements.Length == 0)
        {
            return;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0 || codepoints.Count != placements.Length)
        {
            return;
        }

        var naturalAdvances = MeasureNaturalCodepointAdvances(svgTextBase, text, codepoints, geometryBounds, assetLoader);
        var fallbackResolver = GetFallbackCodepointResolver(svgTextBase);
        for (var placementIndex = 0; placementIndex < placements.Length; placementIndex++)
        {
            var placement = placements[placementIndex];
            var leftOffset = 0f;
            var rightOffset = placementIndex < naturalAdvances.Length ? naturalAdvances[placementIndex] : 0f;

            if (!IsValidPositiveAdvance(rightOffset) &&
                !TryGetCodepointDecorationExtents(svgTextBase, codepoints[placementIndex], placement, metricsPaint, assetLoader, fallbackResolver, out leftOffset, out rightOffset))
            {
                continue;
            }

            if (rightOffset <= leftOffset)
            {
                continue;
            }

            DrawPositionedDecorationKinds(layer, placement, leftOffset, rightOffset, metricsPaint, metrics, fillPaint, strokePaint, canvas);
        }
    }

    private static void DrawLinearDecorationKinds(
        TextDecorationLayer layer,
        float startX,
        float baselineY,
        float advance,
        SKPaint metricsPaint,
        SKFontMetrics metrics,
        SKPaint? fillPaint,
        SKPaint? strokePaint,
        SKCanvas canvas)
    {
        if (layer.Decorations.HasFlag(SvgTextDecoration.Overline) &&
            ShouldDrawDecorationKind(SvgTextDecoration.Overline) &&
            TryCreateLinearDecorationPath(startX, baselineY, advance, metricsPaint, metrics, SvgTextDecoration.Overline, out var overlinePath))
        {
            DrawDecorationPath(overlinePath, layer.PaintSource, fillPaint, strokePaint, canvas);
        }

        if (layer.Decorations.HasFlag(SvgTextDecoration.LineThrough) &&
            ShouldDrawDecorationKind(SvgTextDecoration.LineThrough) &&
            TryCreateLinearDecorationPath(startX, baselineY, advance, metricsPaint, metrics, SvgTextDecoration.LineThrough, out var lineThroughPath))
        {
            DrawDecorationPath(lineThroughPath, layer.PaintSource, fillPaint, strokePaint, canvas);
        }

        if (layer.Decorations.HasFlag(SvgTextDecoration.Underline) &&
            ShouldDrawDecorationKind(SvgTextDecoration.Underline) &&
            TryCreateLinearDecorationPath(startX, baselineY, advance, metricsPaint, metrics, SvgTextDecoration.Underline, out var underlinePath))
        {
            DrawDecorationPath(underlinePath, layer.PaintSource, fillPaint, strokePaint, canvas);
        }
    }

    private static void DrawPositionedDecorationKinds(
        TextDecorationLayer layer,
        PositionedCodepointPlacement placement,
        float leftOffset,
        float rightOffset,
        SKPaint metricsPaint,
        SKFontMetrics metrics,
        SKPaint? fillPaint,
        SKPaint? strokePaint,
        SKCanvas canvas)
    {
        if (layer.Decorations.HasFlag(SvgTextDecoration.Overline) &&
            ShouldDrawDecorationKind(SvgTextDecoration.Overline) &&
            TryCreatePositionedDecorationPath(placement, leftOffset, rightOffset, metricsPaint, metrics, SvgTextDecoration.Overline, out var overlinePath))
        {
            DrawDecorationPath(overlinePath, layer.PaintSource, fillPaint, strokePaint, canvas);
        }

        if (layer.Decorations.HasFlag(SvgTextDecoration.LineThrough) &&
            ShouldDrawDecorationKind(SvgTextDecoration.LineThrough) &&
            TryCreatePositionedDecorationPath(placement, leftOffset, rightOffset, metricsPaint, metrics, SvgTextDecoration.LineThrough, out var lineThroughPath))
        {
            DrawDecorationPath(lineThroughPath, layer.PaintSource, fillPaint, strokePaint, canvas);
        }

        if (layer.Decorations.HasFlag(SvgTextDecoration.Underline) &&
            ShouldDrawDecorationKind(SvgTextDecoration.Underline) &&
            TryCreatePositionedDecorationPath(placement, leftOffset, rightOffset, metricsPaint, metrics, SvgTextDecoration.Underline, out var underlinePath))
        {
            DrawDecorationPath(underlinePath, layer.PaintSource, fillPaint, strokePaint, canvas);
        }
    }
}

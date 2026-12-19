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

    private static bool TryMeasureWrappedInlineSizeTextLengthLayout(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds,
        bool trimLeadingWhitespaceAtStart)
    {
        if (!TryCreateWrappedInlineSizeTextLengthLayout(
                svgTextBase,
                currentX,
                currentY,
                viewport,
                viewport,
                assetLoader,
                trimLeadingWhitespaceAtStart,
                out var layout) ||
            layout is null)
        {
            return false;
        }

        for (var lineIndex = 0; lineIndex < layout.Lines.Count; lineIndex++)
        {
            var line = layout.Lines[lineIndex];
            for (var runIndex = 0; runIndex < line.Runs.Length; runIndex++)
            {
                var runBounds = MeasureCodepointPlacementBounds(
                    line.Runs[runIndex].StyleSource,
                    line.Runs[runIndex].Text,
                    line.Runs[runIndex].Placements,
                    viewport,
                    assetLoader,
                    out _);
                UnionBounds(ref bounds, runBounds);
            }
        }

        currentX = layout.FinalX;
        currentY = layout.FinalY;
        return true;
    }

    private static bool TryMeasureFlattenedTextLengthLayout(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds,
        bool trimLeadingWhitespaceAtStart)
    {
        if (!TryCreateFlattenedTextLengthRuns(svgTextBase, currentX, currentY, viewport, viewport, assetLoader, trimLeadingWhitespaceAtStart, out var runs, out var totalAdvance, out var finalY))
        {
            return false;
        }

        for (var i = 0; i < runs.Length; i++)
        {
            var runBounds = MeasureCodepointPlacementBounds(runs[i].StyleSource, runs[i].Text, runs[i].Placements, viewport, assetLoader, out _);
            UnionBounds(ref bounds, runBounds);
        }

        currentX = ApplyTextAnchor(svgTextBase, currentX, viewport, totalAdvance) + totalAdvance;
        currentY = finalY;
        return true;
    }

    private static TextPathRenderResult MeasureTextPath(
        SvgTextPath svgTextPath,
        ref float currentX,
        ref float currentY,
        bool useCurrentPositionOffset,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds)
    {
        if (HasRecursiveTextPathReference(svgTextPath))
        {
            return TextPathRenderResult.NotRendered;
        }

        if (!TryResolveTextPathGeometry(svgTextPath, viewport, out _, out var skPath, out var geometryBounds, out var pathSamples, out var pathLength, out var isClosedLoop))
        {
            return TextPathRenderResult.MissingGeometry;
        }

        if (!TryCollectTextPathRuns(svgTextPath, viewport, out var runs) || runs.Count == 0)
        {
            return TextPathRenderResult.NotRendered;
        }

        ResolveTextPathChunkOffsets(svgTextPath, useCurrentPositionOffset, currentX, currentY, viewport, assetLoader, pathSamples, out var horizontalOffset, out var verticalOffset);
        var startOffset = horizontalOffset + ResolveTextPathStartOffset(svgTextPath, skPath, viewport, pathLength);
        var hOffset = ResolveTextPathHorizontalOffset(svgTextPath, startOffset, pathLength, geometryBounds, runs, assetLoader);

        if (svgTextPath.Method == SvgTextPathMethod.Stretch)
        {
            if (!TryCreateStretchedTextPathRunPaths(runs, pathSamples, pathLength, isClosedLoop, hOffset, verticalOffset, viewport, geometryBounds, assetLoader, out var stretchedRuns, out var stretchedEndOffset, out var stretchedEndVOffset))
            {
                return TextPathRenderResult.NotRendered;
            }

            for (var i = 0; i < stretchedRuns.Count; i++)
            {
                UnionBounds(ref bounds, stretchedRuns[i].Path.Bounds);
            }

            var cursorDistance = GetTextPathCursorDistance(svgTextPath, pathLength, stretchedEndOffset);
            AdvanceTextPathPosition(pathSamples, cursorDistance, stretchedEndVOffset, isClosedLoop, ref currentX, ref currentY);
            return TextPathRenderResult.Rendered;
        }

        if (!TryCreateTextPathRunPlacements(runs, pathSamples, isClosedLoop, hOffset, verticalOffset, viewport, geometryBounds, assetLoader, out var positionedRuns, out var endOffset, out var endVOffset))
        {
            return TextPathRenderResult.NotRendered;
        }

        var fallbackResolver = positionedRuns.Count > 0
            ? GetFallbackCodepointResolver(positionedRuns[0].StyleSource)
            : GetFallbackCodepointResolver(svgTextPath);
        for (var i = 0; i < positionedRuns.Count; i++)
        {
            var runBounds = MeasureCodepointPlacementBounds(positionedRuns[i].StyleSource, positionedRuns[i].Text, positionedRuns[i].Placements, geometryBounds, assetLoader, out _, fallbackResolver);
            UnionBounds(ref bounds, runBounds);
        }

        var textPathCursorDistance = GetTextPathCursorDistance(svgTextPath, pathLength, endOffset);
        AdvanceTextPathPosition(pathSamples, textPathCursorDistance, endVOffset, isClosedLoop, ref currentX, ref currentY);
        return TextPathRenderResult.Rendered;
    }

    private static void MeasureTextRef(
        SvgTextRef svgTextRef,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds,
        RotationState? rotationState)
    {
        if (!IsTextReferenceRenderingEnabled(assetLoader))
        {
            return;
        }

        if (SvgService.HasRecursiveReference(svgTextRef, static e => SvgService.GetEffectiveReferenceUri(e, e.ReferencedElement), new HashSet<Uri>()))
        {
            return;
        }

        var svgReferencedText = SvgService.GetReference<SvgTextBase>(svgTextRef, SvgService.GetEffectiveReferenceUri(svgTextRef, svgTextRef.ReferencedElement));
        if (svgReferencedText is null)
        {
            return;
        }

        MeasureTextBase(svgReferencedText, ref currentX, ref currentY, viewport, assetLoader, ref bounds, rotationState, inheritedAbsolutePositionState: null, trimLeadingWhitespaceAtStart: true);
    }

    private static SKRect MeasureTextStringBounds(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        float[]? rotations,
        out float advance)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, viewport, paint);

        if (TryGetUniformRunRotation(svgTextBase, text, rotations, out var uniformRotation))
        {
            var bounds = MeasureTextStringBounds(svgTextBase, text, anchorX, anchorY, viewport, assetLoader, Array.Empty<float>(), out advance);
            return RotateBounds(bounds, new SKPoint(anchorX, anchorY), uniformRotation);
        }

        var isVertical = IsVerticalWritingMode(svgTextBase);
        if (isVertical &&
            TryCreateVerticalTextRunPlacements(svgTextBase, text, anchorX, anchorY, viewport, paint.TextAlign, assetLoader, rotations, out var verticalPlacements, out var verticalAdvance))
        {
            advance = verticalAdvance;
            return MeasureVerticalTextRunPlacementsBounds(svgTextBase, verticalPlacements, viewport, assetLoader, out _);
        }

        if ((isVertical || HasPerGlyphLayoutAdjustments(svgTextBase, text)) &&
            TryCreateAlignedCodepointPlacements(svgTextBase, text, anchorX, anchorY, viewport, paint.TextAlign, assetLoader, rotations, out var placements, out var totalAdvance))
        {
            advance = totalAdvance;
            return MeasureCodepointPlacementBounds(svgTextBase, text, placements, viewport, assetLoader, out _);
        }

        if (SvgFontTextRenderer.TryGetLayout(svgTextBase, text, paint, assetLoader, out var svgFontLayout) && svgFontLayout is not null)
        {
            advance = EnsureWhitespaceAdvance(text, paint, assetLoader, svgFontLayout.Advance);
            var svgStartX = anchorX;
            if (paint.TextAlign == SKTextAlign.Center)
            {
                svgStartX -= advance * 0.5f;
            }
            else if (paint.TextAlign == SKTextAlign.Right)
            {
                svgStartX -= advance;
            }

            return ExpandTextBoundsWithAdvanceBox(svgTextBase, svgFontLayout.GetBounds(svgStartX, anchorY), svgStartX, anchorY, advance, paint, assetLoader);
        }

        if (RequiresSyntheticSmallCaps(svgTextBase, text))
        {
            return MeasureSyntheticSmallCapsBounds(svgTextBase, text, anchorX, anchorY, paint.TextAlign, paint, assetLoader, out advance);
        }

        var naturalTotalAdvance = MeasureTextAdvance(svgTextBase, text, viewport, assetLoader);
        var startX = paint.TextAlign switch
        {
            SKTextAlign.Center => anchorX - (naturalTotalAdvance * 0.5f),
            SKTextAlign.Right => anchorX - naturalTotalAdvance,
            _ => anchorX
        };

        if (TryMeasureFallbackTextBounds(svgTextBase, text, startX, anchorY, paint, assetLoader, out var measuredBounds, out advance))
        {
            return ExpandTextBoundsWithAdvanceBox(svgTextBase, measuredBounds, startX, anchorY, advance, paint, assetLoader);
        }

        var metrics = assetLoader.GetFontMetrics(paint);
        advance = naturalTotalAdvance;
        return new SKRect(startX, anchorY + metrics.Ascent, startX + naturalTotalAdvance, anchorY + metrics.Descent);
    }

    private static SKRect MeasurePositionedTextStringBounds(
        SvgTextBase svgTextBase,
        string text,
        SKPoint[] points,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        float[]? rotations,
        out float advance)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, viewport, paint);
        paint.TextAlign = SKTextAlign.Left;

        var bounds = SKRect.Empty;
        advance = 0f;
        var placements = CreatePositionedCodepointPlacements(svgTextBase, text, points, rotations);

        var placementIndex = 0;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var placement = placements[placementIndex];
            var localPaint = paint.Clone();
            if (SvgFontTextRenderer.TryGetLayout(svgTextBase, codepoint, localPaint, assetLoader, out var svgFontLayout) &&
                svgFontLayout is not null)
            {
                UnionBounds(ref bounds, RotateBounds(svgFontLayout.GetBounds(placement.Point.X, placement.Point.Y), placement.Point, placement.RotationDegrees));
                advance = svgFontLayout.Advance;
                placementIndex++;
                continue;
            }

            var resolved = ResolveFallbackCodepoint(svgTextBase, codepoint, localPaint, assetLoader);
            MeasurePositionedCodepoints(resolved.Text, placements, resolved.Paint, assetLoader, ref bounds, ref placementIndex, ref advance);
        }

        return bounds;
    }

    private static void UnionBounds(ref SKRect bounds, SKRect candidate)
    {
        if (candidate.IsEmpty)
        {
            return;
        }

        bounds = bounds.IsEmpty
            ? candidate
            : SKRect.Union(bounds, candidate);
    }

    private static void GetPositionsX(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader, List<float> xs)
    {
        for (var i = 0; i < svgTextBase.X.Count; i++)
        {
            xs.Add(ResolveTextUnitValue(svgTextBase.X[i], UnitRenderingType.HorizontalOffset, svgTextBase, viewport, assetLoader));
        }
    }

    private static void GetPositionsY(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader, List<float> ys)
    {
        for (var i = 0; i < svgTextBase.Y.Count; i++)
        {
            ys.Add(ResolveTextUnitValue(svgTextBase.Y[i], UnitRenderingType.VerticalOffset, svgTextBase, viewport, assetLoader));
        }
    }

    private static void GetPositionsDX(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader, List<float> dxs)
    {
        for (var i = 0; i < svgTextBase.Dx.Count; i++)
        {
            dxs.Add(ResolveTextUnitValue(svgTextBase.Dx[i], UnitRenderingType.HorizontalOffset, svgTextBase, viewport, assetLoader));
        }
    }

    private static void GetPositionsDY(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader, List<float> dys)
    {
        for (var i = 0; i < svgTextBase.Dy.Count; i++)
        {
            dys.Add(ResolveTextUnitValue(svgTextBase.Dy[i], UnitRenderingType.VerticalOffset, svgTextBase, viewport, assetLoader));
        }
    }

    private static float ResolveTextUnitValue(
        SvgUnit unit,
        UnitRenderingType renderingType,
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader)
    {
        return unit.Type switch
        {
            SvgUnitType.Em => GetTextFontSize(svgTextBase, viewport) * unit.Value,
            SvgUnitType.Ex => ResolveTextXHeight(svgTextBase, viewport, assetLoader) * unit.Value,
            _ => unit.ToDeviceValue(renderingType, svgTextBase, viewport)
        };
    }

    private static float GetTextFontSize(SvgTextBase svgTextBase, SKRect viewport)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, viewport, paint);
        return paint.TextSize;
    }

    private static float ResolveTextXHeight(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, viewport, paint);
        paint.TextAlign = SKTextAlign.Left;

        if (TryGetRenderedTextLocalBounds("x", paint, assetLoader, out var xBounds) && !xBounds.IsEmpty)
        {
            return Math.Max(0f, xBounds.Height);
        }

        var metrics = assetLoader.GetFontMetrics(paint);
        return Math.Max(0f, paint.TextSize * 0.5f + Math.Min(0f, metrics.Ascent * 0.1f));
    }

    private static bool TryCreatePositionedCodepointPoints(
        SvgTextBase svgTextBase,
        string text,
        IReadOnlyList<float> xs,
        IReadOnlyList<float> ys,
        IReadOnlyList<float> dxs,
        IReadOnlyList<float> dys,
        float initialX,
        float initialY,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        float[]? rotations,
        out SKPoint[] points)
    {
        var hasPerGlyphPositioning = xs.Count > 1 || ys.Count > 1 || dxs.Count > 1 || dys.Count > 1;
        if (string.IsNullOrEmpty(text) ||
            !hasPerGlyphPositioning)
        {
            points = Array.Empty<SKPoint>();
            return false;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        var codepointCount = codepoints.Count;
        if (codepointCount == 0)
        {
            points = Array.Empty<SKPoint>();
            return false;
        }

        points = new SKPoint[codepointCount];
        var useContextualAdvances = xs.Count <= 1;
        var naturalAdvances = useContextualAdvances
            ? MeasureNaturalCodepointAdvances(svgTextBase, text, codepoints, geometryBounds, assetLoader)
            : null;
        var currentX = initialX;
        var currentY = initialY;
        var baselineShift = GetBaselineShiftVector(svgTextBase, geometryBounds, assetLoader);
        for (var i = 0; i < codepointCount; i++)
        {
            var resetX = i < xs.Count;
            var resetY = i < ys.Count;
            if (i < xs.Count)
            {
                currentX = xs[i];
            }

            if (i < ys.Count)
            {
                currentY = ys[i];
            }

            if (i < dxs.Count)
            {
                currentX += dxs[i];
            }

            if (i < dys.Count)
            {
                currentY += dys[i];
            }

            if (resetX)
            {
                currentX += baselineShift.X;
            }

            if (resetY)
            {
                currentY += baselineShift.Y;
            }

            points[i] = new SKPoint(currentX, currentY);
            var inlineAdvance = naturalAdvances is not null
                ? naturalAdvances[i]
                : MeasureTextAdvance(svgTextBase, codepoints[i], geometryBounds, assetLoader);
            ApplyInlineAdvance(svgTextBase, ref currentX, ref currentY, inlineAdvance);
        }

        return true;
    }

    private static PositionedCodepointPlacement[] CreatePositionedCodepointPlacements(
        SvgTextBase svgTextBase,
        string text,
        SKPoint[] points,
        float[]? rotations)
    {
        var codepoints = SplitCodepointsReadOnly(text);
        if (points.Length == 0 || codepoints.Count == 0)
        {
            return Array.Empty<PositionedCodepointPlacement>();
        }

        var placements = new PositionedCodepointPlacement[points.Length];
        for (var i = 0; i < points.Length; i++)
        {
            var codepoint = i < codepoints.Count ? codepoints[i] : string.Empty;
            placements[i] = new PositionedCodepointPlacement(points[i], GetCodepointRotationDegrees(svgTextBase, codepoint, rotations, i), 1f, points[i].X);
        }

        return placements;
    }

    private static void MeasurePositionedCodepoints(
        string text,
        PositionedCodepointPlacement[] placements,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds,
        ref int placementIndex,
        ref float advance)
    {
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var glyphBounds = new SKRect();
            var glyphAdvance = assetLoader.MeasureText(codepoint, paint, ref glyphBounds);
            var metrics = assetLoader.GetFontMetrics(paint);
            var placement = placements[placementIndex++];
            var candidate = glyphBounds.IsEmpty
                ? new SKRect(placement.Point.X, placement.Point.Y + metrics.Ascent, placement.Point.X + glyphAdvance, placement.Point.Y + metrics.Descent)
                : new SKRect(placement.Point.X + glyphBounds.Left, placement.Point.Y + glyphBounds.Top, placement.Point.X + glyphBounds.Right, placement.Point.Y + glyphBounds.Bottom);
            UnionBounds(ref bounds, RotateBounds(candidate, placement.Point, placement.RotationDegrees));
            advance = glyphAdvance;
        }
    }

    private static int CountCodepoints(string text)
    {
        return text.Length - CountLowSurrogates(text);
    }

    private static int GetLastCodepointStart(string text)
    {
        return text.Length - (char.IsLowSurrogate(text[text.Length - 1]) ? 2 : 1);
    }

    private static bool TryReadNextCodepoint(string text, ref int charIndex, out string codepoint)
    {
        if (charIndex >= text.Length)
        {
            codepoint = string.Empty;
            return false;
        }

        var start = charIndex++;
        if (text[start] < 0x80)
        {
            codepoint = s_asciiCodepointStrings[text[start]];
            return true;
        }

        if (charIndex < text.Length && char.IsHighSurrogate(text[start]) && char.IsLowSurrogate(text[charIndex]))
        {
            charIndex++;
        }

        codepoint = text.Substring(start, charIndex - start);
        return true;
    }

    private static string[] CreateAsciiCodepointStrings()
    {
        var values = new string[128];
        for (var i = 0; i < values.Length; i++)
        {
            values[i] = new string((char)i, 1);
        }

        return values;
    }

    private static int CountLowSurrogates(string text)
    {
        var count = 0;
        for (var i = 0; i < text.Length; i++)
        {
            if (char.IsLowSurrogate(text[i]))
            {
                count++;
            }
        }

        return count;
    }

    private static float[]? GetPositionedRotations(SvgTextBase svgTextBase, int codepointCount)
    {
        if (codepointCount <= 0)
        {
            return null;
        }

        if (TryParseRotateValues(svgTextBase, out var rotations))
        {
            return ExpandRotateValues(rotations!, codepointCount);
        }

        for (SvgElement? current = svgTextBase.Parent; current is not null; current = current.Parent)
        {
            if (current is SvgTextBase textBase &&
                TryParseRotateValues(textBase, out rotations))
            {
                return ExpandRotateValues(rotations!, codepointCount);
            }
        }

        return null;
    }
}

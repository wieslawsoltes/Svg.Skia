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

    private static bool TryDrawSimpleAsciiCodepointPlacements(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKRect geometryBounds,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        out float advance)
    {
        advance = 0f;
        if (!TryCreateSimpleAsciiPositionedRunPaint(svgTextBase, text, placements, paint, assetLoader, out var runPaint, out var codepoints))
        {
            return false;
        }

        if (TryDrawCompactPositionedTextRun(codepoints, placements, runPaint, canvas))
        {
            return true;
        }

        for (var i = 0; i < codepoints.Count; i++)
        {
            DrawPositionedText(codepoints[i], placements[i], runPaint, canvas);
        }

        return true;
    }

    private static bool TryDrawCompactPositionedTextRun(
        IReadOnlyList<string> codepoints,
        PositionedCodepointPlacement[] placements,
        SKPaint paint,
        SKCanvas canvas)
    {
        if (codepoints.Count < MinCompactPositionedTextRunCodepoints ||
            codepoints.Count != placements.Length ||
            HasCustomTextShapingProperties(paint))
        {
            return false;
        }

        var fragments = new PositionedTextRunFragment[codepoints.Count];
        for (var i = 0; i < codepoints.Count; i++)
        {
            var placement = placements[i];
            fragments[i] = new PositionedTextRunFragment(
                codepoints[i],
                placement.Point,
                placement.RotationDegrees,
                placement.ScaleX,
                placement.ScaleOriginX);
        }

        canvas.DrawPositionedTextRun(fragments, paint);
        return true;
    }

    private static bool HasCustomTextShapingProperties(SKPaint paint)
    {
        return !string.IsNullOrEmpty(paint.FontFeatureSettings) ||
               !string.IsNullOrEmpty(paint.FontKerning) ||
               !string.IsNullOrEmpty(paint.FontVariantLigatures);
    }

    private static bool TryDrawGraphemeClusterPlacements(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        FallbackCodepointResolver fallbackResolver,
        out float advance)
    {
        advance = 0f;
        if (string.IsNullOrEmpty(text) ||
            placements.Length <= 1 ||
            IsSimpleAsciiSequentialCompileText(text))
        {
            return false;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count != placements.Length)
        {
            return false;
        }

        var clusterStarts = SvgTextBoundaryResolver.Default.GetGraphemeClusterStartCharIndexes(text);
        if (clusterStarts.Count == 0)
        {
            return false;
        }

        if (clusterStarts.Count >= codepoints.Count)
        {
            return false;
        }

        var codepointOffsets = CreateCodepointCharOffsets(codepoints);
        var hasMultiCodepointCluster = false;
        for (var clusterIndex = 0; clusterIndex < clusterStarts.Count; clusterIndex++)
        {
            var clusterStart = clusterStarts[clusterIndex];
            var clusterEnd = clusterIndex + 1 < clusterStarts.Count
                ? clusterStarts[clusterIndex + 1]
                : text.Length;
            var firstCodepointIndex = GetCodepointIndexFromCharOffset(codepointOffsets, clusterStart);
            var endCodepointIndex = GetTextPathCodepointBoundaryIndex(codepointOffsets, clusterEnd);
            if (firstCodepointIndex < 0 || endCodepointIndex < 0)
            {
                return false;
            }

            if (endCodepointIndex - firstCodepointIndex > 1)
            {
                hasMultiCodepointCluster = true;
                break;
            }
        }

        if (!hasMultiCodepointCluster)
        {
            return false;
        }

        for (var clusterIndex = 0; clusterIndex < clusterStarts.Count; clusterIndex++)
        {
            var clusterStart = clusterStarts[clusterIndex];
            var clusterEnd = clusterIndex + 1 < clusterStarts.Count
                ? clusterStarts[clusterIndex + 1]
                : text.Length;
            var firstCodepointIndex = GetCodepointIndexFromCharOffset(codepointOffsets, clusterStart);
            var endCodepointIndex = GetTextPathCodepointBoundaryIndex(codepointOffsets, clusterEnd);
            if (firstCodepointIndex < 0 || endCodepointIndex <= firstCodepointIndex || endCodepointIndex > placements.Length)
            {
                return false;
            }

            var clusterText = text.Substring(clusterStart, clusterEnd - clusterStart);
            var placement = placements[firstCodepointIndex];
            if (fallbackResolver.TryGet(svgTextBase, clusterText, paint, out var cached))
            {
                DrawPositionedText(cached.Text, placement, cached.Paint, canvas);
                advance = cached.Advance * placement.ScaleX;
                continue;
            }

            var localPaint = paint.Clone();
            if (SvgFontTextRenderer.TryGetLayout(svgTextBase, clusterText, localPaint, assetLoader, out var svgFontLayout) &&
                svgFontLayout is not null)
            {
                DrawPositionedLayout(svgFontLayout, placement, localPaint, canvas);
                advance = svgFontLayout.Advance * placement.ScaleX;
                continue;
            }

            var resolved = fallbackResolver.Resolve(svgTextBase, clusterText, localPaint, assetLoader);
            DrawPositionedText(resolved.Text, placement, resolved.Paint, canvas);
            advance = resolved.Advance * placement.ScaleX;
        }

        return true;
    }

    private static void AppendCodepointPlacementsPath(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        SKPath path,
        FallbackCodepointResolver? fallbackResolver = null)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;
        fallbackResolver ??= GetFallbackCodepointResolver(svgTextBase);

        var placementIndex = 0;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var placement = placements[placementIndex++];
            if (fallbackResolver.TryGet(svgTextBase, codepoint, paint, out var cached))
            {
                AppendPositionedTextPath(path, cached.Text, placement, cached.Paint, assetLoader);
                continue;
            }

            var localPaint = paint.Clone();
            if (SvgFontTextRenderer.TryGetLayout(svgTextBase, codepoint, localPaint, assetLoader, out var svgFontLayout) &&
                svgFontLayout is not null)
            {
                AppendPositionedLayoutPath(path, svgFontLayout, placement);
                continue;
            }

            var resolved = fallbackResolver.Resolve(svgTextBase, codepoint, localPaint, assetLoader);
            AppendPositionedTextPath(path, resolved.Text, placement, resolved.Paint, assetLoader);
        }
    }

    private static SKRect MeasureCodepointPlacementBounds(
        SvgTextBase svgTextBase,
        string text,
        IReadOnlyList<string> codepoints,
        PositionedCodepointPlacement[] placements,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out float advance,
        FallbackCodepointResolver? fallbackResolver = null)
    {
        if (codepoints.Count != placements.Length)
        {
            return MeasureCodepointPlacementBounds(svgTextBase, text, placements, geometryBounds, assetLoader, out advance, fallbackResolver);
        }

        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;

        var bounds = SKRect.Empty;
        advance = 0f;
        if (TryMeasureSimpleAsciiCodepointPlacementBounds(svgTextBase, text, placements, paint, assetLoader, out bounds))
        {
            return bounds;
        }

        fallbackResolver ??= GetFallbackCodepointResolver(svgTextBase);
        for (var i = 0; i < codepoints.Count; i++)
        {
            if (TryMeasurePositionedCodepointBounds(svgTextBase, codepoints[i], placements[i], paint, assetLoader, fallbackResolver, out var candidateBounds, out var candidateAdvance))
            {
                UnionBounds(ref bounds, candidateBounds);
                advance = candidateAdvance;
            }
        }

        return bounds;
    }

    private static SKRect MeasureCodepointPlacementBounds(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out float advance,
        FallbackCodepointResolver? fallbackResolver = null)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;

        var bounds = SKRect.Empty;
        advance = 0f;
        if (TryMeasureSimpleAsciiCodepointPlacementBounds(svgTextBase, text, placements, paint, assetLoader, out bounds))
        {
            return bounds;
        }

        fallbackResolver ??= GetFallbackCodepointResolver(svgTextBase);
        var placementIndex = 0;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var placement = placements[placementIndex++];
            if (TryMeasurePositionedCodepointBounds(svgTextBase, codepoint, placement, paint, assetLoader, fallbackResolver, out var candidateBounds, out var candidateAdvance))
            {
                UnionBounds(ref bounds, candidateBounds);
                advance = candidateAdvance;
            }
        }

        return bounds;
    }

    private static bool TryMeasureSimpleAsciiCodepointPlacementBounds(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out SKRect bounds)
    {
        bounds = SKRect.Empty;
        if (!TryCreateSimpleAsciiPositionedRunPaint(svgTextBase, text, placements, paint, assetLoader, out var runPaint, out var codepoints))
        {
            return false;
        }

        var hasMetrics = false;
        var metrics = default(SKFontMetrics);
        var spaceAdvance = float.NaN;
        for (var i = 0; i < codepoints.Count; i++)
        {
            var placement = placements[i];
            SKRect candidate;
            if (TryGetRenderedTextLocalBounds(codepoints[i], runPaint, assetLoader, out var glyphBounds))
            {
                candidate = new SKRect(
                    placement.Point.X + glyphBounds.Left,
                    placement.Point.Y + glyphBounds.Top,
                    placement.Point.X + glyphBounds.Right,
                    placement.Point.Y + glyphBounds.Bottom);
            }
            else
            {
                if (!hasMetrics)
                {
                    metrics = assetLoader.GetFontMetrics(runPaint);
                    hasMetrics = true;
                }

                var glyphAdvance = codepoints[i] == " "
                    ? spaceAdvance
                    : float.NaN;
                if (!IsValidPositiveAdvance(glyphAdvance))
                {
                    var glyphMeasureBounds = new SKRect();
                    glyphAdvance = assetLoader.MeasureText(codepoints[i], runPaint, ref glyphMeasureBounds);
                    if (codepoints[i] == " ")
                    {
                        spaceAdvance = glyphAdvance;
                    }
                }

                candidate = new SKRect(
                    placement.Point.X,
                    placement.Point.Y + metrics.Ascent,
                    placement.Point.X + glyphAdvance,
                    placement.Point.Y + metrics.Descent);
            }

            candidate = ScaleBoundsX(candidate, GetScalePivot(placement), placement.ScaleX);
            candidate = RotateBounds(candidate, placement.Point, placement.RotationDegrees);
            UnionBounds(ref bounds, candidate);
        }

        return true;
    }

    private static bool TryCreateSimpleAsciiPositionedBoundsPaint(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out SKPaint runPaint,
        out SKFontMetrics metrics,
        out float padding)
    {
        runPaint = new SKPaint();
        metrics = default;
        padding = 0f;

        if (!IsSimpleAsciiSequentialCompileText(text) ||
            RequiresSyntheticSmallCaps(svgTextBase, text))
        {
            return false;
        }

        PaintingService.SetPaintText(svgTextBase, geometryBounds, runPaint);
        runPaint.TextAlign = SKTextAlign.Left;

        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (!string.Equals(fallbackText, text, StringComparison.Ordinal) ||
            HasPositionedSvgFontLayouts(svgTextBase, text, runPaint, assetLoader) ||
            !TryCreateSingleSpanShapingPaint(text, runPaint, assetLoader, out runPaint) ||
            runPaint.Typeface is null)
        {
            return false;
        }

        metrics = assetLoader.GetFontMetrics(runPaint);
        padding = Math.Max(1f, runPaint.TextSize * 0.25f);
        return metrics.Descent > metrics.Ascent;
    }

    private static SKRect CreateFastPositionedTextBounds(
        PositionedCodepointPlacement placement,
        float advance,
        SKFontMetrics metrics,
        float padding)
    {
        var bounds = new SKRect(
            placement.Point.X - padding,
            placement.Point.Y + metrics.Ascent - padding,
            placement.Point.X + advance + padding,
            placement.Point.Y + metrics.Descent + padding);
        bounds = ScaleBoundsX(bounds, GetScalePivot(placement), placement.ScaleX);
        return RotateBounds(bounds, placement.Point, placement.RotationDegrees);
    }

    private static bool TryCreateSimpleAsciiPositionedRunPaint(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out SKPaint runPaint,
        out IReadOnlyList<string> codepoints)
    {
        runPaint = paint;
        codepoints = Array.Empty<string>();
        if (placements.Length == 0 ||
            !IsSimpleAsciiSequentialCompileText(text) ||
            RequiresSyntheticSmallCaps(svgTextBase, text))
        {
            return false;
        }

        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (!string.Equals(fallbackText, text, StringComparison.Ordinal))
        {
            return false;
        }

        if (HasPositionedSvgFontLayouts(svgTextBase, text, paint, assetLoader) ||
            !TryCreateSingleSpanShapingPaint(text, paint, assetLoader, out runPaint) ||
            runPaint.Typeface is null)
        {
            return false;
        }

        codepoints = SplitCodepointsReadOnly(text);
        return codepoints.Count == placements.Length;
    }

    private static bool TryMeasurePositionedCodepointBounds(
        SvgTextBase svgTextBase,
        string codepoint,
        PositionedCodepointPlacement placement,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        FallbackCodepointResolver fallbackResolver,
        out SKRect bounds,
        out float advance)
    {
        if (fallbackResolver.TryGet(svgTextBase, codepoint, paint, out var cached))
        {
            if (!cached.HasLocalBounds)
            {
                cached = fallbackResolver.ResolveWithLocalBounds(svgTextBase, codepoint, paint, assetLoader);
            }

            return TryMeasureResolvedFallbackCodepointBounds(cached, placement, assetLoader, out bounds, out advance);
        }

        var localPaint = paint.Clone();
        if (SvgFontTextRenderer.TryGetLayout(svgTextBase, codepoint, localPaint, assetLoader, out var svgFontLayout) &&
            svgFontLayout is not null)
        {
            bounds = svgFontLayout.GetBounds(placement.Point.X, placement.Point.Y);
            bounds = ScaleBoundsX(bounds, GetScalePivot(placement), placement.ScaleX);
            bounds = RotateBounds(bounds, placement.Point, placement.RotationDegrees);
            advance = svgFontLayout.Advance * placement.ScaleX;
            return true;
        }

        var resolved = fallbackResolver.ResolveWithLocalBounds(svgTextBase, codepoint, localPaint, assetLoader);
        return TryMeasureResolvedFallbackCodepointBounds(resolved, placement, assetLoader, out bounds, out advance);
    }

    private static bool TryMeasureResolvedFallbackCodepointBounds(
        ResolvedFallbackCodepoint resolved,
        PositionedCodepointPlacement placement,
        ISvgAssetLoader assetLoader,
        out SKRect bounds,
        out float advance)
    {
        if (resolved.HasLocalBounds)
        {
            bounds = new SKRect(
                placement.Point.X + resolved.LocalBounds.Left,
                placement.Point.Y + resolved.LocalBounds.Top,
                placement.Point.X + resolved.LocalBounds.Right,
                placement.Point.Y + resolved.LocalBounds.Bottom);
        }
        else if (TryGetRenderedTextLocalBounds(resolved.Text, resolved.Paint, assetLoader, out var glyphBounds))
        {
            bounds = new SKRect(
                placement.Point.X + glyphBounds.Left,
                placement.Point.Y + glyphBounds.Top,
                placement.Point.X + glyphBounds.Right,
                placement.Point.Y + glyphBounds.Bottom);
        }
        else
        {
            var metrics = assetLoader.GetFontMetrics(resolved.Paint);
            bounds = new SKRect(
                placement.Point.X,
                placement.Point.Y + metrics.Ascent,
                placement.Point.X + resolved.Advance,
                placement.Point.Y + metrics.Descent);
        }

        bounds = ScaleBoundsX(bounds, GetScalePivot(placement), placement.ScaleX);
        bounds = RotateBounds(bounds, placement.Point, placement.RotationDegrees);
        advance = resolved.Advance * placement.ScaleX;
        return true;
    }

    private static bool TryGetCodepointDecorationExtents(
        SvgTextBase svgTextBase,
        string codepoint,
        PositionedCodepointPlacement placement,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        FallbackCodepointResolver? fallbackResolver,
        out float leftOffset,
        out float rightOffset)
    {
        leftOffset = 0f;
        rightOffset = 0f;
        fallbackResolver ??= GetFallbackCodepointResolver(svgTextBase);

        if (fallbackResolver.TryGet(svgTextBase, codepoint, paint, out var cached))
        {
            rightOffset = cached.Advance;
            return rightOffset > leftOffset;
        }

        var localPaint = paint.Clone();
        if (SvgFontTextRenderer.TryGetLayout(svgTextBase, codepoint, localPaint, assetLoader, out var svgFontLayout) &&
            svgFontLayout is not null)
        {
            leftOffset = 0f;
            rightOffset = svgFontLayout.Advance;
            return rightOffset > leftOffset;
        }

        var resolved = fallbackResolver.Resolve(svgTextBase, codepoint, localPaint, assetLoader);
        leftOffset = 0f;
        rightOffset = resolved.Advance;
        return rightOffset > leftOffset;
    }

    private static bool TryGetRenderedTextLocalBounds(
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out SKRect bounds)
    {
        var canCache = text.Length <= RenderedTextLocalBoundsCacheMaxTextLength;
        var cacheKey = canCache ? CreateRenderedTextLocalBoundsCacheKey(assetLoader, text, paint) : default;
        if (canCache && s_renderedTextLocalBoundsCache.TryGetValue(cacheKey, out bounds))
        {
            return true;
        }

        var path = assetLoader.GetTextPath(text, paint, 0f, 0f);
        if (path is not null && !path.IsEmpty)
        {
            bounds = path.Bounds;
            return CacheRenderedTextLocalBoundsIfNeeded(canCache, cacheKey, bounds);
        }

        bounds = new SKRect();
        assetLoader.MeasureText(text, paint, ref bounds);
        return CacheRenderedTextLocalBoundsIfNeeded(canCache, cacheKey, bounds);
    }
}

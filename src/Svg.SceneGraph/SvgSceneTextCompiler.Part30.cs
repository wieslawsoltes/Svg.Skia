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

    private static void ApplyTextPathAbsolutePosition(
        IReadOnlyList<PathSample> pathSamples,
        float baseOffset,
        float baseVOffset,
        float? x,
        float? y,
        ref float currentOffset,
        ref float currentVOffset)
    {
        if (!x.HasValue && !y.HasValue)
        {
            return;
        }

        if (x.HasValue)
        {
            currentOffset = baseOffset + x.Value;
            currentVOffset = baseVOffset;
            return;
        }

        _ = y;
    }

    private static void ApplyTextPathUserSpaceOffset(
        IReadOnlyList<PathSample> pathSamples,
        float dx,
        float dy,
        ref float currentOffset,
        ref float currentVOffset)
    {
        if (Math.Abs(dx) <= 0.001f && Math.Abs(dy) <= 0.001f)
        {
            return;
        }

        if (!TryGetTextPathPoint(currentOffset, currentVOffset, pathSamples, out var currentPoint))
        {
            currentOffset += dx;
            currentVOffset += dy;
            return;
        }

        var targetPoint = new SKPoint(currentPoint.X + dx, currentPoint.Y + dy);
        if (TryProjectPointOntoTextPath(pathSamples, targetPoint, out var projectedOffset, out var projectedVOffset))
        {
            currentOffset = projectedOffset;
            currentVOffset = projectedVOffset;
            return;
        }

        currentOffset += dx;
        currentVOffset += dy;
    }

    private static bool TryCreateStretchedTextPathRunPaths(
        IReadOnlyList<TextPathRun> runs,
        IReadOnlyList<PathSample> pathSamples,
        float pathLength,
        bool isClosedLoop,
        float startOffset,
        float baseVOffset,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out List<StretchedTextPathRun> stretchedRuns,
        out float endOffset,
        out float endVOffset,
        float? specifiedLengthOverride = null)
    {
        stretchedRuns = new List<StretchedTextPathRun>();
        endOffset = startOffset;
        endVOffset = baseVOffset;
        if (runs.Count == 0 || pathSamples.Count < 2 || pathLength <= 0f)
        {
            return false;
        }

        var currentOffset = startOffset;
        var currentVOffset = baseVOffset;
        var runLengthOverrides = CreateTextPathRunLengthOverrides(runs, viewport, geometryBounds, assetLoader, isVertical: false, specifiedLengthOverride);
        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            ApplyTextPathAbsolutePosition(pathSamples, startOffset, baseVOffset, run.X, run.Y, ref currentOffset, ref currentVOffset);
            currentOffset += run.Dx;
            currentVOffset += run.Dy;

            var lengthSource = ResolveTextPathLengthSource(run);
            var lengthOverride = ResolveTextPathRunLengthOverride(runs.Count, i, run, lengthSource, runLengthOverrides, specifiedLengthOverride);
            if (TryCreateStretchedTextPathRunPath(run.StyleSource, lengthSource, run.Text, currentOffset, currentVOffset, pathSamples, pathLength, isClosedLoop, viewport, geometryBounds, assetLoader, out var stretchedText, out var stretchedPath, out var decorations, out var advance, specifiedLengthOverride: lengthOverride))
            {
                stretchedRuns.Add(new StretchedTextPathRun(run.StyleSource, run.TextPathSource, ResolveTextPathFilterSource(run), stretchedText, stretchedPath, decorations));
            }

            currentOffset += advance;
        }

        endOffset = currentOffset;
        endVOffset = currentVOffset;
        return stretchedRuns.Count > 0;
    }

    private static bool TryCreateStretchedTextPathRunPath(
        SvgTextBase svgTextBase,
        SvgTextBase lengthSource,
        string text,
        float startOffset,
        float baseVOffset,
        IReadOnlyList<PathSample> pathSamples,
        float pathLength,
        bool isClosedLoop,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out string stretchedText,
        out SKPath stretchedPath,
        out IReadOnlyList<StretchedTextPathDecorationRun> decorations,
        out float totalAdvance,
        float? specifiedLengthOverride = null)
    {
        stretchedText = string.Empty;
        stretchedPath = new SKPath();
        decorations = Array.Empty<StretchedTextPathDecorationRun>();
        var naturalAdvance = MeasureNaturalTextAdvance(svgTextBase, text, geometryBounds, assetLoader);
        totalAdvance = MeasureTextAdvance(svgTextBase, text, geometryBounds, assetLoader);
        if (string.IsNullOrEmpty(text) || totalAdvance <= 0f)
        {
            return false;
        }

        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;
        stretchedText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (TryCreateBrowserCompatibleFullRunPaint(svgTextBase, stretchedText, paint, assetLoader, out var runPaint, out var shapedText))
        {
            paint = runPaint;
            stretchedText = shapedText;
        }

        var baselineVOffset = baseVOffset + GetBaselineOffset(svgTextBase, viewport, assetLoader);
        var clusterText = RemoveBidiFormattingControls(stretchedText);
        var effectiveClusterText = string.IsNullOrEmpty(clusterText) ? stretchedText : clusterText;
        var isRightToLeftTextRun = IsRightToLeft(svgTextBase) || ContainsRightToLeftStrongDirection(effectiveClusterText);
        var hasEffectiveSpacingAdjustments = HasEffectiveSpacingAdjustments(svgTextBase, effectiveClusterText);
        var hasShapedGlyphPath = TryCreateShapedStretchedTextPathRunOutline(
            svgTextBase,
            effectiveClusterText,
            paint,
            isRightToLeftTextRun,
            assetLoader,
            out var shapedGlyphPath);

        var specifiedLength = 0f;
        var hasOwnTextLength = specifiedLengthOverride.HasValue;
        if (hasOwnTextLength)
        {
            specifiedLength = specifiedLengthOverride.GetValueOrDefault();
        }
        else
        {
            hasOwnTextLength = TryGetOwnTextLength(lengthSource, viewport, isVertical: false, out specifiedLength);
        }

        var hasActiveTextLengthAdjustment = hasOwnTextLength &&
                                            specifiedLength > 0f &&
                                            Math.Abs(specifiedLength - naturalAdvance) > TextLengthTolerance;
        if (hasActiveTextLengthAdjustment)
        {
            var lengthAdjust = GetOwnLengthAdjust(lengthSource);
            if ((lengthAdjust == SvgTextLengthAdjust.Spacing ||
                 lengthAdjust == SvgTextLengthAdjust.SpacingAndGlyphs ||
                 hasEffectiveSpacingAdjustments) &&
                TryCreateClusterAdjustedStretchedTextPathRunPath(
                    svgTextBase,
                    effectiveClusterText,
                    paint,
                    isRightToLeftTextRun,
                    naturalAdvance,
                    specifiedLength,
                    lengthAdjust == SvgTextLengthAdjust.Spacing,
                    startOffset,
                    baselineVOffset,
                    pathSamples,
                    pathLength,
                    isClosedLoop,
                    geometryBounds,
                    assetLoader,
                    lengthAdjust == SvgTextLengthAdjust.SpacingAndGlyphs,
                    out stretchedPath,
                    out totalAdvance))
            {
                decorations = CreateStretchedTextPathDecorationRuns(svgTextBase, totalAdvance, pathSamples, pathLength, isClosedLoop, startOffset, baselineVOffset, geometryBounds, assetLoader);
                return true;
            }

            if (lengthAdjust == SvgTextLengthAdjust.Spacing &&
                isRightToLeftTextRun &&
                naturalAdvance > 0f &&
                TryCreateScaledStretchedTextPathRunPath(
                    string.IsNullOrEmpty(clusterText) ? stretchedText : clusterText,
                    paint,
                    naturalAdvance,
                    specifiedLength,
                    startOffset,
                    baselineVOffset,
                    pathSamples,
                    pathLength,
                    isClosedLoop,
                    assetLoader,
                    out stretchedPath))
            {
                totalAdvance = specifiedLength;
                decorations = CreateStretchedTextPathDecorationRuns(svgTextBase, totalAdvance, pathSamples, pathLength, isClosedLoop, startOffset, baselineVOffset, geometryBounds, assetLoader);
                return true;
            }

            if (lengthAdjust == SvgTextLengthAdjust.SpacingAndGlyphs && naturalAdvance > 0f)
            {
                var adjustedGlyphPath = hasShapedGlyphPath && shapedGlyphPath is not null
                    ? shapedGlyphPath.DeepClone()
                    : assetLoader.GetTextPath(stretchedText, paint, 0f, 0f);
                if (adjustedGlyphPath is null || adjustedGlyphPath.IsEmpty)
                {
                    return false;
                }

                ScalePathX(adjustedGlyphPath, new SKPoint(0f, 0f), specifiedLength / naturalAdvance);
                totalAdvance = specifiedLength;

                if (!TryWarpTextOutlinePath(adjustedGlyphPath, pathSamples, pathLength, isClosedLoop, startOffset, baselineVOffset, out stretchedPath))
                {
                    return false;
                }

                decorations = CreateStretchedTextPathDecorationRuns(svgTextBase, totalAdvance, pathSamples, pathLength, isClosedLoop, startOffset, baselineVOffset, geometryBounds, assetLoader);
                return true;
            }

            totalAdvance = specifiedLength;
        }
        else if (hasEffectiveSpacingAdjustments &&
                 TryCreateClusterAdjustedStretchedTextPathRunPath(
                     svgTextBase,
                     effectiveClusterText,
                     paint,
                     isRightToLeftTextRun,
                     naturalAdvance,
                     0f,
                     false,
                     startOffset,
                     baselineVOffset,
                     pathSamples,
                     pathLength,
                     isClosedLoop,
                     geometryBounds,
                     assetLoader,
                     false,
                     out stretchedPath,
                     out totalAdvance))
        {
            decorations = CreateStretchedTextPathDecorationRuns(svgTextBase, totalAdvance, pathSamples, pathLength, isClosedLoop, startOffset, baselineVOffset, geometryBounds, assetLoader);
            return true;
        }

        var glyphPath = hasShapedGlyphPath && shapedGlyphPath is not null
            ? shapedGlyphPath
            : assetLoader.GetTextPath(stretchedText, paint, 0f, 0f);
        if (glyphPath is null || glyphPath.IsEmpty)
        {
            return false;
        }

        if (!TryWarpTextOutlinePath(glyphPath, pathSamples, pathLength, isClosedLoop, startOffset, baselineVOffset, out stretchedPath))
        {
            return false;
        }

        decorations = CreateStretchedTextPathDecorationRuns(svgTextBase, totalAdvance, pathSamples, pathLength, isClosedLoop, startOffset, baselineVOffset, geometryBounds, assetLoader);
        return true;
    }

    private static bool TryCreateShapedStretchedTextPathRunOutline(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        bool isRightToLeft,
        ISvgAssetLoader assetLoader,
        out SKPath glyphPath)
    {
        glyphPath = new SKPath();
        return assetLoader is ISvgTextGlyphRunPathResolver pathResolver &&
               TryShapeStretchTextRun(svgTextBase, text, paint, isRightToLeft, assetLoader, out var shapedRun) &&
               TryCreateGlyphRunPath(pathResolver, shapedRun, paint, out glyphPath);
    }

    private static bool TryCreateGlyphRunPath(
        ISvgTextGlyphRunPathResolver pathResolver,
        ShapedGlyphRun shapedRun,
        SKPaint paint,
        out SKPath glyphPath)
    {
        glyphPath = new SKPath();
        if (shapedRun.Glyphs.Length == 0 ||
            shapedRun.Points.Length != shapedRun.Glyphs.Length ||
            !pathResolver.TryGetGlyphRunPath(shapedRun, paint, 0f, 0f, out glyphPath))
        {
            return false;
        }

        return glyphPath is { IsEmpty: false } && HasMeaningfulPathExtent(glyphPath);
    }

    private static bool TryCreateScaledStretchedTextPathRunPath(
        string text,
        SKPaint paint,
        float naturalAdvance,
        float specifiedLength,
        float startOffset,
        float baseVOffset,
        IReadOnlyList<PathSample> pathSamples,
        float pathLength,
        bool isClosedLoop,
        ISvgAssetLoader assetLoader,
        out SKPath stretchedPath)
    {
        stretchedPath = new SKPath();
        if (string.IsNullOrEmpty(text) || naturalAdvance <= 0f || specifiedLength <= 0f)
        {
            return false;
        }

        var adjustedGlyphPath = assetLoader.GetTextPath(text, paint, 0f, 0f);
        if (adjustedGlyphPath is null || adjustedGlyphPath.IsEmpty)
        {
            return false;
        }

        TranslatePath(adjustedGlyphPath, -adjustedGlyphPath.Bounds.Left, 0f);
        ScalePathX(adjustedGlyphPath, new SKPoint(0f, 0f), specifiedLength / naturalAdvance);
        return TryWarpTextOutlinePath(adjustedGlyphPath, pathSamples, pathLength, isClosedLoop, startOffset, baseVOffset, out stretchedPath);
    }

    private static bool TryCreateClusterAdjustedStretchedTextPathRunPath(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        bool isRightToLeft,
        float naturalAdvance,
        float targetAdvance,
        bool distributeTextLengthGap,
        float startOffset,
        float baseVOffset,
        IReadOnlyList<PathSample> pathSamples,
        float pathLength,
        bool isClosedLoop,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool scaleGlyphsAndSpacing,
        out SKPath stretchedPath,
        out float adjustedAdvance)
    {
        stretchedPath = new SKPath();
        adjustedAdvance = 0f;
        if (naturalAdvance <= 0f ||
            !TryCreateStretchedTextPathClusters(svgTextBase, text, paint, isRightToLeft, geometryBounds, assetLoader, out var clusters) ||
            clusters.Count == 0)
        {
            return false;
        }

        var plannerClusters = new SvgTextPathLayoutPlanner.StretchClusterInput[clusters.Count];
        for (var i = 0; i < clusters.Count; i++)
        {
            var spacingAfter = i < clusters.Count - 1
                ? ResolveStretchClusterSpacing(svgTextBase, clusters[i], geometryBounds)
                : 0f;
            plannerClusters[i] = new SvgTextPathLayoutPlanner.StretchClusterInput(
                clusters[i].NaturalOffset,
                clusters[i].NaturalAdvance,
                spacingAfter);
        }

        if (!SvgTextPathLayoutPlanner.TryCreateStretchClusterPlan(
                plannerClusters,
                naturalAdvance,
                targetAdvance,
                distributeTextLengthGap,
                scaleGlyphsAndSpacing,
                out var stretchPlan))
        {
            return false;
        }

        var appendedPath = false;
        adjustedAdvance = stretchPlan.AdjustedAdvance;
        for (var i = 0; i < stretchPlan.Placements.Count; i++)
        {
            var placement = stretchPlan.Placements[i];
            var cluster = clusters[placement.ClusterIndex];
            var adjustedOffset = placement.AdjustedOffset;
            var scaleX = placement.ScaleX;
            var clusterPath = cluster.NaturalPath?.DeepClone() ??
                              assetLoader.GetTextPath(
                                  cluster.Text,
                                  paint,
                                  scaleX != 1f ? cluster.NaturalOffset : isRightToLeft ? 0f : adjustedOffset,
                                  0f);
            if (clusterPath is null || clusterPath.IsEmpty)
            {
                continue;
            }

            if (scaleX != 1f)
            {
                ScalePathX(clusterPath, new SKPoint(0f, 0f), scaleX);
                TranslatePath(clusterPath, adjustedOffset - (cluster.NaturalOffset * scaleX), 0f);
            }
            else if (cluster.NaturalPath is not null)
            {
                TranslatePath(clusterPath, adjustedOffset - cluster.NaturalOffset, 0f);
            }
            else if (isRightToLeft)
            {
                TranslatePath(clusterPath, adjustedOffset - clusterPath.Bounds.Left, 0f);
            }

            if (!TryWarpTextOutlinePath(clusterPath, pathSamples, pathLength, isClosedLoop, startOffset, baseVOffset, out var warpedClusterPath))
            {
                return false;
            }

            if (!appendedPath)
            {
                stretchedPath.FillType = warpedClusterPath.FillType;
            }

            AppendPathCommands(stretchedPath, warpedClusterPath);
            appendedPath = true;
        }

        if (!appendedPath || stretchedPath.IsEmpty || !HasMeaningfulPathExtent(stretchedPath))
        {
            return false;
        }

        if (!isRightToLeft)
        {
            return true;
        }

        var minimumRtlSpacingExtent = Math.Max(TextLengthTolerance, Math.Min(25f, adjustedAdvance * 0.25f));
        return Math.Abs(stretchedPath.Bounds.Width) > minimumRtlSpacingExtent;
    }

    private static float ResolveStretchClusterSpacing(
        SvgTextBase svgTextBase,
        StretchedTextPathCluster cluster,
        SKRect geometryBounds)
    {
        var spacing = 0f;
        if (SupportsLetterSpacing(cluster.Text))
        {
            spacing += ResolveSpacingValue(svgTextBase, svgTextBase.LetterSpacing, geometryBounds, cluster.NaturalAdvance);
        }

        if (IsWhitespaceCodepoint(cluster.Text))
        {
            spacing += ResolveSpacingValue(svgTextBase, svgTextBase.WordSpacing, geometryBounds, cluster.NaturalAdvance);
        }

        return spacing;
    }

    private static bool HasMeaningfulPathExtent(SKPath path)
    {
        var bounds = path.Bounds;
        return Math.Max(Math.Abs(bounds.Width), Math.Abs(bounds.Height)) > TextLengthTolerance;
    }

    private static string RemoveBidiFormattingControls(string text)
    {
        if (string.IsNullOrEmpty(text))
        {
            return text;
        }

        StringBuilder? builder = null;
        for (var i = 0; i < text.Length; i++)
        {
            if (!IsBidiFormattingControl(text[i]))
            {
                builder?.Append(text[i]);
                continue;
            }

            if (builder is null)
            {
                builder = new StringBuilder(text.Length);
                if (i > 0)
                {
                    builder.Append(text, 0, i);
                }
            }
        }

        return builder?.ToString() ?? text;
    }

    private static bool IsBidiFormattingControl(char ch)
    {
        return ch is '\u061C' or '\u200E' or '\u200F' or
            >= '\u202A' and <= '\u202E' or
            >= '\u2066' and <= '\u2069';
    }

    private static bool TryCreateStretchedTextPathClusters(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        bool isRightToLeft,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out List<StretchedTextPathCluster> clusters)
    {
        return TryCreateShapedStretchedTextPathClusters(svgTextBase, text, paint, isRightToLeft, assetLoader, out clusters) ||
               TryCreateFallbackStretchedTextPathClusters(svgTextBase, text, geometryBounds, assetLoader, out clusters);
    }
}

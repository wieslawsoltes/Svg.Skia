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

    private static bool TryCreateShapedStretchedTextPathClusters(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        bool isRightToLeft,
        ISvgAssetLoader assetLoader,
        out List<StretchedTextPathCluster> clusters)
    {
        clusters = new List<StretchedTextPathCluster>();
        if (string.IsNullOrEmpty(text) ||
            !TryShapeStretchTextRun(svgTextBase, text, paint, isRightToLeft, assetLoader, out var shapedRun) ||
            shapedRun.Glyphs.Length == 0 ||
            shapedRun.Points.Length != shapedRun.Glyphs.Length ||
            shapedRun.Clusters.Length != shapedRun.Glyphs.Length)
        {
            return false;
        }

        if (!SvgTextPathLayoutPlanner.TryCreateStretchTextClusterRanges(text, shapedRun.Clusters, out var clusterRanges))
        {
            return false;
        }

        var pathResolver = assetLoader as ISvgTextGlyphRunPathResolver;
        var glyphIndex = 0;
        var emittedClusters = new HashSet<int>();
        while (glyphIndex < shapedRun.Glyphs.Length)
        {
            var clusterCharIndex = shapedRun.Clusters[glyphIndex];
            if (clusterCharIndex < 0 ||
                clusterCharIndex >= text.Length ||
                !TryGetStretchTextClusterRange(clusterRanges, clusterCharIndex, out var clusterRange) ||
                !emittedClusters.Add(clusterRange.Start) ||
                !TryGetStretchClusterText(text, clusterRange, out var clusterText))
            {
                clusters.Clear();
                return false;
            }

            var clusterGlyphStart = glyphIndex;
            var clusterPointX = shapedRun.Points[glyphIndex].X;
            glyphIndex++;
            while (glyphIndex < shapedRun.Glyphs.Length &&
                   TryGetStretchTextClusterRange(clusterRanges, shapedRun.Clusters[glyphIndex], out var nextClusterRange) &&
                   nextClusterRange.Start == clusterRange.Start)
            {
                glyphIndex++;
            }

            var clusterGlyphCount = glyphIndex - clusterGlyphStart;
            var nextPointX = glyphIndex < shapedRun.Points.Length
                ? shapedRun.Points[glyphIndex].X
                : shapedRun.Advance;
            var clusterAdvance = Math.Max(0f, Math.Abs(nextPointX - clusterPointX));
            SKPath? clusterPath = null;
            if (pathResolver is not null &&
                TryCreateShapedClusterGlyphRunPath(pathResolver, shapedRun, clusterGlyphStart, clusterGlyphCount, paint, out var shapedClusterPath))
            {
                clusterPath = shapedClusterPath;
            }

            clusters.Add(new StretchedTextPathCluster(
                clusterText,
                clusterPointX,
                clusterAdvance,
                clusterPath));
        }

        return clusters.Count > 0;
    }

    private static bool TryCreateShapedClusterGlyphRunPath(
        ISvgTextGlyphRunPathResolver pathResolver,
        ShapedGlyphRun shapedRun,
        int glyphStart,
        int glyphCount,
        SKPaint paint,
        out SKPath clusterPath)
    {
        clusterPath = new SKPath();
        if (glyphStart < 0 ||
            glyphCount <= 0 ||
            glyphStart + glyphCount > shapedRun.Glyphs.Length ||
            shapedRun.Points.Length != shapedRun.Glyphs.Length ||
            shapedRun.Clusters.Length != shapedRun.Glyphs.Length)
        {
            return false;
        }

        var glyphs = new ushort[glyphCount];
        var points = new SKPoint[glyphCount];
        var clusters = new int[glyphCount];
        Array.Copy(shapedRun.Glyphs, glyphStart, glyphs, 0, glyphCount);
        Array.Copy(shapedRun.Points, glyphStart, points, 0, glyphCount);
        Array.Copy(shapedRun.Clusters, glyphStart, clusters, 0, glyphCount);

        return TryCreateGlyphRunPath(
            pathResolver,
            new ShapedGlyphRun(glyphs, points, clusters, shapedRun.Advance),
            paint,
            out clusterPath);
    }

    private static bool TryGetStretchTextClusterRange(
        IReadOnlyList<SvgTextPathLayoutPlanner.StretchTextClusterRange> ranges,
        int charIndex,
        out SvgTextPathLayoutPlanner.StretchTextClusterRange range)
    {
        for (var i = 0; i < ranges.Count; i++)
        {
            var candidate = ranges[i];
            if (charIndex >= candidate.Start && charIndex < candidate.End)
            {
                range = candidate;
                return true;
            }

            if (charIndex < candidate.Start)
            {
                break;
            }
        }

        range = default;
        return false;
    }

    private static bool TryGetStretchClusterText(
        string text,
        SvgTextPathLayoutPlanner.StretchTextClusterRange range,
        out string clusterText)
    {
        clusterText = string.Empty;
        if (range.Start < 0 ||
            range.End <= range.Start ||
            range.End > text.Length)
        {
            return false;
        }

        clusterText = text.Substring(range.Start, range.End - range.Start);
        return clusterText.Length > 0;
    }

    private static bool TryGetSortedClusterStarts(string text, IReadOnlyList<int> shapedClusters, out int[] clusterStarts)
    {
        clusterStarts = Array.Empty<int>();
        if (string.IsNullOrEmpty(text) || shapedClusters.Count == 0)
        {
            return false;
        }

        var starts = new SortedSet<int>();
        for (var i = 0; i < shapedClusters.Count; i++)
        {
            var clusterStart = shapedClusters[i];
            if (clusterStart < 0 || clusterStart >= text.Length)
            {
                return false;
            }

            starts.Add(clusterStart);
        }

        clusterStarts = starts.ToArray();
        return clusterStarts.Length > 0;
    }

    private static bool TryGetClusterText(string text, IReadOnlyList<int> clusterStarts, int clusterStart, out string clusterText)
    {
        clusterText = string.Empty;
        var startIndex = 0;
        while (startIndex < clusterStarts.Count && clusterStarts[startIndex] < clusterStart)
        {
            startIndex++;
        }

        if (startIndex >= clusterStarts.Count || clusterStarts[startIndex] != clusterStart)
        {
            return false;
        }

        var clusterEnd = startIndex + 1 < clusterStarts.Count
            ? clusterStarts[startIndex + 1]
            : text.Length;
        if (clusterEnd <= clusterStart || clusterEnd > text.Length)
        {
            return false;
        }

        clusterText = text.Substring(clusterStart, clusterEnd - clusterStart);
        return clusterText.Length > 0;
    }

    private static bool TryShapeStretchTextRun(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        bool isRightToLeft,
        ISvgAssetLoader assetLoader,
        out ShapedGlyphRun shapedRun)
    {
        if (assetLoader is ISvgTextDirectedGlyphRunResolver directedGlyphRunResolver)
        {
            return directedGlyphRunResolver.TryShapeGlyphRun(text, paint, isRightToLeft, out shapedRun);
        }

        if (assetLoader is ISvgTextGlyphRunResolver glyphRunResolver)
        {
            return glyphRunResolver.TryShapeGlyphRun(text, paint, out shapedRun);
        }

        shapedRun = default;
        return false;
    }

    private static bool TryCreateFallbackStretchedTextPathClusters(
        SvgTextBase svgTextBase,
        string text,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out List<StretchedTextPathCluster> clusters)
    {
        clusters = new List<StretchedTextPathCluster>();
        if (string.IsNullOrEmpty(text))
        {
            return false;
        }

        if (!SvgTextPathLayoutPlanner.TryCreateFallbackStretchTextClusterRanges(text, out var textElementRanges) ||
            textElementRanges.Length == 0)
        {
            return false;
        }

        var prefixBuilder = new StringBuilder();
        var previousPrefixAdvance = 0f;
        for (var i = 0; i < textElementRanges.Length; i++)
        {
            if (!TryGetStretchClusterText(text, textElementRanges[i], out var textElement))
            {
                clusters.Clear();
                return false;
            }

            prefixBuilder.Append(textElement);
            var prefixAdvance = MeasureNaturalTextAdvance(svgTextBase, prefixBuilder.ToString(), geometryBounds, assetLoader);
            clusters.Add(new StretchedTextPathCluster(
                textElement,
                previousPrefixAdvance,
                Math.Max(0f, prefixAdvance - previousPrefixAdvance)));
            previousPrefixAdvance = prefixAdvance;
        }

        return clusters.Count > 0;
    }

    private static IReadOnlyList<StretchedTextPathDecorationRun> CreateStretchedTextPathDecorationRuns(
        SvgTextBase svgTextBase,
        float totalAdvance,
        IReadOnlyList<PathSample> pathSamples,
        float pathLength,
        bool isClosedLoop,
        float startOffset,
        float baseVOffset,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var decorationLayers = ResolveTextDecorationLayers(svgTextBase);
        if (decorationLayers.Count == 0 || totalAdvance <= 0f)
        {
            return Array.Empty<StretchedTextPathDecorationRun>();
        }

        var decorations = new List<StretchedTextPathDecorationRun>();
        for (var i = 0; i < decorationLayers.Count; i++)
        {
            var layer = decorationLayers[i];
            var metricsPaint = CreateTextMetricsPaint(layer.MetricsSource, geometryBounds);
            var metrics = assetLoader.GetFontMetrics(metricsPaint);

            AppendStretchedTextPathDecorationRun(layer, totalAdvance, metricsPaint, metrics, SvgTextDecoration.Overline, pathSamples, pathLength, isClosedLoop, startOffset, baseVOffset, decorations);
            AppendStretchedTextPathDecorationRun(layer, totalAdvance, metricsPaint, metrics, SvgTextDecoration.LineThrough, pathSamples, pathLength, isClosedLoop, startOffset, baseVOffset, decorations);
            AppendStretchedTextPathDecorationRun(layer, totalAdvance, metricsPaint, metrics, SvgTextDecoration.Underline, pathSamples, pathLength, isClosedLoop, startOffset, baseVOffset, decorations);
        }

        return decorations.Count > 0
            ? decorations
            : Array.Empty<StretchedTextPathDecorationRun>();
    }

    private static void AppendStretchedTextPathDecorationRun(
        TextDecorationLayer layer,
        float totalAdvance,
        SKPaint metricsPaint,
        SKFontMetrics metrics,
        SvgTextDecoration decorationKind,
        IReadOnlyList<PathSample> pathSamples,
        float pathLength,
        bool isClosedLoop,
        float startOffset,
        float baseVOffset,
        List<StretchedTextPathDecorationRun> decorations)
    {
        if (!layer.Decorations.HasFlag(decorationKind) ||
            !TryCreateLinearDecorationPath(0f, 0f, totalAdvance, metricsPaint, metrics, decorationKind, out var decorationPath) ||
            !TryWarpTextOutlinePath(decorationPath, pathSamples, pathLength, isClosedLoop, startOffset, baseVOffset, out var stretchedDecorationPath))
        {
            return;
        }

        decorations.Add(new StretchedTextPathDecorationRun(layer, stretchedDecorationPath, decorationKind));
    }

    private static bool TryWarpTextOutlinePath(
        SKPath glyphPath,
        IReadOnlyList<PathSample> pathSamples,
        float pathLength,
        bool isClosedLoop,
        float startOffset,
        float baseVOffset,
        out SKPath stretchedPath)
    {
        var plannerSamples = GetTextPathPlannerSamples(pathSamples);
        var options = new SvgTextPathLayoutPlanner.MappingOptions(pathLength, isClosedLoop, startOffset, baseVOffset);
        return SvgTextPathLayoutPlanner.TryWarpTextOutlinePathOrFallback(glyphPath, glyphPath.Bounds, plannerSamples, options, out stretchedPath);
    }

    private static bool TryCreateTextPathCodepointPlacements(
        SvgTextBase svgTextBase,
        SvgTextBase lengthSource,
        string text,
        float startOffset,
        float baseVOffset,
        IReadOnlyList<PathSample> pathSamples,
        bool isClosedLoop,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out string renderedText,
        out PositionedCodepointPlacement[] placements,
        out float totalAdvance,
        out SKRect fastBounds,
        float? specifiedLengthOverride = null)
    {
        renderedText = string.Empty;
        placements = Array.Empty<PositionedCodepointPlacement>();
        totalAdvance = 0f;
        fastBounds = SKRect.Empty;

        if (string.IsNullOrEmpty(text) || pathSamples.Count < 2)
        {
            return false;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0)
        {
            return false;
        }

        var pathLength = pathSamples[pathSamples.Count - 1].Distance;
        var isSimpleAsciiText = IsSimpleAsciiSequentialCompileText(text);
        var naturalAdvances = MeasureNaturalCodepointAdvances(svgTextBase, text, codepoints, geometryBounds, assetLoader);
        var placementAdvances = CreateTextPathPlacementAdvances(text, codepoints, naturalAdvances);
        var letterSpacingUnit = svgTextBase.LetterSpacing;
        var wordSpacingUnit = svgTextBase.WordSpacing;
        var hasLetterSpacingAdjustment = HasSpacingAdjustment(letterSpacingUnit) &&
                                         (isSimpleAsciiText || !SuppressesLetterSpacingForRun(text));
        var hasWordSpacingAdjustment = HasSpacingAdjustment(wordSpacingUnit);
        var letterSpacingIsPercentage = hasLetterSpacingAdjustment && letterSpacingUnit.Type == SvgUnitType.Percentage;
        var wordSpacingIsPercentage = hasWordSpacingAdjustment && wordSpacingUnit.Type == SvgUnitType.Percentage;
        var fixedLetterSpacing = hasLetterSpacingAdjustment && !letterSpacingIsPercentage
            ? letterSpacingUnit.ToDeviceValue(UnitRenderingType.Horizontal, svgTextBase, geometryBounds)
            : 0f;
        var fixedWordSpacing = hasWordSpacingAdjustment && !wordSpacingIsPercentage
            ? wordSpacingUnit.ToDeviceValue(UnitRenderingType.Horizontal, svgTextBase, geometryBounds)
            : 0f;
        var naturalLength = 0f;
        for (var i = 0; i < codepoints.Count; i++)
        {
            naturalLength += naturalAdvances[i];
            if (i >= codepoints.Count - 1)
            {
                continue;
            }

            if (hasLetterSpacingAdjustment && SupportsTextPathLetterSpacing(isSimpleAsciiText, text, codepoints, i))
            {
                naturalLength += letterSpacingIsPercentage
                    ? ResolveSpacingValue(svgTextBase, letterSpacingUnit, geometryBounds, naturalAdvances[i])
                    : fixedLetterSpacing;
            }

            if (hasWordSpacingAdjustment && IsTextPathWhitespace(isSimpleAsciiText, text, codepoints, i))
            {
                naturalLength += wordSpacingIsPercentage
                    ? ResolveSpacingValue(svgTextBase, wordSpacingUnit, geometryBounds, naturalAdvances[i])
                    : fixedWordSpacing;
            }
        }

        totalAdvance = naturalLength;
        var glyphScaleX = 1f;
        var extraGapAdvance = 0f;
        var scaleRunFromStart = false;
        var specifiedLength = specifiedLengthOverride ??
                              (TryGetOwnTextLength(lengthSource, viewport, IsVerticalWritingMode(svgTextBase), out var ownSpecifiedLength)
                                  ? ownSpecifiedLength
                                  : 0f);
        var hasActiveTextLengthAdjustment = specifiedLength > 0f &&
                                            Math.Abs(naturalLength - specifiedLength) > TextLengthTolerance;
        if (hasActiveTextLengthAdjustment)
        {
            if (GetOwnLengthAdjust(lengthSource) == SvgTextLengthAdjust.Spacing && codepoints.Count > 1)
            {
                extraGapAdvance = (specifiedLength - totalAdvance) / (codepoints.Count - 1);
                totalAdvance = specifiedLength;
            }
            else if (totalAdvance > 0f)
            {
                glyphScaleX = specifiedLength / totalAdvance;
                scaleRunFromStart = true;
                totalAdvance = specifiedLength;
            }
        }

        var rotations = GetPositionedRotations(svgTextBase, codepoints.Count);
        var currentVOffset = baseVOffset + GetBaselineOffset(svgTextBase, viewport, assetLoader);
        var plannerSamples = GetTextPathPlannerSamples(pathSamples);
        var placementBuffer = new PositionedCodepointPlacement[codepoints.Count];
        var visibleStartIndex = -1;
        var visibleCount = 0;
        var placementOffset = startOffset;
        var closedLoopEndOffset = isClosedLoop && pathLength > 0f
            ? startOffset + pathLength
            : float.PositiveInfinity;
        var pathSegmentIndex = 1;
        var previousSampleOffset = float.NegativeInfinity;
        var canCreateFastBounds = TryCreateSimpleAsciiPositionedBoundsPaint(
            svgTextBase,
            text,
            geometryBounds,
            assetLoader,
            out _,
            out var fastBoundsMetrics,
            out var fastBoundsPadding);

        for (var i = 0; i < codepoints.Count; i++)
        {
            var glyphAdvance = scaleRunFromStart
                ? placementAdvances[i] * glyphScaleX
                : placementAdvances[i];
            if (!IsValidPositiveAdvance(glyphAdvance))
            {
                glyphAdvance = 0f;
            }

            var letterSpacing = 0f;
            var wordSpacing = 0f;
            if (i < codepoints.Count - 1)
            {
                if (hasLetterSpacingAdjustment && SupportsTextPathLetterSpacing(isSimpleAsciiText, text, codepoints, i))
                {
                    letterSpacing = letterSpacingIsPercentage
                        ? ResolveSpacingValue(svgTextBase, letterSpacingUnit, geometryBounds, naturalAdvances[i])
                        : fixedLetterSpacing;
                }

                if (hasWordSpacingAdjustment && IsTextPathWhitespace(isSimpleAsciiText, text, codepoints, i))
                {
                    wordSpacing = wordSpacingIsPercentage
                        ? ResolveSpacingValue(svgTextBase, wordSpacingUnit, geometryBounds, naturalAdvances[i])
                        : fixedWordSpacing;
                }
            }

            var clusterAdvance = glyphAdvance + letterSpacing + wordSpacing;
            if (!scaleRunFromStart)
            {
                clusterAdvance += extraGapAdvance;
            }

            var glyphMidOffset = placementOffset + (glyphAdvance * 0.5f);
            if (glyphMidOffset >= closedLoopEndOffset)
            {
                break;
            }

            var sampleOffset = glyphMidOffset;
            if (isClosedLoop && pathLength > 0f)
            {
                sampleOffset = NormalizeClosedPathDistance(glyphMidOffset, pathLength);
            }
            else if (glyphMidOffset <= 0f)
            {
                placementOffset += clusterAdvance;
                continue;
            }

            if (!isClosedLoop && glyphMidOffset >= pathLength)
            {
                break;
            }

            if (sampleOffset < previousSampleOffset)
            {
                pathSegmentIndex = 1;
            }

            previousSampleOffset = sampleOffset;

            if (!SvgTextPathLayoutPlanner.TryGetPointAndTangent(plannerSamples, sampleOffset, ref pathSegmentIndex, out var rawPoint, out var tangent))
            {
                return false;
            }

            var codepointRotationDegrees = rotations is null
                ? 0f
                : GetCodepointRotationDegrees(svgTextBase, codepoints[i], rotations, i);
            var angleDegrees = (float)(Math.Atan2(tangent.Y, tangent.X) * 180d / Math.PI);
            var finalAngleDegrees = angleDegrees + codepointRotationDegrees;
            var baselineDirection = RotateTextPathTangent(tangent, codepointRotationDegrees);
            var baselineNormal = new SKPoint(-baselineDirection.Y, baselineDirection.X);
            var point = new SKPoint(
                rawPoint.X + (baselineNormal.X * currentVOffset) - (baselineDirection.X * glyphAdvance * 0.5f),
                rawPoint.Y + (baselineNormal.Y * currentVOffset) - (baselineDirection.Y * glyphAdvance * 0.5f));

            if (visibleStartIndex < 0)
            {
                visibleStartIndex = i;
            }

            var placement = new PositionedCodepointPlacement(
                point,
                finalAngleDegrees,
                scaleRunFromStart ? glyphScaleX : 1f,
                point.X,
                placementOffset);
            placementBuffer[visibleCount++] = placement;

            if (canCreateFastBounds)
            {
                var unscaledAdvance = IsValidPositiveAdvance(placementAdvances[i])
                    ? placementAdvances[i]
                    : 0f;
                var candidateBounds = CreateFastPositionedTextBounds(
                    placement,
                    unscaledAdvance,
                    fastBoundsMetrics,
                    fastBoundsPadding);
                UnionBounds(ref fastBounds, candidateBounds);
            }

            if (i < codepoints.Count - 1)
            {
                placementOffset += clusterAdvance;
            }
        }

        if (visibleCount == 0)
        {
            return false;
        }

        if (visibleCount == placementBuffer.Length)
        {
            placements = placementBuffer;
            renderedText = text;
        }
        else
        {
            placements = new PositionedCodepointPlacement[visibleCount];
            Array.Copy(placementBuffer, placements, visibleCount);
            renderedText = CreateCodepointRangeText(codepoints, visibleStartIndex, visibleCount);
        }

        return true;
    }
}

using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal static partial class SvgSceneTextCompiler
{

    private static bool TryCreateBidiClusterSources(
        SvgTextBase svgTextBase,
        string text,
        SKRect viewport,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out TextDomClusterSource[] sources,
        out float totalAdvance)
    {
        sources = Array.Empty<TextDomClusterSource>();
        totalAdvance = 0f;
        if (string.IsNullOrEmpty(text) ||
            IsVerticalWritingMode(svgTextBase) ||
            HasOwnTextLengthAdjustment(svgTextBase))
        {
            return false;
        }

        var baseDirection = IsRightToLeft(svgTextBase) ? SvgTextDirection.RightToLeft : SvgTextDirection.LeftToRight;
        var mode = SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase);
        var visualRuns = SvgTextBidiResolver.CreateVisualRuns(text, baseDirection, mode);
        if (visualRuns.Count <= 1)
        {
            return false;
        }

        var preserveLogicalRtlPlacement = mode == SvgUnicodeBidiMode.PlainText &&
                                          ResolvePlainTextDirection(text, baseDirection) == SvgTextDirection.RightToLeft &&
                                          !HasPlainTextParagraphSeparator(text);
        if (preserveLogicalRtlPlacement)
        {
            visualRuns = visualRuns.OrderBy(static run => run.StartCharIndex).ToList();
        }

        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0)
        {
            return false;
        }

        var charOffsets = CreateCodepointCharOffsets(codepoints);
        var advances = MeasureNaturalCodepointAdvances(svgTextBase, text, codepoints, viewport, assetLoader);
        if (advances.Length != codepoints.Count)
        {
            return false;
        }

        var bidiSources = new List<TextDomClusterSource>(codepoints.Count);
        for (var runIndex = 0; runIndex < visualRuns.Count; runIndex++)
        {
            var run = visualRuns[runIndex];
            if (!TryGetCodepointRange(charOffsets, run.StartCharIndex, run.StartCharIndex + run.Length, out var startCodepointIndex, out var endCodepointIndex))
            {
                return false;
            }

            if (run.Direction == SvgTextDirection.RightToLeft && !preserveLogicalRtlPlacement)
            {
                for (var i = endCodepointIndex - 1; i >= startCodepointIndex; i--)
                {
                    AppendBidiClusterSource(codepoints, charOffsets, advances, i, bidiSources, ref totalAdvance);
                }

                continue;
            }

            for (var i = startCodepointIndex; i < endCodepointIndex; i++)
            {
                AppendBidiClusterSource(codepoints, charOffsets, advances, i, bidiSources, ref totalAdvance);
            }
        }

        sources = bidiSources.ToArray();
        return sources.Length > 0;
    }

    private static void AppendBidiClusterSource(
        IReadOnlyList<string> codepoints,
        IReadOnlyList<int> charOffsets,
        IReadOnlyList<float> advances,
        int codepointIndex,
        List<TextDomClusterSource> sources,
        ref float totalAdvance)
    {
        var advance = codepointIndex >= 0 && codepointIndex < advances.Count
            ? Math.Max(0f, advances[codepointIndex])
            : 0f;
        sources.Add(new TextDomClusterSource(
            codepointIndex,
            codepoints[codepointIndex],
            totalAdvance,
            advance)
        {
            FirstCharIndex = charOffsets[codepointIndex]
        });
        totalAdvance += advance;
    }

    private static SvgTextDirection ResolvePlainTextDirection(string text, SvgTextDirection fallback)
    {
        var codepoints = SplitCodepointsReadOnly(text);
        for (var i = 0; i < codepoints.Count; i++)
        {
            var direction = SvgTextBidiResolver.GetStrongDirection(codepoints[i]);
            if (direction > 0)
            {
                return SvgTextDirection.LeftToRight;
            }

            if (direction < 0)
            {
                return SvgTextDirection.RightToLeft;
            }
        }

        return fallback;
    }

    private static bool HasPlainTextParagraphSeparator(string text)
    {
        return text.IndexOf('\n') >= 0 || text.IndexOf('\r') >= 0;
    }

    private static bool TryGetCodepointRange(
        IReadOnlyList<int> charOffsets,
        int startCharIndex,
        int endCharIndex,
        out int startCodepointIndex,
        out int endCodepointIndex)
    {
        startCodepointIndex = GetCodepointBoundaryIndexFromCharOffset(charOffsets, startCharIndex);
        endCodepointIndex = GetCodepointBoundaryIndexFromCharOffset(charOffsets, endCharIndex);
        return startCodepointIndex >= 0 &&
               endCodepointIndex >= startCodepointIndex &&
               endCodepointIndex < charOffsets.Count;
    }

    private static int GetCodepointBoundaryIndexFromCharOffset(IReadOnlyList<int> charOffsets, int charOffset)
    {
        for (var i = 0; i < charOffsets.Count; i++)
        {
            if (charOffsets[i] == charOffset)
            {
                return i;
            }
        }

        return -1;
    }

    private static bool TryCreateSvgFontClusterSources(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out TextDomClusterSource[] sources,
        out float totalAdvance)
    {
        sources = Array.Empty<TextDomClusterSource>();
        totalAdvance = 0f;
        if (!SvgFontTextRenderer.TryGetLayout(svgTextBase, text, paint, assetLoader, includeGlyphTexts: true, out var svgFontLayout) ||
            svgFontLayout is null)
        {
            return false;
        }

        var placements = svgFontLayout.GlyphPlacements;
        var placementTexts = svgFontLayout.GlyphTexts;
        if (placements.Count == 0 || placementTexts is null || placementTexts.Count != placements.Count)
        {
            return false;
        }

        var clusterSources = new List<TextDomClusterSource>(placements.Count);
        var codepointIndex = 0;
        for (var i = 0; i < placements.Count; i++)
        {
            if (placementTexts[i].Length == 0)
            {
                continue;
            }

            var nextRelativeOffset = GetNextSvgFontClusterRelativeOffset(placements, placementTexts, i + 1, svgFontLayout.Advance);
            clusterSources.Add(new TextDomClusterSource(
                codepointIndex,
                placementTexts[i],
                placements[i].RelativeX,
                Math.Max(0f, nextRelativeOffset - placements[i].RelativeX)));
            codepointIndex += CountCodepoints(placementTexts[i]);
        }

        sources = clusterSources.ToArray();
        totalAdvance = svgFontLayout.Advance;
        return true;
    }

    private static float GetNextSvgFontClusterRelativeOffset(
        IReadOnlyList<SvgFontTextRenderer.SvgGlyphPlacementResult> placements,
        IReadOnlyList<string> placementTexts,
        int startIndex,
        float fallbackOffset)
    {
        for (var i = startIndex; i < placements.Count && i < placementTexts.Count; i++)
        {
            if (placementTexts[i].Length > 0)
            {
                return placements[i].RelativeX;
            }
        }

        return fallbackOffset;
    }

    private static bool TryCreateShapedClusterSources(
        SvgTextBase svgTextBase,
        string text,
        SKRect viewport,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out TextDomClusterSource[] sources,
        out float totalAdvance)
    {
        sources = Array.Empty<TextDomClusterSource>();
        totalAdvance = 0f;
        if (!TryCreateSingleRunShapingPaint(text, paint, assetLoader, out var shapingPaint) ||
            !TryShapeCodepointRun(text, shapingPaint, assetLoader, out var shapedRun))
        {
            return false;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0 ||
            shapedRun.Glyphs.Length == 0 ||
            shapedRun.Points.Length != shapedRun.Glyphs.Length ||
            shapedRun.Clusters.Length != shapedRun.Glyphs.Length)
        {
            return false;
        }

        var codepointCharOffsets = CreateCodepointCharOffsets(codepoints);
        var clusterSources = new List<TextDomClusterSource>();
        var glyphIndex = 0;
        while (glyphIndex < shapedRun.Glyphs.Length)
        {
            var clusterCharIndex = shapedRun.Clusters[glyphIndex];
            var codepointIndex = GetCodepointIndexFromCharOffset(codepointCharOffsets, clusterCharIndex);
            if (codepointIndex < 0)
            {
                return false;
            }

            var clusterPointX = shapedRun.Points[glyphIndex].X;
            glyphIndex++;
            while (glyphIndex < shapedRun.Glyphs.Length && shapedRun.Clusters[glyphIndex] == clusterCharIndex)
            {
                glyphIndex++;
            }

            var nextClusterCharIndex = glyphIndex < shapedRun.Clusters.Length
                ? shapedRun.Clusters[glyphIndex]
                : text.Length;
            if (nextClusterCharIndex <= clusterCharIndex || nextClusterCharIndex > text.Length)
            {
                return false;
            }

            var nextPointX = glyphIndex < shapedRun.Points.Length
                ? shapedRun.Points[glyphIndex].X
                : shapedRun.Advance;
            clusterSources.Add(new TextDomClusterSource(
                codepointIndex,
                text.Substring(clusterCharIndex, nextClusterCharIndex - clusterCharIndex),
                clusterPointX,
                Math.Max(0f, nextPointX - clusterPointX)));
        }

        sources = MergeTextDomClusterSourcesByGraphemeClusters(text, clusterSources);
        totalAdvance = shapedRun.Advance;
        return sources.Length > 0;
    }

    private static TextDomClusterSource[] MergeTextDomClusterSourcesByGraphemeClusters(
        string text,
        IReadOnlyList<TextDomClusterSource> sources)
    {
        if (sources.Count <= 1)
        {
            return CopyTextDomClusterSources(sources);
        }

        var clusterStarts = SvgTextBoundaryResolver.Default.GetGraphemeClusterStartCharIndexes(text);
        if (clusterStarts.Count <= 1 || clusterStarts.Count == sources.Count)
        {
            return CopyTextDomClusterSources(sources);
        }

        var codepoints = SplitCodepointsReadOnly(text);
        var codepointCharOffsets = CreateCodepointCharOffsets(codepoints);
        var mergedSources = new List<TextDomClusterSource>(clusterStarts.Count);
        var sourceIndex = 0;
        for (var clusterIndex = 0; clusterIndex < clusterStarts.Count; clusterIndex++)
        {
            var clusterStart = clusterStarts[clusterIndex];
            var clusterEnd = clusterIndex + 1 < clusterStarts.Count
                ? clusterStarts[clusterIndex + 1]
                : text.Length;
            var firstCodepointIndex = GetCodepointIndexFromCharOffset(codepointCharOffsets, clusterStart);
            var endCodepointIndex = GetTextPathCodepointBoundaryIndex(codepointCharOffsets, clusterEnd);
            if (firstCodepointIndex < 0 ||
                endCodepointIndex <= firstCodepointIndex ||
                sourceIndex >= sources.Count)
            {
                return CopyTextDomClusterSources(sources);
            }

            var firstSource = sources[sourceIndex];
            if (firstSource.FirstCodepointIndex != firstCodepointIndex)
            {
                return CopyTextDomClusterSources(sources);
            }

            var advance = 0f;
            var nextCodepointIndex = firstCodepointIndex;
            while (sourceIndex < sources.Count &&
                   sources[sourceIndex].FirstCodepointIndex < endCodepointIndex)
            {
                var source = sources[sourceIndex];
                if (source.FirstCodepointIndex != nextCodepointIndex)
                {
                    return CopyTextDomClusterSources(sources);
                }

                advance += source.Advance;
                nextCodepointIndex += CountCodepoints(source.Text);
                sourceIndex++;
            }

            if (nextCodepointIndex != endCodepointIndex)
            {
                return CopyTextDomClusterSources(sources);
            }

            mergedSources.Add(new TextDomClusterSource(
                firstCodepointIndex,
                text.Substring(clusterStart, clusterEnd - clusterStart),
                firstSource.RelativeOffset,
                advance));
        }

        return sourceIndex == sources.Count
            ? mergedSources.ToArray()
            : CopyTextDomClusterSources(sources);
    }

    private static TextDomClusterSource[] CopyTextDomClusterSources(IReadOnlyList<TextDomClusterSource> sources)
    {
        if (sources is TextDomClusterSource[] array)
        {
            return array;
        }

        var copy = new TextDomClusterSource[sources.Count];
        for (var i = 0; i < sources.Count; i++)
        {
            copy[i] = sources[i];
        }

        return copy;
    }

    private static TextDomClusterSource[] CreateFallbackClusterSources(
        SvgTextBase svgTextBase,
        string text,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out float totalAdvance)
    {
        var codepoints = SplitCodepointsReadOnly(text);
        var advances = MeasureNaturalCodepointAdvances(svgTextBase, text, codepoints, viewport, assetLoader);
        var clusterStarts = SvgTextBoundaryResolver.Default.GetGraphemeClusterStartCharIndexes(text);
        var codepointCharOffsets = CreateCodepointCharOffsets(codepoints);
        if (clusterStarts.Count >= codepoints.Count)
        {
            return CreateCodepointFallbackClusterSources(codepoints, advances, out totalAdvance);
        }

        if (clusterStarts.Count > 0)
        {
            var clusterSources = new List<TextDomClusterSource>(clusterStarts.Count);
            totalAdvance = 0f;
            for (var clusterIndex = 0; clusterIndex < clusterStarts.Count; clusterIndex++)
            {
                var clusterStart = clusterStarts[clusterIndex];
                var clusterEnd = clusterIndex + 1 < clusterStarts.Count
                    ? clusterStarts[clusterIndex + 1]
                    : text.Length;
                var firstCodepointIndex = GetCodepointIndexFromCharOffset(codepointCharOffsets, clusterStart);
                var endCodepointIndex = GetTextPathCodepointBoundaryIndex(codepointCharOffsets, clusterEnd);
                if (firstCodepointIndex < 0 ||
                    endCodepointIndex <= firstCodepointIndex ||
                    clusterEnd <= clusterStart ||
                    clusterEnd > text.Length)
                {
                    return CreateCodepointFallbackClusterSources(codepoints, advances, out totalAdvance);
                }

                var clusterAdvance = 0f;
                for (var i = firstCodepointIndex; i < endCodepointIndex && i < advances.Length; i++)
                {
                    clusterAdvance += advances[i];
                }

                clusterSources.Add(new TextDomClusterSource(
                    firstCodepointIndex,
                    text.Substring(clusterStart, clusterEnd - clusterStart),
                    totalAdvance,
                    clusterAdvance));
                totalAdvance += clusterAdvance;
            }

            return clusterSources.ToArray();
        }

        return CreateCodepointFallbackClusterSources(codepoints, advances, out totalAdvance);
    }

    private static TextDomClusterSource[] CreateCodepointFallbackClusterSources(
        IReadOnlyList<string> codepoints,
        IReadOnlyList<float> advances,
        out float totalAdvance)
    {
        var sources = new TextDomClusterSource[codepoints.Count];
        totalAdvance = 0f;
        for (var i = 0; i < codepoints.Count; i++)
        {
            sources[i] = new TextDomClusterSource(i, codepoints[i], totalAdvance, advances[i]);
            totalAdvance += advances[i];
        }

        return sources;
    }

    private static int[] CreateCodepointCharOffsets(IReadOnlyList<string> codepoints)
    {
        var offsets = new int[codepoints.Count + 1];
        var charIndex = 0;
        for (var i = 0; i < codepoints.Count; i++)
        {
            offsets[i] = charIndex;
            charIndex += codepoints[i].Length;
        }

        offsets[codepoints.Count] = charIndex;
        return offsets;
    }

    private static int GetCodepointIndexFromCharOffset(IReadOnlyList<int> codepointCharOffsets, int charOffset)
    {
        for (var i = 0; i < codepointCharOffsets.Count - 1; i++)
        {
            if (codepointCharOffsets[i] == charOffset)
            {
                return i;
            }
        }

        return -1;
    }

    private static SKRect CreateFallbackTextDomClusterBounds(
        SvgTextBase svgTextBase,
        SKPoint point,
        float advance,
        float scaleX,
        SKPoint scalePivot,
        float rotationDegrees,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        string text,
        out SKRect hitExtent)
    {
        var metrics = assetLoader.GetFontMetrics(paint);
        var cellBounds = new SKRect(
            point.X,
            point.Y + metrics.Ascent,
            point.X + advance,
            point.Y + metrics.Descent);
        var bounds = cellBounds;
        if (!IsWhitespaceOnlyText(text) &&
            TryGetRenderedTextLocalBounds(text, paint, assetLoader, out var glyphBounds))
        {
            hitExtent = new SKRect(
                point.X + glyphBounds.Left,
                point.Y + glyphBounds.Top,
                point.X + glyphBounds.Right,
                point.Y + glyphBounds.Bottom);
        }
        else
        {
            hitExtent = cellBounds;
        }

        bounds = ExpandTextBoundsWithAdvanceBox(svgTextBase, bounds, point.X, point.Y, advance, paint, assetLoader);
        bounds = ScaleBoundsX(bounds, scalePivot, scaleX);
        hitExtent = ScaleBoundsX(hitExtent, scalePivot, scaleX);
        hitExtent = RotateBounds(hitExtent, point, rotationDegrees);
        return RotateBounds(bounds, point, rotationDegrees);
    }

    private static bool TryMeasureTextDomClusterBounds(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement placement,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out SKRect bounds,
        out SKRect hitExtent,
        out float advance)
    {
        hitExtent = SKRect.Empty;
        var localPaint = paint.Clone();
        if (SvgFontTextRenderer.TryGetLayout(svgTextBase, text, localPaint, assetLoader, out var svgFontLayout) &&
            svgFontLayout is not null)
        {
            bounds = svgFontLayout.GetBounds(placement.Point.X, placement.Point.Y);
            hitExtent = IsWhitespaceOnlyText(text) || bounds.IsEmpty
                ? GetTextAdvanceBox(svgTextBase, placement.Point.X, placement.Point.Y, svgFontLayout.Advance, localPaint, assetLoader)
                : bounds;
            bounds = ExpandTextBoundsWithHorizontalAdvanceBox(bounds, placement.Point.X, svgFontLayout.Advance);
            bounds = ScaleBoundsX(bounds, GetScalePivot(placement), placement.ScaleX);
            bounds = RotateBounds(bounds, placement.Point, placement.RotationDegrees);
            hitExtent = ScaleBoundsX(hitExtent, GetScalePivot(placement), placement.ScaleX);
            hitExtent = RotateBounds(hitExtent, placement.Point, placement.RotationDegrees);
            advance = svgFontLayout.Advance * placement.ScaleX;
            return true;
        }

        var resolved = ResolveFallbackCodepoint(svgTextBase, text, localPaint, assetLoader);
        if (TryGetRenderedTextLocalBounds(resolved.Text, resolved.Paint, assetLoader, out var glyphBounds))
        {
            bounds = new SKRect(
                placement.Point.X + glyphBounds.Left,
                placement.Point.Y + glyphBounds.Top,
                placement.Point.X + glyphBounds.Right,
                placement.Point.Y + glyphBounds.Bottom);
            hitExtent = IsWhitespaceOnlyText(text)
                ? GetTextAdvanceBox(svgTextBase, placement.Point.X, placement.Point.Y, resolved.Advance, resolved.Paint, assetLoader)
                : bounds;
        }
        else
        {
            var metrics = assetLoader.GetFontMetrics(resolved.Paint);
            bounds = new SKRect(
                placement.Point.X,
                placement.Point.Y + metrics.Ascent,
                placement.Point.X + resolved.Advance,
                placement.Point.Y + metrics.Descent);
            hitExtent = bounds;
        }

        bounds = ExpandTextBoundsWithAdvanceBox(svgTextBase, bounds, placement.Point.X, placement.Point.Y, resolved.Advance, resolved.Paint, assetLoader);
        bounds = ScaleBoundsX(bounds, GetScalePivot(placement), placement.ScaleX);
        bounds = RotateBounds(bounds, placement.Point, placement.RotationDegrees);
        hitExtent = ScaleBoundsX(hitExtent, GetScalePivot(placement), placement.ScaleX);
        hitExtent = RotateBounds(hitExtent, placement.Point, placement.RotationDegrees);
        advance = resolved.Advance * placement.ScaleX;
        return true;
    }
}

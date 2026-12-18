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

    private static bool TryCreateSimpleSpacingPlacedTextRunMetrics(
        SvgTextBase svgTextBase,
        string text,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        SKPaint paint,
        PositionedCodepointPlacement[] placements,
        float originX,
        out TextDomRunClusterMetric[] clusters,
        out float runLength,
        IReadOnlyList<string>? knownCodepoints = null,
        float[]? knownNaturalAdvances = null)
    {
        clusters = Array.Empty<TextDomRunClusterMetric>();
        runLength = 0f;
        if (placements.Length == 0 ||
            HasOwnTextLengthAdjustment(svgTextBase) ||
            IsRightToLeft(svgTextBase) ||
            SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase) != SvgUnicodeBidiMode.Normal ||
            RequiresSyntheticSmallCaps(svgTextBase, text) ||
            !IsSimpleAsciiSequentialCompileText(text))
        {
            return false;
        }

        for (var i = 0; i < placements.Length; i++)
        {
            if (placements[i].RotationDegrees != 0f ||
                placements[i].ScaleX != 1f)
            {
                return false;
            }
        }

        if (TryCreateSvgFontClusterSources(svgTextBase, text, paint, assetLoader, out _, out _))
        {
            return false;
        }

        var codepoints = knownCodepoints ?? SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0 ||
            codepoints.Count != placements.Length ||
            !HasEffectiveSpacingAdjustments(svgTextBase, codepoints))
        {
            return false;
        }

        var advances = knownNaturalAdvances ?? MeasureNaturalCodepointAdvances(svgTextBase, text, codepoints, viewport, assetLoader);
        if (advances.Length != codepoints.Count)
        {
            return false;
        }

        var includeWhitespaceMetrics = PreservesTextDomWhitespace(svgTextBase);
        var runClusters = new TextDomRunClusterMetric[codepoints.Count];
        var maxEndOffset = 0f;
        for (var i = 0; i < codepoints.Count; i++)
        {
            var codepoint = codepoints[i];
            var placement = placements[i];
            var startOffset = placement.Point.X - originX;
            var advance = advances[i];
            var endOffset = startOffset + advance;
            var extent = CreateFallbackTextDomClusterBounds(
                svgTextBase,
                placement.Point,
                advance,
                placement.ScaleX,
                GetScalePivot(placement),
                placement.RotationDegrees,
                paint,
                assetLoader,
                codepoint,
                out var hitExtent);
            var isWhitespace = IsWhitespaceOnlyText(codepoint);
            runClusters[i] = new TextDomRunClusterMetric(
                includeWhitespaceMetrics || !isWhitespace ? codepoint.Length : 0,
                startOffset,
                endOffset,
                placement.Point,
                new SKPoint(placement.Point.X + advance, placement.Point.Y),
                extent,
                placement.RotationDegrees)
            {
                HitExtent = hitExtent
            };

            maxEndOffset = Math.Max(maxEndOffset, endOffset);
        }

        clusters = runClusters;
        runLength = maxEndOffset;
        return true;
    }

    private static bool TryCreateSimpleUnpositionedTextRunMetrics(
        SvgTextBase svgTextBase,
        string text,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        SKPaint paint,
        float anchorX,
        float anchorY,
        SKTextAlign textAlign,
        out TextDomRunClusterMetric[] clusters,
        out float runLength)
    {
        clusters = Array.Empty<TextDomRunClusterMetric>();
        runLength = 0f;
        if (HasOwnTextLengthAdjustment(svgTextBase) ||
            IsVerticalWritingMode(svgTextBase) ||
            IsRightToLeft(svgTextBase) ||
            SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase) != SvgUnicodeBidiMode.Normal ||
            RequiresSyntheticSmallCaps(svgTextBase, text) ||
            !IsSimpleAsciiSequentialCompileText(text))
        {
            return false;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0 ||
            HasEffectiveSpacingAdjustments(svgTextBase, codepoints))
        {
            return false;
        }

        if (TryCreateSvgFontClusterSources(svgTextBase, text, paint, assetLoader, out _, out _))
        {
            return false;
        }

        var advances = MeasureNaturalCodepointAdvances(svgTextBase, text, codepoints, viewport, assetLoader);
        if (advances.Length != codepoints.Count)
        {
            return false;
        }

        var totalAdvance = 0f;
        for (var i = 0; i < advances.Length; i++)
        {
            totalAdvance += advances[i];
        }

        var startX = GetAlignedStartCoordinate(anchorX, totalAdvance, textAlign);
        var runClusters = new TextDomRunClusterMetric[codepoints.Count];
        var relativeOffset = 0f;
        for (var i = 0; i < codepoints.Count; i++)
        {
            var codepoint = codepoints[i];
            var advance = advances[i];
            var point = new SKPoint(startX + relativeOffset, anchorY);
            var extent = CreateFallbackTextDomClusterBounds(
                svgTextBase,
                point,
                advance,
                1f,
                point,
                0f,
                paint,
                assetLoader,
                codepoint,
                out var hitExtent);
            runClusters[i] = new TextDomRunClusterMetric(
                codepoint.Length,
                relativeOffset,
                relativeOffset + advance,
                point,
                new SKPoint(point.X + advance, point.Y),
                extent,
                0f)
            {
                HitExtent = hitExtent
            };
            relativeOffset += advance;
        }

        clusters = runClusters;
        runLength = totalAdvance;
        return true;
    }

    private static bool TryCreateTextPathRunMetrics(
        SvgTextBase svgTextBase,
        string text,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        PositionedCodepointPlacement[] placements,
        out TextDomRunClusterMetric[] clusters,
        out float runLength)
    {
        clusters = Array.Empty<TextDomRunClusterMetric>();
        runLength = 0f;
        if (placements.Length == 0 || IsVerticalWritingMode(svgTextBase))
        {
            return false;
        }

        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, viewport, paint);
        if (!TryCreateClusterSources(svgTextBase, text, viewport, paint, assetLoader, out var sources, out var totalAdvance, out var sourcesUseSvgFont))
        {
            return false;
        }

        var runClusters = new List<TextDomRunClusterMetric>(sources.Length);
        var includeWhitespaceMetrics = PreservesTextDomWhitespace(svgTextBase);
        var originInlineOffset = placements[0].InlineOffset;
        var hasInlineOffsets = !float.IsNaN(originInlineOffset);
        var maxEndOffset = 0f;
        var previousStartOffset = float.NegativeInfinity;
        var previousEndPoint = default(SKPoint);
        for (var i = 0; i < sources.Length; i++)
        {
            var source = sources[i];
            if (source.FirstCodepointIndex < 0 || source.FirstCodepointIndex >= placements.Length)
            {
                return false;
            }

            var placement = placements[source.FirstCodepointIndex];
            var advance = source.Advance * placement.ScaleX;
            var startOffset = hasInlineOffsets && !float.IsNaN(placement.InlineOffset)
                ? placement.InlineOffset - originInlineOffset
                : source.RelativeOffset;
            var rotationRadians = placement.RotationDegrees * (float)Math.PI / 180f;
            var startPoint = placement.Point;
            var orderingOffset = Math.Max(startOffset, source.RelativeOffset);
            if (orderingOffset > previousStartOffset + TextLengthTolerance &&
                runClusters.Count > 0 &&
                Math.Abs(startPoint.X - runClusters[runClusters.Count - 1].StartPoint.X) <= TextLengthTolerance &&
                Math.Abs(startPoint.Y - runClusters[runClusters.Count - 1].StartPoint.Y) <= TextLengthTolerance)
            {
                startPoint = previousEndPoint;
            }

            var adjustedPlacement = placement with { Point = startPoint };
            var endPoint = new SKPoint(
                startPoint.X + ((float)Math.Cos(rotationRadians) * advance),
                startPoint.Y + ((float)Math.Sin(rotationRadians) * advance));
            var extent = SKRect.Empty;
            var hitExtent = SKRect.Empty;
            if (sourcesUseSvgFont)
            {
                _ = TryMeasureTextDomClusterBounds(
                    svgTextBase,
                    source.Text,
                    adjustedPlacement,
                    paint,
                    assetLoader,
                    out extent,
                    out hitExtent,
                    out _);
            }
            else
            {
                extent = CreateFallbackTextDomClusterBounds(
                    svgTextBase,
                    startPoint,
                    source.Advance,
                    placement.ScaleX,
                    GetScalePivot(adjustedPlacement),
                    placement.RotationDegrees,
                    paint,
                    assetLoader,
                    source.Text,
                    out hitExtent);
            }

            var isWhitespace = IsWhitespaceOnlyText(source.Text);
            runClusters.Add(new TextDomRunClusterMetric(
                includeWhitespaceMetrics || !isWhitespace ? source.Text.Length : 0,
                startOffset,
                startOffset + advance,
                startPoint,
                endPoint,
                extent,
                placement.RotationDegrees)
            {
                HitExtent = hitExtent
            });

            maxEndOffset = Math.Max(maxEndOffset, startOffset + advance);
            previousStartOffset = startOffset;
            previousEndPoint = endPoint;
        }

        NormalizeTextPathClusterPoints(runClusters);
        clusters = MergeTextDomRunClustersByGraphemeClusters(text, runClusters);
        runLength = hasInlineOffsets ? maxEndOffset : totalAdvance;
        return true;
    }

    private static TextDomRunClusterMetric[] MergeTextDomRunClustersByGraphemeClusters(
        string text,
        IReadOnlyList<TextDomRunClusterMetric> clusters)
    {
        if (string.IsNullOrEmpty(text) || clusters.Count <= 1)
        {
            return CopyTextDomRunClusters(clusters);
        }

        var clusterStarts = SvgTextBoundaryResolver.Default.GetGraphemeClusterStartCharIndexes(text);
        if (clusterStarts.Count <= 1 || clusterStarts.Count >= clusters.Count)
        {
            return CopyTextDomRunClusters(clusters);
        }

        var mergedClusters = new List<TextDomRunClusterMetric>(clusterStarts.Count);
        var sourceIndex = 0;
        var sourceCharIndex = 0;
        for (var clusterIndex = 0; clusterIndex < clusterStarts.Count; clusterIndex++)
        {
            var clusterStart = clusterStarts[clusterIndex];
            var clusterEnd = clusterIndex + 1 < clusterStarts.Count
                ? clusterStarts[clusterIndex + 1]
                : text.Length;
            if (clusterStart != sourceCharIndex ||
                clusterEnd <= clusterStart ||
                sourceIndex >= clusters.Count)
            {
                return CopyTextDomRunClusters(clusters);
            }

            var first = clusters[sourceIndex];
            var startOffset = first.StartOffset;
            var endOffset = first.EndOffset;
            var startPoint = first.StartPoint;
            var endPoint = first.EndPoint;
            var extent = first.Extent;
            var hitExtent = first.HitExtent;
            while (sourceIndex < clusters.Count && sourceCharIndex < clusterEnd)
            {
                var source = clusters[sourceIndex];
                if (source.CharLength <= 0)
                {
                    return CopyTextDomRunClusters(clusters);
                }

                endOffset = Math.Max(endOffset, source.EndOffset);
                endPoint = source.EndPoint;
                UnionBounds(ref extent, source.Extent);
                UnionBounds(ref hitExtent, source.HitExtent);
                sourceCharIndex += source.CharLength;
                sourceIndex++;
            }

            if (sourceCharIndex != clusterEnd)
            {
                return CopyTextDomRunClusters(clusters);
            }

            mergedClusters.Add(new TextDomRunClusterMetric(
                clusterEnd - clusterStart,
                startOffset,
                endOffset,
                startPoint,
                endPoint,
                extent,
                first.RotationDegrees)
            {
                HitExtent = hitExtent
            });
        }

        return sourceIndex == clusters.Count && sourceCharIndex == text.Length
            ? mergedClusters.ToArray()
            : CopyTextDomRunClusters(clusters);
    }

    private static TextDomRunClusterMetric[] CopyTextDomRunClusters(IReadOnlyList<TextDomRunClusterMetric> clusters)
    {
        if (clusters is TextDomRunClusterMetric[] array)
        {
            return array;
        }

        var copy = new TextDomRunClusterMetric[clusters.Count];
        for (var i = 0; i < clusters.Count; i++)
        {
            copy[i] = clusters[i];
        }

        return copy;
    }

    private static void NormalizeTextPathClusterPoints(List<TextDomRunClusterMetric> runClusters)
    {
        for (var i = 1; i < runClusters.Count; i++)
        {
            var previous = runClusters[i - 1];
            var current = runClusters[i];
            if (Math.Abs(current.StartPoint.X - previous.StartPoint.X) > TextLengthTolerance ||
                Math.Abs(current.StartPoint.Y - previous.StartPoint.Y) > TextLengthTolerance)
            {
                continue;
            }

            var rotationRadians = current.RotationDegrees * (float)Math.PI / 180f;
            var advance = Math.Max(0f, current.EndOffset - current.StartOffset);
            var startPoint = previous.EndPoint;
            var endPoint = new SKPoint(
                startPoint.X + ((float)Math.Cos(rotationRadians) * advance),
                startPoint.Y + ((float)Math.Sin(rotationRadians) * advance));
            var extent = current.Extent.IsEmpty
                ? current.Extent
                : new SKRect(
                    Math.Min(startPoint.X, endPoint.X),
                    current.Extent.Top,
                    Math.Max(startPoint.X, endPoint.X),
                    current.Extent.Bottom);
            var hitExtent = current.HitExtent.IsEmpty
                ? current.HitExtent
                : new SKRect(
                    Math.Min(startPoint.X, endPoint.X),
                    current.HitExtent.Top,
                    Math.Max(startPoint.X, endPoint.X),
                    current.HitExtent.Bottom);
            runClusters[i] = current with
            {
                StartPoint = startPoint,
                EndPoint = endPoint,
                Extent = extent,
                HitExtent = hitExtent
            };
        }
    }

    private static bool PreservesTextDomWhitespace(SvgTextBase svgTextBase)
    {
        return GetInlineSizeWhiteSpaceModel(svgTextBase).PreservesLineEdgeWhitespace;
    }

    private static bool TryCreateUnpositionedTextRunMetrics(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        SKPaint paint,
        float anchorX,
        float anchorY,
        SKTextAlign textAlign,
        IReadOnlyList<TextDomClusterSource> sources,
        float totalAdvance,
        out TextDomRunClusterMetric[] clusters,
        out float runLength)
    {
        clusters = Array.Empty<TextDomRunClusterMetric>();
        runLength = 0f;
        if (sources.Count == 0 || IsVerticalWritingMode(svgTextBase))
        {
            return false;
        }

        var startX = GetAlignedStartCoordinate(anchorX, totalAdvance, textAlign);
        var runClusters = new TextDomRunClusterMetric[sources.Count];
        for (var i = 0; i < sources.Count; i++)
        {
            var source = sources[i];
            var placement = new PositionedCodepointPlacement(
                new SKPoint(startX + source.RelativeOffset, anchorY),
                0f,
                1f,
                startX + source.RelativeOffset);
            if (!TryMeasureTextDomClusterBounds(svgTextBase, source.Text, placement, paint, assetLoader, out var extent, out var hitExtent, out _))
            {
                extent = SKRect.Empty;
                hitExtent = SKRect.Empty;
            }

            runClusters[i] = new TextDomRunClusterMetric(
                source.Text.Length,
                source.RelativeOffset,
                source.RelativeOffset + source.Advance,
                placement.Point,
                new SKPoint(placement.Point.X + source.Advance, placement.Point.Y),
                extent,
                0f)
            {
                HitExtent = hitExtent,
                StartCharIndex = source.FirstCharIndex
            };
        }

        clusters = runClusters;
        runLength = totalAdvance;
        return true;
    }

    private static bool TryCreateSvgFontTextRunMetrics(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        float anchorX,
        float anchorY,
        SKTextAlign textAlign,
        ISvgAssetLoader assetLoader,
        out TextDomRunClusterMetric[] clusters,
        out float runLength)
    {
        clusters = Array.Empty<TextDomRunClusterMetric>();
        runLength = 0f;
        if (IsVerticalWritingMode(svgTextBase) ||
            !SvgFontTextRenderer.TryGetLayout(svgTextBase, text, paint, assetLoader, includeGlyphTexts: true, out var svgFontLayout) ||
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

        var startX = GetAlignedStartCoordinate(anchorX, svgFontLayout.Advance, textAlign);
        var runClusters = new List<TextDomRunClusterMetric>(placements.Count);
        for (var i = 0; i < placements.Count; i++)
        {
            var placement = placements[i];
            var clusterText = placementTexts[i];
            if (clusterText.Length == 0)
            {
                continue;
            }

            var nextRelativeOffset = GetNextSvgFontClusterRelativeOffset(placements, placementTexts, i + 1, svgFontLayout.Advance);
            var advance = Math.Max(0f, nextRelativeOffset - placement.RelativeX);
            var point = new SKPoint(startX + placement.RelativeX, anchorY);
            var bounds = placement.RelativeBounds;
            var glyphExtent = bounds.IsEmpty
                ? SKRect.Empty
                : new SKRect(
                    bounds.Left + startX,
                    bounds.Top + anchorY,
                    bounds.Right + startX,
                    bounds.Bottom + anchorY);
            var hitExtent = IsWhitespaceOnlyText(clusterText) || glyphExtent.IsEmpty
                ? GetTextAdvanceBox(svgTextBase, point.X, point.Y, advance, paint, assetLoader)
                : glyphExtent;
            var extent = glyphExtent;
            extent = ExpandTextBoundsWithAdvanceBox(svgTextBase, extent, point.X, point.Y, advance, paint, assetLoader);

            runClusters.Add(new TextDomRunClusterMetric(
                clusterText.Length,
                placement.RelativeX,
                placement.RelativeX + advance,
                point,
                new SKPoint(point.X + advance, point.Y),
                extent,
                0f)
            {
                HitExtent = hitExtent
            });
        }

        clusters = runClusters.ToArray();
        runLength = svgFontLayout.Advance;
        return true;
    }

    private static bool TryCreateClusterSources(
        SvgTextBase svgTextBase,
        string text,
        SKRect viewport,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out TextDomClusterSource[] sources,
        out float totalAdvance,
        out bool usesSvgFont)
    {
        if (TryCreateSvgFontClusterSources(svgTextBase, text, paint, assetLoader, out sources, out totalAdvance))
        {
            usesSvgFont = true;
            return true;
        }

        if (TryCreateShapedClusterSources(svgTextBase, text, viewport, paint, assetLoader, out sources, out totalAdvance))
        {
            usesSvgFont = false;
            return true;
        }

        sources = CreateFallbackClusterSources(svgTextBase, text, viewport, assetLoader, out totalAdvance);
        usesSvgFont = false;
        return sources.Length > 0;
    }
}

using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal static partial class SvgSceneTextCompiler
{

    private static SvgTextCodepointPlacement[] CreateSharedLayoutPlacements(
        IReadOnlyList<SharedInlineSizeRunPlacement> placements,
        int start,
        int end)
    {
        var result = new SvgTextCodepointPlacement[end - start];
        for (var i = start; i < end; i++)
        {
            result[i - start] = placements[i].LayoutPlacement;
        }

        return result;
    }

    private static float SumSharedNaturalAdvances(
        IReadOnlyList<SharedInlineSizeRunPlacement> placements,
        IReadOnlyList<float> naturalAdvances,
        int start,
        int end)
    {
        var advance = 0f;
        for (var i = start; i < end; i++)
        {
            advance += naturalAdvances[placements[i].SourceCodepointIndex];
        }

        return advance;
    }

    private static bool IsSharedRenderedCodepoint(FlattenedTextCodepoint codepoint)
    {
        return !IsInlineSizeBreakOpportunityWhitespace(codepoint.Codepoint) ||
               PreservesLineEdgeWhitespace(codepoint.StyleSource);
    }

    private static SvgTextResolvedStyle CreateSharedResolvedStyle(
        SvgTextBase styleSource,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(styleSource, geometryBounds, paint);
        var metrics = assetLoader.GetFontMetrics(paint);
        EnsureUsableFontMetrics(ref metrics, paint.TextSize);
        var lineBreakOptions = GetInlineSizeLineBreakOptions(styleSource);
        var spacing = new SvgTextSpacingStyle(
            ResolveSpacingValue(styleSource, styleSource.LetterSpacing, geometryBounds, paint.TextSize),
            ResolveSpacingValue(styleSource, styleSource.WordSpacing, geometryBounds, paint.TextSize),
            TryGetOwnTextLength(styleSource, geometryBounds, IsVerticalWritingMode(styleSource), out var textLength) ? textLength : 0f,
            GetOwnLengthAdjust(styleSource) == SvgTextLengthAdjust.SpacingAndGlyphs,
            GetOwnLengthAdjust(styleSource) == SvgTextLengthAdjust.Spacing);
        return new SvgTextResolvedStyle(
            styleSource,
            new SvgTextFontSelection(
                paint.Typeface?.FamilyName,
                paint.TextSize,
                paint.Typeface?.FontWeight ?? SKFontStyleWeight.Normal,
                paint.Typeface?.FontWidth ?? SKFontStyleWidth.Normal,
                paint.Typeface?.FontSlant ?? SKFontStyleSlant.Upright,
                paint.TextEncoding,
                paint.LcdRenderText,
                paint.SubpixelText,
                paint.Typeface),
            IsRightToLeft(styleSource) ? SvgTextDirection.RightToLeft : SvgTextDirection.LeftToRight,
            SvgTextBidiResolver.ResolveUnicodeBidi(styleSource),
            ToSharedLayoutFlow(GetInlineSizeFlow(styleSource)),
            styleSource.TextAnchor,
            styleSource.TextDecoration,
            new SvgTextLineBreakPolicy(
                GetInlineSizeWhiteSpace(styleSource),
                GetInlineSizeWhiteSpaceModel(styleSource),
                lineBreakOptions.OverflowWrapAnywhere,
                lineBreakOptions.WordBreakBreakAll,
                lineBreakOptions.WordBreakKeepAll,
                lineBreakOptions.LineBreakAnywhere,
                lineBreakOptions.LineBreakLoose,
                lineBreakOptions.StrictLineBreak),
            spacing,
            ResolveInlineSizeLineAdvance(styleSource, geometryBounds, assetLoader, paint, metrics),
            default,
            null,
            styleSource.TextOverflow,
            styleSource.ShapeInside,
            styleSource.ShapeSubtract);
    }

    private static SvgTextLayoutFlow ToSharedLayoutFlow(InlineSizeFlow flow)
    {
        return flow switch
        {
            InlineSizeFlow.HorizontalRightToLeft => SvgTextLayoutFlow.HorizontalRightToLeft,
            InlineSizeFlow.VerticalRightToLeftColumns => SvgTextLayoutFlow.VerticalRightToLeftColumns,
            InlineSizeFlow.VerticalLeftToRightColumns => SvgTextLayoutFlow.VerticalLeftToRightColumns,
            _ => SvgTextLayoutFlow.HorizontalLeftToRight
        };
    }

    private static int[] CreateFlattenedUtf16Starts(IReadOnlyList<FlattenedTextCodepoint> codepoints)
    {
        var starts = new int[codepoints.Count + 1];
        for (var i = 0; i < codepoints.Count; i++)
        {
            starts[i + 1] = starts[i] + codepoints[i].Codepoint.Length;
        }

        return starts;
    }

    private static int[] CreateSharedRenderedUtf16Starts(IReadOnlyList<FlattenedTextCodepoint> codepoints)
    {
        var starts = new int[codepoints.Count + 1];
        var renderedCharIndex = 0;
        for (var i = 0; i < codepoints.Count; i++)
        {
            starts[i] = renderedCharIndex;
            if (IsSharedRenderedCodepoint(codepoints[i]))
            {
                renderedCharIndex += codepoints[i].Codepoint.Length;
            }
        }

        starts[codepoints.Count] = renderedCharIndex;
        return starts;
    }

    private static void AppendSharedDomClusters(
        IReadOnlyList<PositionedCodepointRun> runs,
        SvgTextLayoutLine line,
        float lineStartOffset,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        List<SvgTextDomClusterMetric> domClusters,
        ref int domCharIndex)
    {
        var spanIndex = 0;
        for (var runIndex = 0; runIndex < runs.Count && spanIndex < line.PositionedSpans.Count; runIndex++, spanIndex++)
        {
            var run = runs[runIndex];
            var span = line.PositionedSpans[spanIndex];
            if (!IsVerticalWritingMode(run.StyleSource) &&
                TryCreatePlacedTextRunMetrics(
                    run.StyleSource,
                    run.Text,
                    viewport,
                    assetLoader,
                    run.Placements,
                    line.BaselineOrigin.X,
                    out var runClusters,
                    out _))
            {
                var localCharIndex = 0;
                for (var clusterIndex = 0; clusterIndex < runClusters.Length; clusterIndex++)
                {
                    var cluster = runClusters[clusterIndex];
                    if (cluster.CharLength <= 0)
                    {
                        continue;
                    }

                    domClusters.Add(new SvgTextDomClusterMetric(
                        span.SourceRange.Utf16Range.Start + localCharIndex,
                        cluster.CharLength,
                        lineStartOffset + cluster.StartOffset,
                        lineStartOffset + cluster.EndOffset,
                        cluster.StartPoint,
                        cluster.EndPoint,
                        cluster.Extent,
                        cluster.RotationDegrees)
                    {
                        HitExtent = cluster.HitExtent
                    });
                    localCharIndex += cluster.CharLength;
                }

                domCharIndex = Math.Max(domCharIndex, span.SourceRange.Utf16Range.Start + localCharIndex);

                continue;
            }

            AppendSharedFallbackDomClusters(run, span, lineStartOffset, viewport, assetLoader, domClusters, ref domCharIndex);
        }
    }

    private static void AppendSharedFallbackDomClusters(
        PositionedCodepointRun run,
        SvgTextPositionedSpan span,
        float lineStartOffset,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        List<SvgTextDomClusterMetric> domClusters,
        ref int domCharIndex)
    {
        var codepoints = SplitCodepointsReadOnly(run.Text);
        var inlineDirection = GetInlineAdvanceDirection(run.StyleSource);
        var localOffset = 0f;
        var localCharIndex = 0;
        for (var i = 0; i < codepoints.Count && i < run.Placements.Length; i++)
        {
            var placement = run.Placements[i];
            var advance = MeasureNaturalTextAdvance(run.StyleSource, codepoints[i], viewport, assetLoader) * placement.ScaleX;
            if (i + 1 < run.Placements.Length)
            {
                var next = run.Placements[i + 1].Point;
                var dx = next.X - placement.Point.X;
                var dy = next.Y - placement.Point.Y;
                var distance = (float)Math.Sqrt((dx * dx) + (dy * dy));
                if (distance > TextLengthTolerance)
                {
                    advance = distance;
                }
            }

            if (!IsValidPositiveAdvance(advance))
            {
                advance = 0f;
            }

            var endX = placement.Point.X;
            var endY = placement.Point.Y;
            ApplyInlineAdvance(run.StyleSource, ref endX, ref endY, advance);
            var endPoint = new SKPoint(endX, endY);
            var extent = MeasureCodepointPlacementBounds(
                run.StyleSource,
                codepoints[i],
                new[] { placement },
                viewport,
                assetLoader,
                out _);
            if (extent.IsEmpty && IsVerticalWritingMode(run.StyleSource))
            {
                extent = new SKRect(
                    placement.Point.X - 1f,
                    Math.Min(placement.Point.Y, placement.Point.Y + (advance * inlineDirection)),
                    placement.Point.X + 1f,
                    Math.Max(placement.Point.Y, placement.Point.Y + (advance * inlineDirection)));
            }

            domClusters.Add(new SvgTextDomClusterMetric(
                span.SourceRange.Utf16Range.Start + localCharIndex,
                codepoints[i].Length,
                lineStartOffset + localOffset,
                lineStartOffset + localOffset + advance,
                placement.Point,
                endPoint,
                extent,
                placement.RotationDegrees));
            localCharIndex += codepoints[i].Length;
            domCharIndex = Math.Max(domCharIndex, span.SourceRange.Utf16Range.Start + localCharIndex);
            localOffset += advance;
        }
    }

    private static float GetSharedLineFinalX(IReadOnlyList<PositionedCodepointRun> runs, float fallback)
    {
        if (runs.Count == 0)
        {
            return fallback;
        }

        var run = runs[runs.Count - 1];
        if (run.Placements.Length == 0)
        {
            return fallback;
        }

        var placement = run.Placements[run.Placements.Length - 1];
        MoveToAfterPositionedRun(run.StyleSource, placement.Point, Math.Max(0f, placement.InlineOffset), out var finalX, out _);
        return finalX;
    }

    private static float GetSharedLineFinalY(IReadOnlyList<PositionedCodepointRun> runs, float fallback)
    {
        if (runs.Count == 0)
        {
            return fallback;
        }

        var run = runs[runs.Count - 1];
        if (run.Placements.Length == 0)
        {
            return fallback;
        }

        var placement = run.Placements[run.Placements.Length - 1];
        MoveToAfterPositionedRun(run.StyleSource, placement.Point, Math.Max(0f, placement.InlineOffset), out _, out var finalY);
        return finalY;
    }
}

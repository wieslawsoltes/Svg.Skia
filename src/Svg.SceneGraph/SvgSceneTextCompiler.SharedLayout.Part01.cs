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

    private static bool TryCreateSharedShapedClustersForRange(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<int> charStarts,
        IReadOnlyList<float> naturalAdvances,
        int start,
        int count,
        SvgTextBase styleSource,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        ISvgTextGlyphClusterResolver clusterResolver,
        SharedInlineSizeShapedCluster[] result,
        ref bool hasUsefulCluster)
    {
        if (count <= 0)
        {
            return false;
        }

        var text = CreateFlattenedText(codepoints, start, count);
        if (string.IsNullOrEmpty(text))
        {
            return false;
        }

        var paint = CreateTextMetricsPaint(styleSource, geometryBounds);
        paint.TextAlign = SKTextAlign.Left;
        if (!TryCreateSingleRunShapingPaint(text, paint, assetLoader, out var shapingPaint))
        {
            return false;
        }

        if (!clusterResolver.TryShapeGlyphClusters(text, shapingPaint, IsRightToLeft(styleSource), out _, out var clusters) ||
            clusters.Length == 0)
        {
            return false;
        }

        var localStarts = new int[count + 1];
        for (var i = 0; i < count; i++)
        {
            localStarts[i] = charStarts[start + i] - charStarts[start];
        }

        localStarts[count] = text.Length;
        for (var clusterIndex = 0; clusterIndex < clusters.Length; clusterIndex++)
        {
            var cluster = clusters[clusterIndex];
            if (!TryFindSharedClusterCodepointRange(localStarts, cluster.StartCharIndex, cluster.CharLength, out var localCodepointStart, out var localCodepointCount))
            {
                return false;
            }

            var sourceStart = start + localCodepointStart;
            var shapedCluster = new SharedInlineSizeShapedCluster(sourceStart, localCodepointCount, cluster.Advance);
            for (var i = 0; i < localCodepointCount; i++)
            {
                result[sourceStart + i] = shapedCluster;
            }

            var naturalAdvance = 0f;
            for (var i = 0; i < localCodepointCount; i++)
            {
                naturalAdvance += naturalAdvances[sourceStart + i];
            }

            if (localCodepointCount > 1 || Math.Abs(naturalAdvance - cluster.Advance) > TextLengthTolerance)
            {
                hasUsefulCluster = true;
            }
        }

        return true;
    }

    private static bool TryFindSharedClusterCodepointRange(
        IReadOnlyList<int> localStarts,
        int clusterStart,
        int clusterLength,
        out int codepointStart,
        out int codepointCount)
    {
        codepointStart = -1;
        codepointCount = 0;
        if (clusterLength <= 0)
        {
            return false;
        }

        var clusterEnd = clusterStart + clusterLength;
        for (var i = 0; i + 1 < localStarts.Count; i++)
        {
            if (localStarts[i] == clusterStart)
            {
                codepointStart = i;
            }

            if (codepointStart >= 0 && localStarts[i + 1] == clusterEnd)
            {
                codepointCount = i - codepointStart + 1;
                return codepointCount > 0;
            }
        }

        return false;
    }

    private static bool HasSharedInlinePositionAdjustment(FlattenedTextCodepoint codepoint)
    {
        return codepoint.X.HasValue ||
               codepoint.Y.HasValue ||
               codepoint.Dx != 0f ||
               codepoint.Dy != 0f;
    }

    private static bool TryGetSharedShapedCluster(
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters,
        int sourceIndex,
        out SharedInlineSizeShapedCluster cluster)
    {
        cluster = default;
        if (shapedClusters is null ||
            sourceIndex < 0 ||
            sourceIndex >= shapedClusters.Count ||
            !shapedClusters[sourceIndex].IsValid)
        {
            return false;
        }

        cluster = shapedClusters[sourceIndex];
        return true;
    }

    private static bool IsSharedShapedClusterContinuation(
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters,
        int sourceIndex)
    {
        return TryGetSharedShapedCluster(shapedClusters, sourceIndex, out var cluster) &&
               cluster.StartSourceIndex != sourceIndex;
    }

    private static List<InlineSizeTextSegment> CreateSharedInlineSizeWrapSegments(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters)
    {
        var segments = new List<InlineSizeTextSegment>();
        var segmentRuns = new List<InlineSizeTextRun>();
        float segmentAdvance = 0f;
        bool? segmentIsWhitespace = null;

        void FlushSegment()
        {
            if (segmentRuns.Count == 0 || !segmentIsWhitespace.HasValue)
            {
                return;
            }

            segments.Add(new InlineSizeTextSegment(segmentRuns.ToArray(), segmentAdvance, segmentIsWhitespace.Value, ForcesLineBreak: false));
            segmentRuns.Clear();
            segmentAdvance = 0f;
            segmentIsWhitespace = null;
        }

        void AppendLineBreak()
        {
            FlushSegment();
            segments.Add(new InlineSizeTextSegment(Array.Empty<InlineSizeTextRun>(), 0f, IsWhitespace: true, ForcesLineBreak: true));
        }

        void AppendCodepoint(int codepointIndex, bool isWhitespace, float wrapAdvance)
        {
            if (segmentIsWhitespace.HasValue && segmentIsWhitespace.Value != isWhitespace)
            {
                FlushSegment();
            }

            var codepoint = codepoints[codepointIndex];
            segmentIsWhitespace = isWhitespace;
            segmentRuns.Add(new InlineSizeTextRun(codepoint.StyleSource, codepoint.Codepoint, naturalAdvances[codepointIndex], codepointIndex));
            segmentAdvance += Math.Max(0f, wrapAdvance);
        }

        var codepointTexts = new FlattenedCodepointTextList(codepoints);
        var bidiFormattingDepth = 0;
        string? previousCodepoint = null;
        for (var i = 0; i < codepoints.Count; i++)
        {
            if (IsSharedShapedClusterContinuation(shapedClusters, i))
            {
                continue;
            }

            var codepoint = codepoints[i].Codepoint;
            var styleSource = codepoints[i].StyleSource;
            var nextCodepoint = i + 1 < codepoints.Count ? codepoints[i + 1].Codepoint : null;
            if (codepoint == "\n")
            {
                AppendLineBreak();
                previousCodepoint = null;
                continue;
            }

            if ((codepoints[i].X.HasValue || codepoints[i].Y.HasValue) && segmentRuns.Count > 0)
            {
                AppendLineBreak();
                previousCodepoint = null;
            }

            if (TryGetSharedShapedCluster(shapedClusters, i, out var shapedCluster) &&
                shapedCluster.StartSourceIndex == i &&
                shapedCluster.CodepointCount > 1)
            {
                var clusterIsWhitespace = true;
                for (var clusterOffset = 0; clusterOffset < shapedCluster.CodepointCount; clusterOffset++)
                {
                    if (!IsInlineSizeBreakOpportunityWhitespace(codepoints[i + clusterOffset].Codepoint))
                    {
                        clusterIsWhitespace = false;
                        break;
                    }
                }

                for (var clusterOffset = 0; clusterOffset < shapedCluster.CodepointCount; clusterOffset++)
                {
                    var sourceIndex = i + clusterOffset;
                    AppendCodepoint(
                        sourceIndex,
                        clusterIsWhitespace,
                        clusterOffset == 0 ? shapedCluster.Advance : 0f);
                    bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoints[sourceIndex].Codepoint);
                    previousCodepoint = codepoints[sourceIndex].Codepoint;
                }

                var clusterEndIndex = i + shapedCluster.CodepointCount - 1;
                var codepointAfterCluster = clusterEndIndex + 1 < codepoints.Count ? codepoints[clusterEndIndex + 1].Codepoint : null;
                if (!clusterIsWhitespace &&
                    bidiFormattingDepth == 0 &&
                    !IsInlineSizeNoBreakAdjacentFormatControl(previousCodepoint) &&
                    !IsInlineSizeNoBreakAdjacentFormatControl(codepointAfterCluster) &&
                    IsInlineSizeCharacterBreakOpportunity(codepointTexts, clusterEndIndex, GetInlineSizeLineBreakOptions(styleSource)))
                {
                    FlushSegment();
                }

                i += shapedCluster.CodepointCount - 1;
                continue;
            }

            if (IsInlineSizeInvisibleBreakOpportunity(codepoint, previousCodepoint, nextCodepoint, bidiFormattingDepth > 0))
            {
                FlushSegment();
                previousCodepoint = codepoint;
                continue;
            }

            var codepointIsWhitespace = IsInlineSizeBreakOpportunityWhitespace(
                codepoint,
                previousCodepoint,
                nextCodepoint,
                bidiFormattingDepth > 0);
            var wrapAdvance = codepoints[i].X.HasValue || codepoints[i].Y.HasValue
                ? 0f
                : GetSharedSourceNaturalAdvance(i, naturalAdvances, shapedClusters);
            if (IsSharedShapedClusterContinuation(shapedClusters, i))
            {
                AppendCodepoint(i, codepointIsWhitespace, wrapAdvance);
                bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
                previousCodepoint = codepoint;
                continue;
            }

            if (GetInlineSizeWhiteSpaceModel(styleSource).BreaksAfterEveryPreservedSpace && codepointIsWhitespace)
            {
                AppendCodepoint(i, isWhitespace: true, wrapAdvance);
                FlushSegment();
                bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
                previousCodepoint = codepoint;
                continue;
            }

            if (!codepointIsWhitespace &&
                bidiFormattingDepth == 0 &&
                !IsInlineSizeNoBreakAdjacentFormatControl(previousCodepoint) &&
                !IsInlineSizeNoBreakAdjacentFormatControl(nextCodepoint) &&
                !IsSharedShapedClusterContinuation(shapedClusters, i + 1) &&
                IsInlineSizeCharacterBreakOpportunity(codepointTexts, i, GetInlineSizeLineBreakOptions(styleSource)))
            {
                AppendCodepoint(i, isWhitespace: false, wrapAdvance);
                FlushSegment();
                bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
                previousCodepoint = codepoint;
                continue;
            }

            AppendCodepoint(i, codepointIsWhitespace, wrapAdvance);
            bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
            previousCodepoint = codepoint;
        }

        FlushSegment();
        return segments;
    }

    private static bool TryBuildSharedInlineSizeLine(
        SvgTextBase svgTextBase,
        InlineSizeLogicalLine logicalLine,
        InlineSizeFlow flow,
        bool isVertical,
        InlineSizeTextArea textArea,
        SKRect geometryBounds,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters,
        IReadOnlyList<int> charStarts,
        bool hasRootTextLength,
        float rootLineTextLength,
        out SharedInlineSizeLineBuild builtLine)
    {
        builtLine = null!;
        var logicalSourceIndexes = GetSharedLineSourceIndexes(logicalLine);
        if (logicalSourceIndexes.Length == 0 || logicalLine.Area.InlineSize <= 0f)
        {
            return false;
        }

        var naturalLineAdvance = GetSharedSourceRangeNaturalAdvance(logicalSourceIndexes, 0, logicalSourceIndexes.Length, codepoints, naturalAdvances, shapedClusters, geometryBounds);
        var targetLineAdvance = hasRootTextLength ? rootLineTextLength : naturalLineAdvance;
        var stepAdvances = CreateSharedStepAdvances(logicalSourceIndexes, codepoints, naturalAdvances, shapedClusters, geometryBounds);
        var glyphScales = Enumerable.Repeat(1f, logicalSourceIndexes.Length).ToArray();
        var scaleRunFromStart = new bool[logicalSourceIndexes.Length];
        if (hasRootTextLength)
        {
            ApplySharedTextLengthAdjustment(
                svgTextBase,
                targetLineAdvance,
                logicalSourceIndexes,
                0,
                logicalSourceIndexes.Length,
                codepoints,
                naturalAdvances,
                shapedClusters,
                geometryBounds,
                stepAdvances,
                glyphScales,
                scaleRunFromStart);
        }
        else
        {
            ApplySharedDescendantTextLengthAdjustments(
                logicalSourceIndexes,
                codepoints,
                naturalAdvances,
                shapedClusters,
                geometryBounds,
                viewport,
                stepAdvances,
                glyphScales,
                scaleRunFromStart);
            targetLineAdvance = GetSharedAdjustedLineAdvance(logicalSourceIndexes, naturalAdvances, shapedClusters, stepAdvances, glyphScales);
        }

        var visualSourceIndexes = logicalSourceIndexes;
        var visualStepAdvances = stepAdvances;
        var visualGlyphScales = glyphScales;
        var visualScaleRunFromStart = scaleRunFromStart;
        if (TryCreateSharedVisualLineOrder(
                svgTextBase,
                logicalLine.Runs,
                logicalSourceIndexes,
                stepAdvances,
                glyphScales,
                scaleRunFromStart,
                codepoints,
                naturalAdvances,
                shapedClusters,
                geometryBounds,
                out var reorderedSourceIndexes,
                out var reorderedStepAdvances,
                out var reorderedGlyphScales,
                out var reorderedScaleRunFromStart))
        {
            visualSourceIndexes = reorderedSourceIndexes;
            visualStepAdvances = reorderedStepAdvances;
            visualGlyphScales = reorderedGlyphScales;
            visualScaleRunFromStart = reorderedScaleRunFromStart;
        }

        var renderedAdvance = Math.Max(0f, targetLineAdvance);
        var contentStart = logicalLine.Area.Start;
        var inlineSize = logicalLine.Area.InlineSize;
        var inlineDirection = isVertical ? logicalLine.Area.InlineProgression : 1;
        var blockCoordinate = logicalLine.Area.BlockCoordinate;
        var drawX = isVertical
            ? blockCoordinate
            : IsHorizontalRightToLeftInlineSizeFlow(flow)
                ? contentStart + inlineSize - renderedAdvance
                : contentStart;
        var drawY = isVertical
            ? inlineDirection < 0 ? contentStart + inlineSize : contentStart
            : blockCoordinate;

        var placements = CreateSharedLinePlacements(
            visualSourceIndexes,
            codepoints,
            naturalAdvances,
            visualStepAdvances,
            visualGlyphScales,
            visualScaleRunFromStart,
            drawX,
            drawY);
        if (placements.Length == 0)
        {
            return false;
        }

        var spans = CreateSharedPositionedSpans(
            placements,
            codepoints,
            naturalAdvances,
            charStarts,
            geometryBounds,
            viewport,
            assetLoader,
            new SKPoint(drawX, drawY));
        if (spans.Count == 0)
        {
            return false;
        }

        var compilerRuns = CreateSharedCompilerRuns(placements, codepoints);
        if (compilerRuns.Length == 0)
        {
            return false;
        }

        var lineBounds = SKRect.Empty;
        for (var i = 0; i < compilerRuns.Length; i++)
        {
            var runBounds = MeasureCodepointPlacementBounds(
                compilerRuns[i].StyleSource,
                compilerRuns[i].Text,
                compilerRuns[i].Placements,
                viewport,
                assetLoader,
                out _);
            UnionBounds(ref lineBounds, runBounds);
        }

        var fragments = spans
            .Select(span => new SvgTextLineFragment(
                span.Style,
                span.Text,
                span.SourceRange,
                span.Advance,
                span.Bounds,
                span.Placements,
                isWhitespace: IsWhitespaceOnlyText(span.Text)))
            .ToArray();
        var shapeArea = new SvgTextShapeLineArea(
            logicalLine.LineIndex,
            logicalLine.Area.BlockCoordinate,
            logicalLine.Area.Start,
            logicalLine.Area.InlineSize,
            logicalLine.Area.Fragments?.Select(fragment => new SvgTextShapeInterval(fragment.Start, fragment.End, SvgTextShapeSourceKind.LayoutBox, IsExclusion: false)));
        var layoutLine = new SvgTextLayoutLine(
            logicalLine.LineIndex,
            ToSharedLayoutFlow(flow),
            new SKPoint(drawX, drawY),
            logicalLine.Area.Start,
            logicalLine.Area.InlineSize,
            renderedAdvance,
            lineBounds,
            textArea.IsShapeInside ? shapeArea : null,
            fragments,
            visualFragments: fragments,
            positionedSpans: spans,
            inlineProgression: inlineDirection);

        builtLine = new SharedInlineSizeLineBuild(layoutLine, compilerRuns, renderedAdvance, lineBounds);
        return true;
    }

    private static float[] CreateSharedRootTextLengthLineTargets(
        IReadOnlyList<InlineSizeLogicalLine> logicalLines,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<SharedInlineSizeShapedCluster>? shapedClusters,
        SKRect geometryBounds,
        float rootTextLength)
    {
        var targets = new float[logicalLines.Count];
        if (logicalLines.Count == 0 || rootTextLength <= 0f)
        {
            return targets;
        }

        var naturalLineAdvances = new float[logicalLines.Count];
        var totalNaturalAdvance = 0f;
        for (var i = 0; i < logicalLines.Count; i++)
        {
            var indexes = GetSharedLineSourceIndexes(logicalLines[i]);
            var naturalAdvance = indexes.Length == 0
                ? 0f
                : GetSharedSourceRangeNaturalAdvance(indexes, 0, indexes.Length, codepoints, naturalAdvances, shapedClusters, geometryBounds);
            naturalLineAdvances[i] = Math.Max(0f, naturalAdvance);
            totalNaturalAdvance += naturalLineAdvances[i];
        }

        if (totalNaturalAdvance <= TextLengthTolerance)
        {
            var equalTarget = rootTextLength / logicalLines.Count;
            for (var i = 0; i < targets.Length; i++)
            {
                targets[i] = equalTarget;
            }

            return targets;
        }

        var assigned = 0f;
        var lastNonEmptyLine = -1;
        for (var i = 0; i < targets.Length; i++)
        {
            if (naturalLineAdvances[i] <= 0f)
            {
                targets[i] = 0f;
                continue;
            }

            lastNonEmptyLine = i;
            targets[i] = rootTextLength * naturalLineAdvances[i] / totalNaturalAdvance;
            assigned += targets[i];
        }

        if (lastNonEmptyLine >= 0)
        {
            targets[lastNonEmptyLine] += rootTextLength - assigned;
        }

        return targets;
    }

    private static int[] GetSharedLineSourceIndexes(InlineSizeLogicalLine logicalLine)
    {
        return GetSharedLineSourceIndexes(logicalLine.Runs);
    }

    private static int[] GetSharedLineSourceIndexes(IReadOnlyList<InlineSizeTextRun> runs)
    {
        var indexes = new List<int>(runs.Count);
        for (var i = 0; i < runs.Count; i++)
        {
            var sourceIndex = runs[i].SourceCodepointIndex;
            if (sourceIndex >= 0)
            {
                indexes.Add(sourceIndex);
            }
        }

        return indexes.ToArray();
    }
}

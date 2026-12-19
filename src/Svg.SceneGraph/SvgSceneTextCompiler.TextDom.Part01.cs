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

    private static SvgTextContentMetrics CreateSingleRunTextContentMetrics(
        IReadOnlyList<TextDomRunClusterMetric> runClusters,
        float runLength)
    {
        var clusterCount = 0;
        var extraHitCellCount = 0;
        for (var i = 0; i < runClusters.Count; i++)
        {
            if (runClusters[i].CharLength <= 0)
            {
                if (!runClusters[i].HitExtent.IsEmpty)
                {
                    extraHitCellCount++;
                }

                continue;
            }

            clusterCount++;
        }

        if (clusterCount == 0)
        {
            var hitCells = extraHitCellCount == 0
                ? null
                : CreateSingleRunExtraHitCells(runClusters, extraHitCellCount);
            return new SvgTextContentMetrics(
                Array.Empty<TextDomClusterMetric>(),
                0,
                Math.Max(0f, runLength),
                hitCells);
        }

        var clusters = new TextDomClusterMetric[clusterCount];
        var extraHitCells = extraHitCellCount == 0 ? null : new TextDomHitCell[extraHitCellCount];
        var numberOfChars = 0;
        var clusterIndex = 0;
        var extraHitCellIndex = 0;
        var hasExplicitStartCharIndex = false;
        for (var i = 0; i < runClusters.Count; i++)
        {
            var runCluster = runClusters[i];
            if (runCluster.CharLength <= 0)
            {
                if (!runCluster.HitExtent.IsEmpty && extraHitCells is not null)
                {
                    extraHitCells[extraHitCellIndex++] = new TextDomHitCell(runCluster.HitExtent);
                }

                continue;
            }

            var startCharIndex = numberOfChars;
            if (runCluster.StartCharIndex is { } explicitStartCharIndex)
            {
                startCharIndex = explicitStartCharIndex;
                hasExplicitStartCharIndex = true;
            }

            clusters[clusterIndex++] = new TextDomClusterMetric(
                startCharIndex,
                runCluster.CharLength,
                runCluster.StartOffset,
                runCluster.EndOffset,
                runCluster.StartPoint,
                runCluster.EndPoint,
                runCluster.Extent,
                runCluster.RotationDegrees)
            {
                HitExtent = runCluster.HitExtent
            };
            numberOfChars = runCluster.StartCharIndex is { }
                ? Math.Max(numberOfChars, startCharIndex + runCluster.CharLength)
                : numberOfChars + runCluster.CharLength;
        }

        if (hasExplicitStartCharIndex && clusters.Length > 1)
        {
            Array.Sort(clusters, static (left, right) => left.StartCharIndex.CompareTo(right.StartCharIndex));
        }

        return new SvgTextContentMetrics(
            clusters,
            numberOfChars,
            Math.Max(0f, runLength),
            extraHitCells);
    }

    private static TextDomHitCell[] CreateSingleRunExtraHitCells(
        IReadOnlyList<TextDomRunClusterMetric> runClusters,
        int extraHitCellCount)
    {
        var extraHitCells = new TextDomHitCell[extraHitCellCount];
        var extraHitCellIndex = 0;
        for (var i = 0; i < runClusters.Count; i++)
        {
            var runCluster = runClusters[i];
            if (runCluster.CharLength <= 0 && !runCluster.HitExtent.IsEmpty)
            {
                extraHitCells[extraHitCellIndex++] = new TextDomHitCell(runCluster.HitExtent);
            }
        }

        return extraHitCells;
    }

    internal readonly record struct TextDomClusterMetric(
        int StartCharIndex,
        int CharLength,
        float StartOffset,
        float EndOffset,
        SKPoint StartPoint,
        SKPoint EndPoint,
        SKRect Extent,
        float RotationDegrees)
    {
        public SKRect HitExtent { get; init; } = Extent;
    }

    private readonly record struct TextDomRunClusterMetric(
        int CharLength,
        float StartOffset,
        float EndOffset,
        SKPoint StartPoint,
        SKPoint EndPoint,
        SKRect Extent,
        float RotationDegrees)
    {
        public SKRect HitExtent { get; init; } = Extent;

        public int? StartCharIndex { get; init; }
    }

    internal readonly record struct TextDomHitCell(SKRect Extent);

    private readonly record struct TextDomClusterSource(
        int FirstCodepointIndex,
        string Text,
        float RelativeOffset,
        float Advance)
    {
        public int? FirstCharIndex { get; init; }
    }

    private readonly record struct SequentialTextContentRun(
        SvgTextBase StyleSource,
        string Text,
        float[]? Rotations);

    internal static bool TryCreateTextContentMetrics(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SvgTextContentMetrics metrics)
    {
        metrics = SvgTextContentMetrics.Empty;
        if (TryCreateSharedInlineSizeTextContentMetrics(svgTextBase, viewport, assetLoader, out metrics))
        {
            return true;
        }

        if (TryCreateWrappedInlineSizeTextLengthTextContentMetrics(svgTextBase, viewport, assetLoader, out metrics))
        {
            return true;
        }

        if (TryCreateFlattenedTextLengthTextContentMetrics(svgTextBase, viewport, assetLoader, out metrics))
        {
            return true;
        }

        if (TryCreateInlineSizeTextPathTextContentMetrics(svgTextBase, viewport, assetLoader, out metrics))
        {
            return true;
        }

        if (TryCreateInlineSizeTextContentMetrics(svgTextBase, viewport, assetLoader, out metrics))
        {
            return true;
        }

        if (TryCreateBidiSequentialTextContentMetrics(svgTextBase, viewport, assetLoader, out metrics))
        {
            return true;
        }

        if (TryCreateSequentialTextContentMetrics(svgTextBase, viewport, assetLoader, out metrics))
        {
            return true;
        }

        var builder = new SvgTextContentMetricsBuilder();
        var xs = new List<float>();
        var ys = new List<float>();
        GetPositionsX(svgTextBase, viewport, assetLoader, xs);
        GetPositionsY(svgTextBase, viewport, assetLoader, ys);
        var currentX = xs.Count >= 1 ? xs[0] : 0f;
        var currentY = ys.Count >= 1 ? ys[0] : 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        currentX += baselineShift.X;
        currentY += baselineShift.Y;
        ApplyInitialChildContainerOffsets(svgTextBase, viewport, assetLoader, ref currentX, ref currentY);
        if (!TryCollectTextContentMetricsBase(
                svgTextBase,
                ref currentX,
                ref currentY,
                viewport,
                assetLoader,
                inheritedRotationState: null,
                inheritedAbsolutePositionState: null,
                trimLeadingWhitespaceAtStart: true,
                builder))
        {
            return false;
        }

        metrics = builder.Build();
        return true;
    }

    private static bool TryCreateInlineSizeTextContentMetrics(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SvgTextContentMetrics metrics)
    {
        metrics = SvgTextContentMetrics.Empty;
        if (!HasInlineSizeLayout(svgTextBase) ||
            ResolveTextOverflowMarker(svgTextBase) is not null)
        {
            return false;
        }

        var preservePreLineBreaks = HasInlineSizeLayout(svgTextBase) && PreservesInlineLineBreaksInTextSubtree(svgTextBase);
        if (!TryCollectSequentialTextRuns(
                svgTextBase,
                requireAnchorContent: false,
                IsTextReferenceRenderingEnabled(assetLoader),
                trimLeadingWhitespaceAtStart: true,
                out var runs,
                preservePreLineBreaks))
        {
            return false;
        }

        if (HasInlineSizeTextContentMetricBarriers(svgTextBase, runs))
        {
            return false;
        }

        var xs = new List<float>();
        var ys = new List<float>();
        GetPositionsX(svgTextBase, viewport, assetLoader, xs);
        GetPositionsY(svgTextBase, viewport, assetLoader, ys);
        var currentX = xs.Count >= 1 ? xs[0] : 0f;
        var currentY = ys.Count >= 1 ? ys[0] : 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        currentX += baselineShift.X;
        currentY += baselineShift.Y;

        var geometryBounds = EstimateGeometryBounds(svgTextBase, viewport, assetLoader);
        if (geometryBounds.IsEmpty)
        {
            geometryBounds = viewport;
        }

        if (!TryCreateInlineSizeTextOverflowLayout(svgTextBase, runs, currentX, currentY, viewport, geometryBounds, assetLoader, out var layout) ||
            layout is null)
        {
            return false;
        }

        var builder = new SvgTextContentMetricsBuilder();
        var lineStartCharIndex = 0;
        var lineStartOffset = 0f;
        for (var lineIndex = 0; lineIndex < layout.Lines.Count; lineIndex++)
        {
            var line = layout.Lines[lineIndex];
            if (UsesVisualInlineSizeTextRunOrder(line))
            {
                var runStartOffset = 0f;
                var visualDrawX = line.StartX;
                var visualDrawY = line.BaselineY;
                var cursorX = line.PlaceVisualRunsRightToLeft ? GetInlineSizeVisualRunCursorX(line) : line.StartX;
                for (var runIndex = 0; runIndex < line.VisualRuns.Count; runIndex++)
                {
                    var run = line.VisualRuns[runIndex];
                    if (run.SourceCodepointIndex < 0)
                    {
                        return false;
                    }

                    if (!TryCreateTextRunMetrics(
                            run.StyleSource,
                            run.Text,
                            line.PlaceVisualRunsRightToLeft ? TakeInlineSizeVisualRunX(line, run, ref cursorX) : visualDrawX,
                            visualDrawY,
                            viewport,
                            assetLoader,
                            rotations: null,
                            forceLeftAlign: true,
                            out var clusters,
                            out var runLength))
                    {
                        return false;
                    }

                    builder.AppendRunAtCharacterIndex(
                        lineStartCharIndex + run.SourceCodepointIndex,
                        line.ShouldClip ? ClipTextDomRunClusters(clusters, line.ClipRect) : clusters,
                        lineStartOffset + runStartOffset,
                        runLength);
                    if (!line.PlaceVisualRunsRightToLeft)
                    {
                        ApplyInlineAdvance(run.StyleSource, ref visualDrawX, ref visualDrawY, runLength);
                    }

                    runStartOffset += runLength;
                }

                lineStartCharIndex += GetInlineSizeRunTextLength(line.Runs);
                lineStartOffset += line.LogicalAdvance;
                continue;
            }

            var drawX = line.StartX;
            var drawY = line.BaselineY;
            for (var runIndex = 0; runIndex < line.Runs.Count; runIndex++)
            {
                var run = line.Runs[runIndex];
                if (!TryCreateTextRunMetrics(
                        run.StyleSource,
                        run.Text,
                        drawX,
                        drawY,
                        viewport,
                        assetLoader,
                        rotations: null,
                        forceLeftAlign: true,
                        out var clusters,
                        out var runLength))
                {
                    return false;
                }

                builder.AppendRun(line.ShouldClip ? ClipTextDomRunClusters(clusters, line.ClipRect) : clusters, runLength);
                ApplyInlineAdvance(run.StyleSource, ref drawX, ref drawY, runLength);
            }

            lineStartCharIndex += GetInlineSizeRunTextLength(line.Runs);
            lineStartOffset += line.LogicalAdvance;
        }

        metrics = builder.Build();
        return metrics.NumberOfChars > 0;
    }

    private static int GetInlineSizeRunTextLength(IReadOnlyList<InlineSizeTextRun> runs)
    {
        var length = 0;
        for (var i = 0; i < runs.Count; i++)
        {
            length += runs[i].Text.Length;
        }

        return length;
    }

    private static bool UsesVisualInlineSizeTextRunOrder(InlineSizeTextLine line)
    {
        if (line.PlaceVisualRunsRightToLeft)
        {
            return true;
        }

        if (line.VisualRuns.Count != line.Runs.Count)
        {
            return true;
        }

        for (var i = 0; i < line.Runs.Count; i++)
        {
            if (!ReferenceEquals(line.Runs[i].StyleSource, line.VisualRuns[i].StyleSource) ||
                !string.Equals(line.Runs[i].Text, line.VisualRuns[i].Text, StringComparison.Ordinal))
            {
                return true;
            }
        }

        return false;
    }

    private static bool TryCreateWrappedInlineSizeTextLengthTextContentMetrics(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SvgTextContentMetrics metrics)
    {
        metrics = SvgTextContentMetrics.Empty;
        var xs = new List<float>();
        var ys = new List<float>();
        GetPositionsX(svgTextBase, viewport, assetLoader, xs);
        GetPositionsY(svgTextBase, viewport, assetLoader, ys);
        var currentX = xs.Count >= 1 ? xs[0] : 0f;
        var currentY = ys.Count >= 1 ? ys[0] : 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        currentX += baselineShift.X;
        currentY += baselineShift.Y;

        if (!TryCreateWrappedInlineSizeTextLengthLayout(
                svgTextBase,
                currentX,
                currentY,
                viewport,
                viewport,
                assetLoader,
                trimLeadingWhitespaceAtStart: true,
                out var layout) ||
            layout is null)
        {
            return false;
        }

        var builder = new SvgTextContentMetricsBuilder();
        for (var lineIndex = 0; lineIndex < layout.Lines.Count; lineIndex++)
        {
            var line = layout.Lines[lineIndex];
            var clusters = new List<TextDomRunClusterMetric>();
            for (var runIndex = 0; runIndex < line.Runs.Length; runIndex++)
            {
                var run = line.Runs[runIndex];
                if (!TryCreatePlacedTextRunMetrics(
                        run.StyleSource,
                        run.Text,
                        viewport,
                        assetLoader,
                        run.Placements,
                        line.StartX,
                        out var runClusters,
                        out _))
                {
                    return false;
                }

                clusters.AddRange(runClusters);
            }

            builder.AppendRun(clusters, line.Advance);
        }

        metrics = builder.Build();
        return metrics.NumberOfChars > 0;
    }

    private static bool TryCreateFlattenedTextLengthTextContentMetrics(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SvgTextContentMetrics metrics)
    {
        metrics = SvgTextContentMetrics.Empty;
        var xs = new List<float>();
        var ys = new List<float>();
        GetPositionsX(svgTextBase, viewport, assetLoader, xs);
        GetPositionsY(svgTextBase, viewport, assetLoader, ys);
        var currentX = xs.Count >= 1 ? xs[0] : 0f;
        var currentY = ys.Count >= 1 ? ys[0] : 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        currentX += baselineShift.X;
        currentY += baselineShift.Y;

        if (!TryCreateFlattenedTextLengthRuns(
                svgTextBase,
                currentX,
                currentY,
                viewport,
                viewport,
                assetLoader,
                trimLeadingWhitespaceAtStart: true,
                out var runs,
                out var totalAdvance,
                out _) ||
            runs.Length == 0)
        {
            return false;
        }

        var globalOriginX = runs[0].Placements[0].Point.X;
        var clusters = new List<TextDomRunClusterMetric>();
        for (var i = 0; i < runs.Length; i++)
        {
            var run = runs[i];
            if (!TryCreatePlacedTextRunMetrics(
                    run.StyleSource,
                    run.Text,
                    viewport,
                    assetLoader,
                    run.Placements,
                    globalOriginX,
                    out var runClusters,
                    out _))
            {
                return false;
            }

            clusters.AddRange(runClusters);
        }

        if (clusters.Count == 0)
        {
            return false;
        }

        metrics = CreateSingleRunTextContentMetrics(clusters, totalAdvance);
        return metrics.NumberOfChars > 0;
    }

    private static bool TryCreateInlineSizeTextPathTextContentMetrics(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SvgTextContentMetrics metrics)
    {
        metrics = SvgTextContentMetrics.Empty;
        var currentX = svgTextBase.X.Count >= 1
            ? ResolveTextUnitValue(svgTextBase.X[0], UnitRenderingType.HorizontalOffset, svgTextBase, viewport, assetLoader)
            : 0f;
        var currentY = svgTextBase.Y.Count >= 1
            ? ResolveTextUnitValue(svgTextBase.Y[0], UnitRenderingType.VerticalOffset, svgTextBase, viewport, assetLoader)
            : 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        currentX += baselineShift.X;
        currentY += baselineShift.Y;

        if (TryCreateInlineSizeTextPathFlowTextContentMetrics(svgTextBase, currentX, currentY, viewport, assetLoader, out metrics))
        {
            return true;
        }

        if (!TryCreateInlineSizeTextPathFragment(svgTextBase, currentX, currentY, viewport, viewport, assetLoader, out var fragment))
        {
            return false;
        }

        if (fragment.TextPath.Method == SvgTextPathMethod.Stretch)
        {
            return false;
        }

        if (!TryCreateTextPathRunPlacements(
                fragment.Runs,
                fragment.PathSamples,
                fragment.IsClosedLoop,
                fragment.PathOffset,
                fragment.VerticalOffset,
                viewport,
                fragment.GeometryBounds,
                assetLoader,
                out var positionedRuns,
                out _,
                out _))
        {
            return false;
        }

        var builder = new SvgTextContentMetricsBuilder();
        for (var i = 0; i < positionedRuns.Count; i++)
        {
            var run = positionedRuns[i];
            if (!TryCreateTextPathRunMetrics(run.StyleSource, run.Text, viewport, assetLoader, run.Placements, out var clusters, out var runLength))
            {
                return false;
            }

            builder.AppendRun(clusters, runLength);
        }

        metrics = builder.Build();
        return metrics.NumberOfChars > 0;
    }
}

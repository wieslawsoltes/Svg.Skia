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

    private static bool TryCreateInlineSizeTextPathFlowTextContentMetrics(
        SvgTextBase svgTextBase,
        float currentX,
        float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SvgTextContentMetrics metrics)
    {
        metrics = SvgTextContentMetrics.Empty;
        if (!TryCreateInlineSizeTextPathFlowLayout(svgTextBase, currentX, currentY, viewport, viewport, assetLoader, out var layout) ||
            layout is null)
        {
            return false;
        }

        var builder = new SvgTextContentMetricsBuilder();
        for (var lineIndex = 0; lineIndex < layout.Lines.Count; lineIndex++)
        {
            var line = layout.Lines[lineIndex];
            var drawX = line.StartX;
            var drawY = line.BaselineY;
            for (var runIndex = 0; runIndex < line.RunIndexes.Length; runIndex++)
            {
                var run = layout.Runs[line.RunIndexes[runIndex]];
                if (run.Kind == InlineSizeTextPathFlowRunKind.Text)
                {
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

                    builder.AppendRun(clusters, run.Advance);
                    drawX += run.Advance;
                    continue;
                }

                if (run.TextPath is null ||
                    run.TextPath.Method == SvgTextPathMethod.Stretch ||
                    run.TextPathRuns is null ||
                    run.PathSamples is null ||
                    !TryResolveInlineSizeTextPathFlowOffsets(run, drawX, drawY, viewport, assetLoader, out var hOffset, out var verticalOffset) ||
                    !TryCreateTextPathRunPlacements(
                        run.TextPathRuns,
                        run.PathSamples,
                        run.IsClosedLoop,
                        hOffset,
                        verticalOffset,
                        viewport,
                        run.GeometryBounds,
                        assetLoader,
                        out var positionedRuns,
                        out _,
                        out _,
                        run.SpecifiedLengthOverride))
                {
                    return false;
                }

                for (var positionedRunIndex = 0; positionedRunIndex < positionedRuns.Count; positionedRunIndex++)
                {
                    var positionedRun = positionedRuns[positionedRunIndex];
                    if (!TryCreateTextPathRunMetrics(positionedRun.StyleSource, positionedRun.Text, viewport, assetLoader, positionedRun.Placements, out var clusters, out var runLength))
                    {
                        return false;
                    }

                    builder.AppendRun(clusters, runLength);
                }

                drawX += run.Advance;
            }
        }

        metrics = builder.Build();
        return metrics.NumberOfChars > 0;
    }

    private static bool HasInlineSizeTextContentMetricBarriers(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs)
    {
        return HasSequentialTextRunBarriers(svgTextBase) ||
               ContainsInlineSizeTextContentMetricBarrier(svgTextBase, HasExplicitLineBreakRun(runs));
    }

    private static bool ContainsInlineSizeTextContentMetricBarrier(SvgTextBase svgTextBase, bool canIgnoreOwnTextLength)
    {
        using var processingScope = SvgProcessingLimits.Enter("text metrics traversal");
        if (HasOwnTextLengthAdjustment(svgTextBase) && !canIgnoreOwnTextLength)
        {
            return true;
        }

        foreach (var node in GetContentNodes(svgTextBase))
        {
            if (node is SvgTextBase childTextBase &&
                CanRenderTextSubtree(childTextBase) &&
                ContainsInlineSizeTextContentMetricBarrier(childTextBase, canIgnoreOwnTextLength: false))
            {
                return true;
            }
        }

        return false;
    }

    private static TextDomRunClusterMetric[] ClipTextDomRunClusters(
        TextDomRunClusterMetric[] clusters,
        SKRect clipRect)
    {
        if (clusters.Length == 0 || clipRect.IsEmpty)
        {
            return clusters;
        }

        var clipped = new TextDomRunClusterMetric[clusters.Length];
        for (var i = 0; i < clusters.Length; i++)
        {
            var cluster = clusters[i];
            var extent = cluster.Extent;
            var hitExtent = cluster.HitExtent;
            if (!extent.IsEmpty &&
                TryIntersectRect(extent, clipRect, out var clippedExtent))
            {
                extent = clippedExtent;
            }
            else if (!extent.IsEmpty)
            {
                extent = SKRect.Empty;
            }

            if (!hitExtent.IsEmpty &&
                TryIntersectRect(hitExtent, clipRect, out var clippedHitExtent))
            {
                hitExtent = clippedHitExtent;
            }
            else if (!hitExtent.IsEmpty)
            {
                hitExtent = SKRect.Empty;
            }

            clipped[i] = new TextDomRunClusterMetric(
                cluster.CharLength,
                cluster.StartOffset,
                cluster.EndOffset,
                cluster.StartPoint,
                cluster.EndPoint,
                extent,
                cluster.RotationDegrees)
            {
                HitExtent = hitExtent
            };
        }

        return clipped;
    }

    private static bool TryCreateSequentialTextContentMetrics(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SvgTextContentMetrics metrics)
    {
        metrics = SvgTextContentMetrics.Empty;
        if (HasSequentialTextRunBarriers(svgTextBase) ||
            !TryCollectSequentialTextContentRuns(svgTextBase, trimLeadingWhitespaceAtStart: true, out var runs))
        {
            return false;
        }

        var plainRuns = new List<SequentialTextRun>(runs.Count);
        for (var i = 0; i < runs.Count; i++)
        {
            plainRuns.Add(new SequentialTextRun(runs[i].StyleSource, runs[i].Text));
        }

        var currentX = 0f;
        var currentY = 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        currentX += baselineShift.X;
        currentY += baselineShift.Y;
        ApplyInitialChildContainerOffsets(svgTextBase, viewport, assetLoader, ref currentX, ref currentY);

        var totalAdvance = MeasureSequentialTextRuns(plainRuns, viewport, assetLoader);
        var isVertical = IsVerticalWritingMode(svgTextBase);
        if (isVertical && svgTextBase.X.Count > 0)
        {
            currentX -= baselineShift.X;
        }

        var textAlign = GetTextAnchorAlign(svgTextBase, viewport);
        var inlineOrigin = isVertical
            ? GetVerticalInlineStartCoordinate(svgTextBase, currentY, totalAdvance, textAlign)
            : GetAlignedStartCoordinate(currentX, totalAdvance, textAlign);
        var drawX = isVertical ? currentX : inlineOrigin;
        var drawY = isVertical ? inlineOrigin : currentY;
        SvgTextContentMetricsBuilder? builder = null;
        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            if (!TryCreateTextRunMetrics(
                    run.StyleSource,
                    run.Text,
                    drawX,
                    drawY,
                    viewport,
                    assetLoader,
                    run.Rotations,
                    forceLeftAlign: true,
                    out var clusters,
                    out var runLength))
            {
                return false;
            }

            if (runs.Count == 1)
            {
                metrics = CreateSingleRunTextContentMetrics(clusters, runLength);
                return true;
            }

            builder ??= new SvgTextContentMetricsBuilder();
            builder.AppendRun(clusters, runLength);
            ApplyInlineAdvance(run.StyleSource, ref drawX, ref drawY, runLength);
        }

        metrics = builder?.Build() ?? SvgTextContentMetrics.Empty;
        return true;
    }

    private static bool TryCreateBidiSequentialTextContentMetrics(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SvgTextContentMetrics metrics)
    {
        metrics = SvgTextContentMetrics.Empty;
        if (HasSequentialTextRunBarriers(svgTextBase) ||
            !TryCollectSequentialTextContentRuns(svgTextBase, trimLeadingWhitespaceAtStart: true, out var runs) ||
            runs.Count != 1 ||
            runs[0].Rotations is { Length: > 0 })
        {
            return false;
        }

        var run = runs[0];
        var paint = new SKPaint();
        PaintingService.SetPaintText(run.StyleSource, viewport, paint);
        if (!TryCreateBidiClusterSources(run.StyleSource, run.Text, viewport, paint, assetLoader, out var sources, out var totalAdvance))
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
        ApplyInitialChildContainerOffsets(svgTextBase, viewport, assetLoader, ref currentX, ref currentY);

        var isVertical = IsVerticalWritingMode(svgTextBase);
        if (isVertical && svgTextBase.X.Count > 0)
        {
            currentX -= baselineShift.X;
        }

        var textAlign = GetTextAnchorAlign(svgTextBase, viewport);
        var inlineOrigin = isVertical
            ? GetVerticalInlineStartCoordinate(svgTextBase, currentY, totalAdvance, textAlign)
            : GetAlignedStartCoordinate(currentX, totalAdvance, textAlign);
        var drawX = isVertical ? currentX : inlineOrigin;
        var drawY = isVertical ? inlineOrigin : currentY;
        if (!TryCreateUnpositionedTextRunMetrics(
                run.StyleSource,
                viewport,
                assetLoader,
                paint,
                drawX,
                drawY,
                GetLogicalStartTextAlign(svgTextBase),
                sources,
                totalAdvance,
                out var clusters,
                out var runLength))
        {
            return false;
        }

        metrics = CreateSingleRunTextContentMetrics(clusters, runLength);
        return metrics.NumberOfChars > 0;
    }

    private static bool TryCollectSequentialTextContentRuns(
        SvgTextBase svgTextBase,
        bool trimLeadingWhitespaceAtStart,
        out List<SequentialTextContentRun> runs)
    {
        using var processingScope = SvgProcessingLimits.Enter("text metrics traversal");
        runs = new List<SequentialTextContentRun>();
        var trimLeadingWhitespace = trimLeadingWhitespaceAtStart;
        var previousEndedWithSpace = false;
        var rotationState = ResolveRotationState(svgTextBase, null);
        if (!TryCollectSequentialTextContentRuns(
                GetContentNodeList(svgTextBase),
                svgTextBase,
                runs,
                ref trimLeadingWhitespace,
                ref previousEndedWithSpace,
                rotationState))
        {
            return false;
        }

        return runs.Count > 0;
    }

    private static bool TryCollectSequentialTextContentRuns(
        IEnumerable<ISvgNode> contentNodes,
        SvgTextBase styleSource,
        List<SequentialTextContentRun> runs,
        ref bool trimLeadingWhitespace,
        ref bool previousEndedWithSpace,
        RotationState? rotationState)
    {
        using var processingScope = SvgProcessingLimits.Enter("text metrics traversal");
        var contentNodeList = ToContentNodeList(contentNodes);
        for (var nodeIndex = 0; nodeIndex < contentNodeList.Count; nodeIndex++)
        {
            var node = contentNodeList[nodeIndex];
            switch (node)
            {
                case SvgAnchor svgAnchor:
                    if (!CanRenderTextSubtree(svgAnchor))
                    {
                        break;
                    }

                    if (!TryCollectSequentialTextContentRuns(
                            GetContentNodeList(svgAnchor),
                            CreateAnchorTextStyleSource(svgAnchor),
                            runs,
                            ref trimLeadingWhitespace,
                            ref previousEndedWithSpace,
                            rotationState))
                    {
                        return false;
                    }

                    break;

                case SvgTextSpan svgTextSpan:
                    if (!CanRenderTextSubtree(svgTextSpan))
                    {
                        break;
                    }

                    if (StartsPositionedTextChunk(svgTextSpan))
                    {
                        return false;
                    }

                    var childTrimLeadingWhitespace = trimLeadingWhitespace || previousEndedWithSpace;
                    var childPreviousEndedWithSpace = false;
                    var childRotationState = ResolveRotationState(svgTextSpan, rotationState);
                    var beforeChildRuns = runs.Count;
                    if (!TryCollectSequentialTextContentRuns(
                            GetContentNodeList(svgTextSpan),
                            svgTextSpan,
                            runs,
                            ref childTrimLeadingWhitespace,
                            ref childPreviousEndedWithSpace,
                            childRotationState))
                    {
                        return false;
                    }

                    AdvanceInheritedRotationState(rotationState, svgTextSpan, childTrimLeadingWhitespace);
                    if (runs.Count > beforeChildRuns || childPreviousEndedWithSpace)
                    {
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = childPreviousEndedWithSpace;
                    }

                    break;

                case SvgTextPath:
                case SvgTextRef:
                    return false;

                case not SvgTextBase:
                    if (string.IsNullOrEmpty(node.Content))
                    {
                        break;
                    }

                    var text = PrepareText(
                        styleSource,
                        node.Content,
                        trimLeadingWhitespace: trimLeadingWhitespace,
                        trimTrailingWhitespace: IsTerminalContentNode(contentNodeList, nodeIndex));
                    if (!string.IsNullOrEmpty(text) &&
                        previousEndedWithSpace &&
                        CollapsesTextWhitespace(styleSource) &&
                        text![0] == ' ')
                    {
                        text = text.TrimStart(' ');
                    }

                    if (string.IsNullOrEmpty(text))
                    {
                        break;
                    }

                    runs.Add(new SequentialTextContentRun(styleSource, text!, ConsumeRotations(rotationState, text!)));
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                    break;
            }
        }

        return true;
    }

    private static bool TryCollectTextContentMetricsBase(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        RotationState? inheritedRotationState,
        AbsolutePositionState? inheritedAbsolutePositionState,
        bool trimLeadingWhitespaceAtStart,
        SvgTextContentMetricsBuilder builder)
    {
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        var localCurrentX = currentX + baselineShift.X;
        var localCurrentY = currentY + baselineShift.Y;
        var rotationState = ResolveRotationState(svgTextBase, inheritedRotationState);
        var absolutePositionState = ResolveAbsolutePositionState(svgTextBase, inheritedAbsolutePositionState, viewport);
        var useInitialPosition = true;
        var trimLeadingWhitespace = trimLeadingWhitespaceAtStart;
        var previousEndedWithSpace = false;
        var success = TryCollectTextContentMetricsNodes(
            GetContentNodeList(svgTextBase),
            svgTextBase,
            ref localCurrentX,
            ref localCurrentY,
            ref useInitialPosition,
            ref trimLeadingWhitespace,
            ref previousEndedWithSpace,
            viewport,
            assetLoader,
            rotationState,
            absolutePositionState,
            builder);
        currentX = localCurrentX - baselineShift.X;
        currentY = localCurrentY - baselineShift.Y;
        return success;
    }
}

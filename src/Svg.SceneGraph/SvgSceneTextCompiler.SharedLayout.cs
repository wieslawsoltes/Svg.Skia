#nullable enable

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
    private readonly record struct SharedInlineSizeRunPlacement(
        int SourceCodepointIndex,
        PositionedCodepointPlacement CompilerPlacement,
        SvgTextCodepointPlacement LayoutPlacement,
        float NaturalAdvance,
        float AppliedAdvance);

    private readonly record struct SharedInlineSizeShapedCluster(
        int StartSourceIndex,
        int CodepointCount,
        float Advance)
    {
        public int EndSourceIndex => StartSourceIndex + CodepointCount;

        public bool IsValid => CodepointCount > 0 && Advance >= 0f;
    }

    private sealed class SharedInlineSizeLineBuild
    {
        public SharedInlineSizeLineBuild(
            SvgTextLayoutLine line,
            PositionedCodepointRun[] compilerRuns,
            float advance,
            SKRect bounds)
        {
            Line = line;
            CompilerRuns = compilerRuns;
            Advance = advance;
            Bounds = bounds;
        }

        public SvgTextLayoutLine Line { get; }

        public PositionedCodepointRun[] CompilerRuns { get; }

        public float Advance { get; }

        public SKRect Bounds { get; }
    }

    private static bool TryDrawSharedInlineSizeTextLayout(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        SKRect geometryBounds,
        Func<SvgElement?, string?>? getElementAddressKey,
        bool trimLeadingWhitespaceAtStart,
        SvgSceneContextPaint? contextPaint)
    {
        if (!TryCreateSharedInlineSizeTextLayoutResult(
                svgTextBase,
                currentX,
                currentY,
                viewport,
                geometryBounds,
                assetLoader,
                trimLeadingWhitespaceAtStart,
                out var result,
                out var compilerLines,
                out var finalX,
                out var finalY))
        {
            return false;
        }

        for (var lineIndex = 0; lineIndex < compilerLines.Count; lineIndex++)
        {
            var line = compilerLines[lineIndex];
            for (var runIndex = 0; runIndex < line.CompilerRuns.Length; runIndex++)
            {
                var run = line.CompilerRuns[runIndex];
                using var commandSource = PushTextCommandSource(canvas, run.StyleSource, getElementAddressKey);
                _ = DrawTextPaintOrder(run.StyleSource, includeFill: true, includeStroke: true, includeDecorations: true, phase =>
                {
                    switch (phase)
                    {
                        case TextPaintPhase.Fill:
                            if (SvgScenePaintingService.IsValidFill(run.StyleSource))
                            {
                                var fillPaint = SvgScenePaintingService.GetFillPaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                                if (fillPaint is not null)
                                {
                                    _ = DrawCodepointPlacements(run.StyleSource, run.Text, run.Placements, geometryBounds, fillPaint, canvas, assetLoader);
                                }
                            }

                            break;

                        case TextPaintPhase.Stroke:
                            if (SvgScenePaintingService.IsValidStroke(run.StyleSource, geometryBounds))
                            {
                                var strokePaint = SvgScenePaintingService.GetStrokePaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                                if (strokePaint is not null)
                                {
                                    _ = DrawCodepointPlacements(run.StyleSource, run.Text, run.Placements, geometryBounds, strokePaint, canvas, assetLoader);
                                }
                            }

                            break;

                        case TextPaintPhase.Decorations:
                            DrawTextDecorations(
                                ResolveTextDecorationLayers(run.StyleSource),
                                run.StyleSource,
                                run.Text,
                                run.Placements,
                                geometryBounds,
                                ignoreAttributes,
                                canvas,
                                assetLoader,
                                contextPaint);
                            break;
                    }

                    return 0f;
                });
            }
        }

        _ = result;
        currentX = finalX;
        currentY = finalY;
        return true;
    }

    private static bool TryMeasureSharedInlineSizeTextLayout(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds,
        bool trimLeadingWhitespaceAtStart)
    {
        if (!TryCreateSharedInlineSizeTextLayoutResult(
                svgTextBase,
                currentX,
                currentY,
                viewport,
                viewport,
                assetLoader,
                trimLeadingWhitespaceAtStart,
                out _,
                out var compilerLines,
                out var finalX,
                out var finalY))
        {
            return false;
        }

        for (var lineIndex = 0; lineIndex < compilerLines.Count; lineIndex++)
        {
            UnionBounds(ref bounds, compilerLines[lineIndex].Bounds);
        }

        currentX = finalX;
        currentY = finalY;
        return true;
    }

    private static bool TryCreateSharedInlineSizeTextContentMetrics(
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
        if (!TryCreateSharedInlineSizeTextLayoutResult(
                svgTextBase,
                currentX,
                currentY,
                viewport,
                viewport,
                assetLoader,
                trimLeadingWhitespaceAtStart: true,
                out var result,
                out _,
                out _,
                out _))
        {
            return false;
        }
        var clusters = new List<TextDomClusterMetric>();
        foreach (var cluster in result.DomMetrics.Clusters)
        {
            clusters.Add(new TextDomClusterMetric(
                cluster.StartCharIndex,
                cluster.CharLength,
                cluster.StartOffset,
                cluster.EndOffset,
                cluster.StartPoint,
                cluster.EndPoint,
                cluster.Extent,
                cluster.RotationDegrees)
            {
                HitExtent = cluster.HitExtent
            });
        }

        if (clusters.Count == 0)
        {
            return false;
        }

        metrics = new SvgTextContentMetrics(clusters.ToArray(), result.DomMetrics.NumberOfChars, result.DomMetrics.ComputedTextLength);
        return metrics.NumberOfChars > 0;
    }

    private static bool TryCreateSharedInlineSizeTextLayoutResult(
        SvgTextBase svgTextBase,
        float currentX,
        float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool trimLeadingWhitespaceAtStart,
        out SvgTextLayoutResult result,
        out IReadOnlyList<SharedInlineSizeLineBuild> compilerLines,
        out float finalX,
        out float finalY)
    {
        result = new SvgTextLayoutResult(null, null, SvgTextDomMetrics.Empty, SKRect.Empty, 0f);
        compilerLines = Array.Empty<SharedInlineSizeLineBuild>();
        finalX = currentX;
        finalY = currentY;

        if (!CanUseSharedInlineSizeTextLayout(svgTextBase))
        {
            return false;
        }

        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);

        var preservePreLineBreaks = PreservesInlineLineBreaksInTextSubtree(svgTextBase);
        if (!TryCollectFlattenedTextCodepoints(
                svgTextBase,
                trimLeadingWhitespaceAtStart,
                viewport,
                assetLoader,
                applyRootPositions: false,
                preservePreLineBreaks: preservePreLineBreaks,
                out var flattenedCodepoints) ||
            flattenedCodepoints.Count == 0 ||
            !AllowsInlineSizeWrapping(flattenedCodepoints))
        {
            return false;
        }

        var naturalAdvances = new float[flattenedCodepoints.Count];
        var preparedRuns = new PreparedSequentialRun[flattenedCodepoints.Count];
        for (var i = 0; i < flattenedCodepoints.Count; i++)
        {
            naturalAdvances[i] = MeasureNaturalTextAdvance(flattenedCodepoints[i].StyleSource, flattenedCodepoints[i].Codepoint, geometryBounds, assetLoader);
            preparedRuns[i] = new PreparedSequentialRun(flattenedCodepoints[i].StyleSource, flattenedCodepoints[i].Codepoint, naturalAdvances[i]);
        }

        var charStarts = CreateFlattenedUtf16Starts(flattenedCodepoints);
        var renderedCharStarts = CreateSharedRenderedUtf16Starts(flattenedCodepoints);
        var shapedClusters = TryCreateSharedShapedClusters(
            flattenedCodepoints,
            charStarts,
            naturalAdvances,
            geometryBounds,
            assetLoader,
            out var resolvedShapedClusters)
            ? resolvedShapedClusters
            : null;
        var textAlign = GetTextAnchorAlign(svgTextBase, geometryBounds);
        if (!TryCreateInlineSizeTextArea(
                svgTextBase,
                preparedRuns,
                currentX,
                currentY,
                viewport,
                geometryBounds,
                assetLoader,
                textAlign,
                out var textArea,
                out var firstLineBlockCoordinate) ||
            textArea is null ||
            GetInlineSizeTextAreaExtent(textArea) <= 0f)
        {
            return false;
        }
        var segments = CreateSharedInlineSizeWrapSegments(flattenedCodepoints, naturalAdvances, shapedClusters);
        if (segments.Count == 0)
        {
            return false;
        }

        var flow = GetInlineSizeFlow(svgTextBase);
        var isVertical = IsVerticalInlineSizeFlow(flow);
        var blockProgression = GetInlineSizeBlockProgression(flow);
        var lineAdvance = GetInlineSizeLineAdvance(preparedRuns, geometryBounds, assetLoader);
        var maxLineSearchCount = textArea.GetMaxWrappedLineSearchCount(firstLineBlockCoordinate, lineAdvance, segments.Count, blockProgression);
        if (maxLineSearchCount <= 0)
        {
            return false;
        }

        var logicalLines = CreateWrappedInlineSizeLogicalLines(
            segments,
            lineIndex => textArea.ResolveWrappedLineArea(lineIndex, firstLineBlockCoordinate, lineAdvance, blockProgression),
            maxLineSearchCount,
            PreservesLineEdgeWhitespace(flattenedCodepoints));
        if (logicalLines.Count == 0)
        {
            return false;
        }

        var hasRootTextLength = TryGetOwnTextLength(svgTextBase, viewport, isVertical, out var rootTextLength) &&
                                rootTextLength > 0f &&
                                GetOwnLengthAdjust(svgTextBase) is SvgTextLengthAdjust.Spacing or SvgTextLengthAdjust.SpacingAndGlyphs;
        var rootLineTextLengths = hasRootTextLength
            ? CreateSharedRootTextLengthLineTargets(logicalLines, flattenedCodepoints, naturalAdvances, shapedClusters, geometryBounds, rootTextLength)
            : Array.Empty<float>();
        var builtLines = new List<SharedInlineSizeLineBuild>(logicalLines.Count);
        var layoutLines = new List<SvgTextLayoutLine>(logicalLines.Count);
        var renderCommands = new List<SvgTextRenderCommand>();
        var domClusters = new List<SvgTextDomClusterMetric>();
        var bounds = SKRect.Empty;
        var computedTextLength = 0f;
        var domCharIndex = 0;
        finalX = currentX;
        finalY = currentY;

        for (var i = 0; i < logicalLines.Count; i++)
        {
            if (!TryBuildSharedInlineSizeLine(
                    svgTextBase,
                    logicalLines[i],
                    flow,
                    isVertical,
                    textArea,
                    geometryBounds,
                    viewport,
                    assetLoader,
                    flattenedCodepoints,
                    naturalAdvances,
                    shapedClusters,
                    renderedCharStarts,
                    hasRootTextLength,
                    hasRootTextLength && i < rootLineTextLengths.Length ? rootLineTextLengths[i] : 0f,
                    out var builtLine))
            {
                return false;
            }

            builtLines.Add(builtLine);
            layoutLines.Add(builtLine.Line);
            computedTextLength += builtLine.Advance;
            finalX = isVertical
                ? builtLine.Line.BaselineOrigin.X
                : GetSharedLineFinalX(builtLine.CompilerRuns, builtLine.Line.BaselineOrigin.X);
            finalY = isVertical
                ? GetSharedLineFinalY(builtLine.CompilerRuns, builtLine.Line.BaselineOrigin.Y)
                : builtLine.Line.BaselineOrigin.Y;
            UnionBounds(ref bounds, builtLine.Bounds);

            foreach (var span in builtLine.Line.PositionedSpans)
            {
                renderCommands.Add(new SvgTextPositionedRenderCommand(SvgTextPaintPhase.Fill, span));
                renderCommands.Add(new SvgTextPositionedRenderCommand(SvgTextPaintPhase.Stroke, span));
                renderCommands.Add(new SvgTextPositionedRenderCommand(SvgTextPaintPhase.Decorations, span));
            }

            AppendSharedDomClusters(builtLine.CompilerRuns, builtLine.Line, computedTextLength - builtLine.Advance, viewport, assetLoader, domClusters, ref domCharIndex);
        }

        if (builtLines.Count == 0 || domClusters.Count == 0)
        {
            return false;
        }

        domClusters.Sort(static (left, right) => left.StartCharIndex != right.StartCharIndex
            ? left.StartCharIndex.CompareTo(right.StartCharIndex)
            : left.CharLength.CompareTo(right.CharLength));
        var domMetrics = new SvgTextDomMetrics(domClusters, domCharIndex, computedTextLength);
        result = new SvgTextLayoutResult(layoutLines, renderCommands, domMetrics, bounds, computedTextLength);
        compilerLines = builtLines;
        return true;
    }

    private static bool CanUseSharedInlineSizeTextLayout(SvgTextBase svgTextBase)
    {
        if (!HasInlineSizeLayout(svgTextBase) ||
            HasRotateValues(svgTextBase) ||
            HasNonBaselineShift(svgTextBase) ||
            ContainsUnsupportedSharedInlineSizeTextLayoutContent(svgTextBase))
        {
            return false;
        }

        return HasOwnTextLengthAdjustment(svgTextBase) ||
               HasPositionedDescendantTextChunk(svgTextBase) ||
               ContainsDescendantTextLengthAdjustment(svgTextBase);
    }

    private static bool ContainsUnsupportedSharedInlineSizeTextLayoutContent(SvgElement element)
    {
        using var processingScope = SvgProcessingLimits.Enter("text layout traversal");
        foreach (var node in GetContentNodes(element))
        {
            switch (node)
            {
                case SvgTextPath:
                case SvgTextRef:
                    return true;
                case SvgTextBase textBase:
                    if (HasRotateValues(textBase) ||
                        HasNonBaselineShift(textBase) ||
                        ContainsUnsupportedSharedInlineSizeTextLayoutContent(textBase))
                    {
                        return true;
                    }

                    break;
            }
        }

        return false;
    }

    private static bool ContainsDescendantTextLengthAdjustment(SvgElement element)
    {
        using var processingScope = SvgProcessingLimits.Enter("text layout traversal");
        foreach (var node in GetContentNodes(element))
        {
            if (node is not SvgTextBase textBase)
            {
                continue;
            }

            if (HasOwnTextLengthAdjustment(textBase) ||
                ContainsDescendantTextLengthAdjustment(textBase))
            {
                return true;
            }
        }

        return false;
    }

    private static bool TryCreateSharedShapedClusters(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<int> charStarts,
        IReadOnlyList<float> naturalAdvances,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out SharedInlineSizeShapedCluster[] shapedClusters)
    {
        shapedClusters = Array.Empty<SharedInlineSizeShapedCluster>();
        if (codepoints.Count == 0 ||
            charStarts.Count < codepoints.Count + 1 ||
            assetLoader is not ISvgTextGlyphClusterResolver clusterResolver)
        {
            return false;
        }

        var result = new SharedInlineSizeShapedCluster[codepoints.Count];
        var hasUsefulCluster = false;
        var start = 0;
        while (start < codepoints.Count)
        {
            var styleSource = codepoints[start].StyleSource;
            var end = start + 1;
            if (!HasSharedInlinePositionAdjustment(codepoints[start]))
            {
                while (end < codepoints.Count &&
                       ReferenceEquals(codepoints[end].StyleSource, styleSource) &&
                       !HasSharedInlinePositionAdjustment(codepoints[end]))
                {
                    end++;
                }
            }

            TryCreateSharedShapedClustersForRange(
                codepoints,
                charStarts,
                naturalAdvances,
                start,
                end - start,
                styleSource,
                geometryBounds,
                assetLoader,
                clusterResolver,
                result,
                ref hasUsefulCluster);

            start = end;
        }

        if (!hasUsefulCluster)
        {
            shapedClusters = Array.Empty<SharedInlineSizeShapedCluster>();
            return false;
        }

        shapedClusters = result;
        return true;
    }
}

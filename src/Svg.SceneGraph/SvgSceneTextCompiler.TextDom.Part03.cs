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

    private static bool TryCollectTextContentMetricsNodes(
        IEnumerable<ISvgNode> contentNodes,
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        ref bool useInitialPosition,
        ref bool trimLeadingWhitespace,
        ref bool previousEndedWithSpace,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        RotationState? rotationState,
        AbsolutePositionState? absolutePositionState,
        SvgTextContentMetricsBuilder builder)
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

                    var anchorStyleSource = CreateAnchorTextStyleSource(svgAnchor);
                    if (!TryCollectTextContentMetricsNodes(
                            GetContentNodeList(svgAnchor),
                            anchorStyleSource,
                            ref currentX,
                            ref currentY,
                            ref useInitialPosition,
                            ref trimLeadingWhitespace,
                            ref previousEndedWithSpace,
                            viewport,
                            assetLoader,
                            rotationState,
                            absolutePositionState,
                            builder))
                    {
                        return false;
                    }

                    break;

                case not SvgTextBase:
                    var rawContent = node.Content;
                    if (string.IsNullOrEmpty(rawContent))
                    {
                        break;
                    }

                    var text = PrepareText(
                        svgTextBase,
                        rawContent,
                        trimLeadingWhitespace: trimLeadingWhitespace,
                        trimTrailingWhitespace: IsTerminalContentNode(contentNodeList, nodeIndex));
                    if (previousEndedWithSpace &&
                        CollapsesTextWhitespace(svgTextBase) &&
                        !string.IsNullOrEmpty(text) &&
                        text![0] == ' ')
                    {
                        text = text.TrimStart(' ');
                    }

                    if (string.IsNullOrEmpty(text) &&
                        !string.IsNullOrWhiteSpace(rawContent) &&
                        CollapsesTextWhitespace(svgTextBase) &&
                        !previousEndedWithSpace &&
                        HasRenderableTextContentBefore(contentNodeList, nodeIndex) &&
                        HasRenderableTextContentAfter(contentNodeList, nodeIndex))
                    {
                        text = " ";
                    }

                    if (string.IsNullOrEmpty(text))
                    {
                        break;
                    }

                    var codepointCount = CountCodepoints(text!);
                    var xs = new List<float>();
                    var ys = new List<float>();
                    var dxs = new List<float>();
                    var dys = new List<float>();
                    absolutePositionState?.BuildEffectiveAbsolutePositions(codepointCount, xs, ys);
                    if (absolutePositionState is null)
                    {
                        GetPositionsX(svgTextBase, viewport, assetLoader, xs);
                        GetPositionsY(svgTextBase, viewport, assetLoader, ys);
                    }

                    GetPositionsDX(svgTextBase, viewport, assetLoader, dxs);
                    GetPositionsDY(svgTextBase, viewport, assetLoader, dys);
                    var rotations = ConsumeRotations(rotationState, text!);

                    if (useInitialPosition &&
                        TryCreatePositionedCodepointPoints(svgTextBase, text!, xs, ys, dxs, dys, currentX, currentY, viewport, assetLoader, rotations, out var positionedPoints))
                    {
                        var placements = CreatePositionedCodepointPlacements(svgTextBase, text!, positionedPoints, rotations);
                        if (!TryCreatePlacedTextRunMetrics(svgTextBase, text!, viewport, assetLoader, placements, out var positionedClusters, out var positionedLength))
                        {
                            return false;
                        }

                        builder.AppendRun(positionedClusters, positionedLength);
                        var lastClusterAdvance = positionedClusters.Length > 0
                            ? positionedClusters[positionedClusters.Length - 1].EndOffset - positionedClusters[positionedClusters.Length - 1].StartOffset
                            : 0f;
                        MoveToAfterPositionedRun(
                            svgTextBase,
                            positionedPoints[positionedPoints.Length - 1],
                            lastClusterAdvance,
                            out currentX,
                            out currentY);
                        useInitialPosition = false;
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                        absolutePositionState?.Consume(codepointCount);
                        break;
                    }

                    var resetX = useInitialPosition && xs.Count >= 1;
                    var resetY = useInitialPosition && ys.Count >= 1;
                    var x = resetX ? xs[0] : currentX;
                    var y = resetY ? ys[0] : currentY;
                    var dx = useInitialPosition && dxs.Count >= 1 ? dxs[0] : 0f;
                    var dy = useInitialPosition && dys.Count >= 1 ? dys[0] : 0f;
                    currentX = x + dx;
                    currentY = y + dy;
                    ApplyBaselineShiftToResetInitialAxes(svgTextBase, viewport, assetLoader, resetX, resetY, ref currentX, ref currentY);

                    if (!TryCreateTextRunMetrics(svgTextBase, text!, currentX, currentY, viewport, assetLoader, rotations, false, out var runClusters, out var runLength))
                    {
                        return false;
                    }

                    builder.AppendRun(runClusters, runLength);
                    ApplyInlineAdvance(svgTextBase, ref currentX, ref currentY, runLength);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                    absolutePositionState?.Consume(codepointCount);
                    break;

                case SvgTextRef svgTextRef:
                    {
                        if (ShouldSuppressInlineTextReferenceContent(contentNodeList, nodeIndex))
                        {
                            break;
                        }

                        if (!CanRenderTextSubtree(svgTextRef) ||
                            !IsTextReferenceRenderingEnabled(assetLoader) ||
                            SvgService.HasRecursiveReference(svgTextRef, static e => SvgService.GetEffectiveReferenceUri(e, e.ReferencedElement), new HashSet<Uri>()) ||
                            !TryResolveTextReferenceContent(svgTextRef, out var rawReferencedText))
                        {
                            break;
                        }

                        var referencedText = PrepareResolvedContent(svgTextRef, rawReferencedText!, trimLeadingWhitespace, previousEndedWithSpace);
                        if (string.IsNullOrEmpty(referencedText))
                        {
                            break;
                        }

                        var referencedTextValue = referencedText!;
                        var referencedCodepointCount = CountCodepoints(referencedTextValue);
                        var referencedXs = new List<float>();
                        var referencedYs = new List<float>();
                        var referencedDxs = new List<float>();
                        var referencedDys = new List<float>();
                        absolutePositionState?.BuildEffectiveAbsolutePositions(referencedCodepointCount, referencedXs, referencedYs);
                        if (absolutePositionState is null)
                        {
                            GetPositionsX(svgTextRef, viewport, assetLoader, referencedXs);
                            GetPositionsY(svgTextRef, viewport, assetLoader, referencedYs);
                        }

                        GetPositionsDX(svgTextRef, viewport, assetLoader, referencedDxs);
                        GetPositionsDY(svgTextRef, viewport, assetLoader, referencedDys);
                        var referencedRotations = ConsumeRotations(rotationState, referencedTextValue);

                        if (useInitialPosition &&
                            TryCreatePositionedCodepointPoints(svgTextRef, referencedTextValue, referencedXs, referencedYs, referencedDxs, referencedDys, currentX, currentY, viewport, assetLoader, referencedRotations, out var referencedPoints))
                        {
                            var referencedPlacements = CreatePositionedCodepointPlacements(svgTextRef, referencedTextValue, referencedPoints, referencedRotations);
                            if (!TryCreatePlacedTextRunMetrics(svgTextRef, referencedTextValue, viewport, assetLoader, referencedPlacements, out var referencedPositionedClusters, out var referencedPositionedLength))
                            {
                                return false;
                            }

                            builder.AppendRun(referencedPositionedClusters, referencedPositionedLength);
                            var referencedLastClusterAdvance = referencedPositionedClusters.Length > 0
                                ? referencedPositionedClusters[referencedPositionedClusters.Length - 1].EndOffset - referencedPositionedClusters[referencedPositionedClusters.Length - 1].StartOffset
                                : 0f;
                            MoveToAfterPositionedRun(
                                svgTextRef,
                                referencedPoints[referencedPoints.Length - 1],
                                referencedLastClusterAdvance,
                                out currentX,
                                out currentY);
                            useInitialPosition = false;
                            trimLeadingWhitespace = false;
                            previousEndedWithSpace = referencedTextValue.EndsWith(" ", StringComparison.Ordinal);
                            absolutePositionState?.Consume(referencedCodepointCount);
                            break;
                        }

                        var referencedResetX = useInitialPosition && referencedXs.Count >= 1;
                        var referencedResetY = useInitialPosition && referencedYs.Count >= 1;
                        var referencedX = referencedResetX ? referencedXs[0] : currentX;
                        var referencedY = referencedResetY ? referencedYs[0] : currentY;
                        var referencedDx = useInitialPosition && referencedDxs.Count >= 1 ? referencedDxs[0] : 0f;
                        var referencedDy = useInitialPosition && referencedDys.Count >= 1 ? referencedDys[0] : 0f;
                        currentX = referencedX + referencedDx;
                        currentY = referencedY + referencedDy;
                        ApplyBaselineShiftToResetInitialAxes(svgTextRef, viewport, assetLoader, referencedResetX, referencedResetY, ref currentX, ref currentY);

                        if (!TryCreateTextRunMetrics(svgTextRef, referencedTextValue, currentX, currentY, viewport, assetLoader, referencedRotations, false, out var referencedClusters, out var referencedLength))
                        {
                            return false;
                        }

                        builder.AppendRun(referencedClusters, referencedLength);
                        ApplyInlineAdvance(svgTextRef, ref currentX, ref currentY, referencedLength);
                        useInitialPosition = false;
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = referencedTextValue.EndsWith(" ", StringComparison.Ordinal);
                        absolutePositionState?.Consume(referencedCodepointCount);
                        break;
                    }

                case SvgTextPath:
                    return false;

                case SvgTextSpan svgTextSpan:
                    if (!CanRenderTextSubtree(svgTextSpan))
                    {
                        break;
                    }

                    var childTrimLeadingWhitespace = trimLeadingWhitespace || previousEndedWithSpace || StartsPositionedTextChunk(svgTextSpan);
                    if (!TryCollectTextContentMetricsBase(
                            svgTextSpan,
                            ref currentX,
                            ref currentY,
                            viewport,
                            assetLoader,
                            rotationState,
                            absolutePositionState,
                            childTrimLeadingWhitespace,
                            builder))
                    {
                        return false;
                    }

                    AdvanceInheritedAbsolutePositionState(absolutePositionState, svgTextSpan, childTrimLeadingWhitespace);
                    AdvanceInheritedRotationState(rotationState, svgTextSpan, childTrimLeadingWhitespace);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = EndsWithCollapsedSpace(svgTextSpan);
                    break;
            }
        }

        return true;
    }

    private static bool TryCreateTextRunMetrics(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        float[]? rotations,
        bool forceLeftAlign,
        out TextDomRunClusterMetric[] clusters,
        out float runLength)
    {
        clusters = Array.Empty<TextDomRunClusterMetric>();
        runLength = 0f;
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, viewport, paint);
        var textAlign = forceLeftAlign ? GetLogicalStartTextAlign(svgTextBase) : GetTextAnchorAlign(svgTextBase, viewport);

        if (TryCreateVerticalTextRunPlacements(svgTextBase, text, anchorX, anchorY, viewport, textAlign, assetLoader, rotations, out var verticalPlacements, out var verticalAdvance))
        {
            return TryCreateVerticalTextRunMetrics(svgTextBase, verticalPlacements, verticalAdvance, viewport, assetLoader, out clusters, out runLength);
        }

        if (TryCreateAlignedCodepointPlacements(svgTextBase, text, anchorX, anchorY, viewport, textAlign, assetLoader, rotations, out var placements, out _, out var placementCodepoints, out var naturalAdvances))
        {
            return TryCreatePlacedTextRunMetrics(
                svgTextBase,
                text,
                viewport,
                assetLoader,
                placements,
                placements.Length > 0 ? placements[0].Point.X : 0f,
                out clusters,
                out runLength,
                placementCodepoints,
                naturalAdvances);
        }

        if (TryCreateSimpleUnpositionedTextRunMetrics(
                svgTextBase,
                text,
                viewport,
                assetLoader,
                paint,
                anchorX,
                anchorY,
                textAlign,
                out clusters,
                out runLength))
        {
            return true;
        }

        if (rotations is not { Length: > 0 } &&
            TryCreateBidiClusterSources(svgTextBase, text, viewport, paint, assetLoader, out var bidiClusters, out var bidiAdvance))
        {
            return TryCreateUnpositionedTextRunMetrics(svgTextBase, viewport, assetLoader, paint, anchorX, anchorY, textAlign, bidiClusters, bidiAdvance, out clusters, out runLength);
        }

        if (TryCreateSvgFontTextRunMetrics(svgTextBase, text, paint, anchorX, anchorY, textAlign, assetLoader, out clusters, out runLength))
        {
            return true;
        }

        if (TryCreateSvgFontClusterSources(svgTextBase, text, paint, assetLoader, out var svgFontClusters, out var svgFontAdvance))
        {
            return TryCreateUnpositionedTextRunMetrics(svgTextBase, viewport, assetLoader, paint, anchorX, anchorY, textAlign, svgFontClusters, svgFontAdvance, out clusters, out runLength);
        }

        if (TryCreateShapedClusterSources(svgTextBase, text, viewport, paint, assetLoader, out var shapedClusters, out var shapedAdvance))
        {
            return TryCreateUnpositionedTextRunMetrics(svgTextBase, viewport, assetLoader, paint, anchorX, anchorY, textAlign, shapedClusters, shapedAdvance, out clusters, out runLength);
        }

        return TryCreateUnpositionedTextRunMetrics(
            svgTextBase,
            viewport,
            assetLoader,
            paint,
            anchorX,
            anchorY,
            textAlign,
            CreateFallbackClusterSources(svgTextBase, text, viewport, assetLoader, out var fallbackAdvance),
            fallbackAdvance,
            out clusters,
            out runLength);
    }

    private static bool TryCreateVerticalTextRunMetrics(
        SvgTextBase svgTextBase,
        IReadOnlyList<VerticalTextRunPlacement> placements,
        float totalAdvance,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out TextDomRunClusterMetric[] clusters,
        out float runLength)
    {
        clusters = Array.Empty<TextDomRunClusterMetric>();
        runLength = 0f;
        if (placements.Count == 0)
        {
            return false;
        }

        var runClusters = new TextDomRunClusterMetric[placements.Count];
        var currentOffset = 0f;
        var inlineDirection = GetInlineAdvanceDirection(svgTextBase);
        for (var i = 0; i < placements.Count; i++)
        {
            var placement = placements[i];
            var extent = MeasureVerticalTextRunPlacementsBounds(svgTextBase, new[] { placement }, viewport, assetLoader, out _);
            runClusters[i] = new TextDomRunClusterMetric(
                placement.Text.Length,
                currentOffset,
                currentOffset + placement.Advance,
                placement.Placement.Point,
                new SKPoint(placement.Placement.Point.X, placement.Placement.Point.Y + (placement.Advance * inlineDirection)),
                extent,
                placement.Placement.RotationDegrees);
            currentOffset += placement.Advance;
        }

        clusters = runClusters;
        runLength = totalAdvance;
        return true;
    }

    private static bool TryCreatePlacedTextRunMetrics(
        SvgTextBase svgTextBase,
        string text,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        PositionedCodepointPlacement[] placements,
        out TextDomRunClusterMetric[] clusters,
        out float runLength)
    {
        return TryCreatePlacedTextRunMetrics(
            svgTextBase,
            text,
            viewport,
            assetLoader,
            placements,
            placements.Length > 0 ? placements[0].Point.X : 0f,
            out clusters,
            out runLength);
    }

    private static bool TryCreatePlacedTextRunMetrics(
        SvgTextBase svgTextBase,
        string text,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        PositionedCodepointPlacement[] placements,
        float originX,
        out TextDomRunClusterMetric[] clusters,
        out float runLength,
        IReadOnlyList<string>? knownCodepoints = null,
        float[]? knownNaturalAdvances = null)
    {
        clusters = Array.Empty<TextDomRunClusterMetric>();
        runLength = 0f;
        if (placements.Length == 0 || IsVerticalWritingMode(svgTextBase))
        {
            return false;
        }

        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, viewport, paint);
        if (TryCreateSimpleSpacingPlacedTextRunMetrics(
                svgTextBase,
                text,
                viewport,
                assetLoader,
                paint,
                placements,
                originX,
                out clusters,
                out runLength,
                knownCodepoints,
                knownNaturalAdvances))
        {
            return true;
        }

        if (!TryCreateClusterSources(svgTextBase, text, viewport, paint, assetLoader, out var sources, out _, out var sourcesUseSvgFont))
        {
            return false;
        }

        var runClusters = new List<TextDomRunClusterMetric>(sources.Length);
        var includeWhitespaceMetrics = PreservesTextDomWhitespace(svgTextBase);
        var maxEndOffset = 0f;
        for (var i = 0; i < sources.Length; i++)
        {
            var source = sources[i];
            if (source.FirstCodepointIndex < 0 || source.FirstCodepointIndex >= placements.Length)
            {
                return false;
            }

            var placement = placements[source.FirstCodepointIndex];
            var extentPlacement = placement with { RotationDegrees = 0f };
            var startOffset = placement.Point.X - originX;
            var endOffset = startOffset + (source.Advance * placement.ScaleX);
            var extent = SKRect.Empty;
            var hitExtent = SKRect.Empty;
            if (sourcesUseSvgFont)
            {
                _ = TryMeasureTextDomClusterBounds(
                    svgTextBase,
                    source.Text,
                    extentPlacement,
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
                    extentPlacement.Point,
                    source.Advance,
                    extentPlacement.ScaleX,
                    GetScalePivot(extentPlacement),
                    extentPlacement.RotationDegrees,
                    paint,
                    assetLoader,
                    source.Text,
                    out hitExtent);
            }

            var startPoint = placement.Point;
            var endPoint = new SKPoint(placement.Point.X + (source.Advance * placement.ScaleX), placement.Point.Y);
            var isWhitespace = IsWhitespaceOnlyText(source.Text);
            runClusters.Add(new TextDomRunClusterMetric(
                includeWhitespaceMetrics || !isWhitespace ? source.Text.Length : 0,
                startOffset,
                endOffset,
                startPoint,
                endPoint,
                extent,
                placement.RotationDegrees)
            {
                HitExtent = hitExtent
            });

            maxEndOffset = Math.Max(maxEndOffset, endOffset);
        }

        clusters = MergeTextDomRunClustersByGraphemeClusters(text, runClusters);
        runLength = maxEndOffset;
        return true;
    }
}

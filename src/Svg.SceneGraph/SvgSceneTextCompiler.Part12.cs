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

    private static RenderedTextLocalBoundsCacheKey CreateRenderedTextLocalBoundsCacheKey(
        ISvgAssetLoader assetLoader,
        string text,
        SKPaint paint)
    {
        return new RenderedTextLocalBoundsCacheKey(
            RuntimeHelpers.GetHashCode(assetLoader),
            text,
            paint.TextSize,
            paint.LcdRenderText,
            paint.SubpixelText,
            paint.TextEncoding,
            paint.TextAlign,
            paint.FontFeatureSettings,
            paint.FontKerning,
            paint.FontVariantLigatures,
            paint.Typeface?.FamilyName,
            paint.Typeface?.FontWeight ?? SKFontStyleWeight.Normal,
            paint.Typeface?.FontWidth ?? SKFontStyleWidth.Normal,
            paint.Typeface?.FontSlant ?? SKFontStyleSlant.Upright);
    }

    private static bool CacheRenderedTextLocalBoundsIfNeeded(
        bool canCache,
        RenderedTextLocalBoundsCacheKey cacheKey,
        SKRect bounds)
    {
        if (bounds.IsEmpty)
        {
            return false;
        }

        if (canCache)
        {
            s_renderedTextLocalBoundsCache.TryAdd(cacheKey, bounds);
            TrimRenderedTextLocalBoundsCacheIfNeeded();
        }

        return true;
    }

    private static void TrimRenderedTextLocalBoundsCacheIfNeeded()
    {
        if (s_renderedTextLocalBoundsCache.Count > RenderedTextLocalBoundsCacheLimit)
        {
            s_renderedTextLocalBoundsCache.Clear();
        }
    }

    private static bool HasLinearDecorations(IReadOnlyList<PositionedCodepointPlacement> placements)
    {
        if (placements.Count == 0)
        {
            return false;
        }

        var baselineY = placements[0].Point.Y;
        for (var i = 0; i < placements.Count; i++)
        {
            if (placements[i].RotationDegrees != 0f || placements[i].Point.Y != baselineY)
            {
                return false;
            }
        }

        return true;
    }

    private static TextPathRenderResult DrawTextPath(
        SvgTextPath svgTextPath,
        ref float currentX,
        ref float currentY,
        bool useCurrentPositionOffset,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        if (!HasFeatures(svgTextPath, ignoreAttributes) ||
            !MaskingService.CanDraw(svgTextPath, ignoreAttributes) ||
            HasRecursiveTextPathReference(svgTextPath))
        {
            return TextPathRenderResult.NotRendered;
        }

        if (!TryResolveTextPathGeometry(svgTextPath, viewport, out _, out var skPath, out var geometryBounds, out var pathSamples, out var pathLength, out var isClosedLoop))
        {
            return TextPathRenderResult.MissingGeometry;
        }

        if (!TryCollectTextPathRuns(svgTextPath, viewport, out var runs))
        {
            return TextPathRenderResult.NotRendered;
        }

        ResolveTextPathChunkOffsets(svgTextPath, useCurrentPositionOffset, currentX, currentY, viewport, assetLoader, pathSamples, out var horizontalOffset, out var verticalOffset);
        var startOffset = horizontalOffset + ResolveTextPathStartOffset(svgTextPath, skPath, viewport, pathLength);
        var hOffset = ResolveTextPathHorizontalOffset(svgTextPath, startOffset, pathLength, geometryBounds, runs, assetLoader);

        if (svgTextPath.Method == SvgTextPathMethod.Stretch)
        {
            if (!TryCreateStretchedTextPathRunPaths(runs, pathSamples, pathLength, isClosedLoop, hOffset, verticalOffset, viewport, geometryBounds, assetLoader, out var stretchedRuns, out var stretchedEndOffset, out var stretchedEndVOffset))
            {
                return TextPathRenderResult.NotRendered;
            }

            DrawStretchedTextPathRuns(stretchedRuns, viewport, geometryBounds, ignoreAttributes, canvas, assetLoader, references, getElementAddressKey, contextPaint);
            var cursorDistance = GetTextPathCursorDistance(svgTextPath, pathLength, stretchedEndOffset);
            AdvanceTextPathPosition(pathSamples, cursorDistance, stretchedEndVOffset, isClosedLoop, ref currentX, ref currentY);
            return TextPathRenderResult.Rendered;
        }

        if (!TryCreateTextPathRunPlacements(runs, pathSamples, isClosedLoop, hOffset, verticalOffset, viewport, geometryBounds, assetLoader, out var positionedRuns, out var endOffset, out var endVOffset))
        {
            return TextPathRenderResult.NotRendered;
        }

        DrawPositionedTextPathRuns(positionedRuns, viewport, geometryBounds, ignoreAttributes, canvas, assetLoader, references, getElementAddressKey, contextPaint);
        var textPathCursorDistance = GetTextPathCursorDistance(svgTextPath, pathLength, endOffset);
        AdvanceTextPathPosition(pathSamples, textPathCursorDistance, endVOffset, isClosedLoop, ref currentX, ref currentY);
        return TextPathRenderResult.Rendered;
    }

    private static TextPathRenderResult AppendTextPathClip(
        SvgTextPath svgTextPath,
        ref float currentX,
        ref float currentY,
        bool useCurrentPositionOffset,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        SKPath path)
    {
        if (HasRecursiveTextPathReference(svgTextPath))
        {
            return TextPathRenderResult.NotRendered;
        }

        if (!TryResolveTextPathGeometry(svgTextPath, viewport, out _, out var skPath, out var geometryBounds, out var pathSamples, out var pathLength, out var isClosedLoop))
        {
            return TextPathRenderResult.MissingGeometry;
        }

        if (!TryCollectTextPathRuns(svgTextPath, viewport, out var runs) || runs.Count == 0)
        {
            return TextPathRenderResult.NotRendered;
        }

        ResolveTextPathChunkOffsets(svgTextPath, useCurrentPositionOffset, currentX, currentY, viewport, assetLoader, pathSamples, out var horizontalOffset, out var verticalOffset);
        var startOffset = horizontalOffset + ResolveTextPathStartOffset(svgTextPath, skPath, viewport, pathLength);
        var hOffset = ResolveTextPathHorizontalOffset(svgTextPath, startOffset, pathLength, geometryBounds, runs, assetLoader);

        if (svgTextPath.Method == SvgTextPathMethod.Stretch)
        {
            if (!TryCreateStretchedTextPathRunPaths(runs, pathSamples, pathLength, isClosedLoop, hOffset, verticalOffset, viewport, geometryBounds, assetLoader, out var stretchedRuns, out var stretchedEndOffset, out var stretchedEndVOffset))
            {
                return TextPathRenderResult.NotRendered;
            }

            for (var i = 0; i < stretchedRuns.Count; i++)
            {
                AppendPathCommands(path, stretchedRuns[i].Path);
            }

            var cursorDistance = GetTextPathCursorDistance(svgTextPath, pathLength, stretchedEndOffset);
            AdvanceTextPathPosition(pathSamples, cursorDistance, stretchedEndVOffset, isClosedLoop, ref currentX, ref currentY);
            return TextPathRenderResult.Rendered;
        }

        if (!TryCreateTextPathRunPlacements(runs, pathSamples, isClosedLoop, hOffset, verticalOffset, viewport, geometryBounds, assetLoader, out var positionedRuns, out var endOffset, out var endVOffset))
        {
            return TextPathRenderResult.NotRendered;
        }

        var fallbackResolver = positionedRuns.Count > 0
            ? GetFallbackCodepointResolver(positionedRuns[0].StyleSource)
            : GetFallbackCodepointResolver(svgTextPath);
        for (var i = 0; i < positionedRuns.Count; i++)
        {
            AppendCodepointPlacementsPath(positionedRuns[i].StyleSource, positionedRuns[i].Text, positionedRuns[i].Placements, geometryBounds, assetLoader, path, fallbackResolver);
        }

        var textPathCursorDistance = GetTextPathCursorDistance(svgTextPath, pathLength, endOffset);
        AdvanceTextPathPosition(pathSamples, textPathCursorDistance, endVOffset, isClosedLoop, ref currentX, ref currentY);
        return TextPathRenderResult.Rendered;
    }

    private static void DrawTextRef(
        SvgTextRef svgTextRef,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        SKRect rootGeometryBounds,
        Func<SvgElement?, string?>? getElementAddressKey,
        RotationState? rotationState)
    {
        if (!IsTextReferenceRenderingEnabled(assetLoader))
        {
            return;
        }

        if (!HasFeatures(svgTextRef, ignoreAttributes) ||
            !MaskingService.CanDraw(svgTextRef, ignoreAttributes) ||
            SvgService.HasRecursiveReference(svgTextRef, static e => SvgService.GetEffectiveReferenceUri(e, e.ReferencedElement), new HashSet<Uri>()))
        {
            return;
        }

        var svgReferencedText = SvgService.GetReference<SvgTextBase>(svgTextRef, SvgService.GetEffectiveReferenceUri(svgTextRef, svgTextRef.ReferencedElement));
        if (svgReferencedText is null)
        {
            return;
        }

        DrawTextBase(svgReferencedText, ref currentX, ref currentY, viewport, ignoreAttributes, canvas, assetLoader, references, rootGeometryBounds, getElementAddressKey, rotationState, inheritedAbsolutePositionState: null, trimLeadingWhitespaceAtStart: true, contextPaint: null);
    }

    private static void AppendTextRefClip(
        SvgTextRef svgTextRef,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        SKRect rootGeometryBounds,
        SKPath path,
        RotationState? rotationState)
    {
        if (!IsTextReferenceRenderingEnabled(assetLoader))
        {
            return;
        }

        if (SvgService.HasRecursiveReference(svgTextRef, static e => SvgService.GetEffectiveReferenceUri(e, e.ReferencedElement), new HashSet<Uri>()))
        {
            return;
        }

        var svgReferencedText = SvgService.GetReference<SvgTextBase>(svgTextRef, SvgService.GetEffectiveReferenceUri(svgTextRef, svgTextRef.ReferencedElement));
        if (svgReferencedText is null)
        {
            return;
        }

        AppendTextClipPathBase(svgReferencedText, ref currentX, ref currentY, viewport, assetLoader, rootGeometryBounds, path, rotationState, inheritedAbsolutePositionState: null, trimLeadingWhitespaceAtStart: true);
    }

    private static void MeasureTextBase(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds,
        RotationState? inheritedRotationState,
        AbsolutePositionState? inheritedAbsolutePositionState,
        bool trimLeadingWhitespaceAtStart)
    {
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        var localCurrentX = currentX + baselineShift.X;
        var localCurrentY = currentY + baselineShift.Y;
        var rotationState = ResolveRotationState(svgTextBase, inheritedRotationState);
        var absolutePositionState = ResolveAbsolutePositionState(svgTextBase, inheritedAbsolutePositionState, viewport);

        if (TryMeasureSharedInlineSizeTextLayout(svgTextBase, ref localCurrentX, ref localCurrentY, viewport, assetLoader, ref bounds, trimLeadingWhitespaceAtStart))
        {
            currentX = localCurrentX - baselineShift.X;
            currentY = localCurrentY - baselineShift.Y;
            return;
        }

        if (TryMeasureWrappedInlineSizeTextLengthLayout(svgTextBase, ref localCurrentX, ref localCurrentY, viewport, assetLoader, ref bounds, trimLeadingWhitespaceAtStart))
        {
            currentX = localCurrentX - baselineShift.X;
            currentY = localCurrentY - baselineShift.Y;
            return;
        }

        if (TryMeasureFlattenedTextLengthLayout(svgTextBase, ref localCurrentX, ref localCurrentY, viewport, assetLoader, ref bounds, trimLeadingWhitespaceAtStart))
        {
            currentX = localCurrentX - baselineShift.X;
            currentY = localCurrentY - baselineShift.Y;
            return;
        }

        if (inheritedRotationState is null &&
            inheritedAbsolutePositionState is null &&
            TryMeasureSequentialTextRuns(svgTextBase, ref localCurrentX, ref localCurrentY, viewport, assetLoader, ref bounds, trimLeadingWhitespaceAtStart))
        {
            currentX = localCurrentX - baselineShift.X;
            currentY = localCurrentY - baselineShift.Y;
            return;
        }

        var useInitialPosition = true;
        var trimLeadingWhitespace = trimLeadingWhitespaceAtStart;
        var previousEndedWithSpace = false;
        MeasureTextNodes(
            GetContentNodeList(svgTextBase),
            svgTextBase,
            ref localCurrentX,
            ref localCurrentY,
            ref useInitialPosition,
            ref trimLeadingWhitespace,
            ref previousEndedWithSpace,
            viewport,
            assetLoader,
            ref bounds,
            rotationState,
            absolutePositionState);
        currentX = localCurrentX - baselineShift.X;
        currentY = localCurrentY - baselineShift.Y;
    }

    private static void MeasureTextNodes(
        IEnumerable<ISvgNode> contentNodes,
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        ref bool useInitialPosition,
        ref bool trimLeadingWhitespace,
        ref bool previousEndedWithSpace,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds,
        RotationState? rotationState,
        AbsolutePositionState? absolutePositionState)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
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
                    MeasureTextNodes(GetContentNodeList(svgAnchor), anchorStyleSource, ref currentX, ref currentY, ref useInitialPosition, ref trimLeadingWhitespace, ref previousEndedWithSpace, viewport, assetLoader, ref bounds, rotationState, absolutePositionState);
                    break;

                case not SvgTextBase:
                    var rawContent = node.Content;
                    if (string.IsNullOrEmpty(node.Content))
                    {
                        break;
                    }

                    var text = PrepareText(
                        svgTextBase,
                        node.Content,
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
                        var positionedTextBounds = MeasurePositionedTextStringBounds(svgTextBase, text!, positionedPoints, viewport, assetLoader, rotations, out var positionedAdvance);
                        UnionBounds(ref bounds, positionedTextBounds);
                        MoveToAfterPositionedRun(svgTextBase, positionedPoints[positionedPoints.Length - 1], positionedAdvance, out currentX, out currentY);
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

                    var textBounds = MeasureTextStringBounds(svgTextBase, text!, currentX, currentY, viewport, assetLoader, rotations, out var advance);
                    UnionBounds(ref bounds, textBounds);
                    ApplyInlineAdvance(svgTextBase, ref currentX, ref currentY, advance);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                    absolutePositionState?.Consume(codepointCount);
                    break;

                case SvgTextPath svgTextPath:
                    if (!CanRenderTextSubtree(svgTextPath))
                    {
                        break;
                    }

                    var measuredTextPath = MeasureTextPath(svgTextPath, ref currentX, ref currentY, useInitialPosition, viewport, assetLoader, ref bounds);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = EndsWithCollapsedSpace(svgTextPath);
                    if (measuredTextPath == TextPathRenderResult.MissingGeometry &&
                        ShouldAbortFollowingContentAfterFailedTextPath(contentNodeList, nodeIndex))
                    {
                        return;
                    }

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

                        var referencedMeasureText = PrepareResolvedContent(svgTextRef, rawReferencedText!, trimLeadingWhitespace, previousEndedWithSpace);
                        if (string.IsNullOrEmpty(referencedMeasureText))
                        {
                            break;
                        }

                        var referencedCodepointCount = CountCodepoints(referencedMeasureText!);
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
                        var referencedMeasureRotations = ConsumeRotations(rotationState, referencedMeasureText!);

                        if (useInitialPosition &&
                            TryCreatePositionedCodepointPoints(svgTextRef, referencedMeasureText!, referencedXs, referencedYs, referencedDxs, referencedDys, currentX, currentY, viewport, assetLoader, referencedMeasureRotations, out var referencedMeasurePoints))
                        {
                            var referencedTextBounds = MeasurePositionedTextStringBounds(svgTextRef, referencedMeasureText!, referencedMeasurePoints, viewport, assetLoader, referencedMeasureRotations, out var referencedPositionedAdvance);
                            UnionBounds(ref bounds, referencedTextBounds);
                            MoveToAfterPositionedRun(svgTextRef, referencedMeasurePoints[referencedMeasurePoints.Length - 1], referencedPositionedAdvance, out currentX, out currentY);
                            useInitialPosition = false;
                            trimLeadingWhitespace = false;
                            previousEndedWithSpace = referencedMeasureText!.EndsWith(" ", StringComparison.Ordinal);
                            absolutePositionState?.Consume(referencedCodepointCount);
                            break;
                        }

                        var referencedMeasureResetX = useInitialPosition && referencedXs.Count >= 1;
                        var referencedMeasureResetY = useInitialPosition && referencedYs.Count >= 1;
                        var referencedMeasureX = referencedMeasureResetX ? referencedXs[0] : currentX;
                        var referencedMeasureY = referencedMeasureResetY ? referencedYs[0] : currentY;
                        var referencedMeasureDx = useInitialPosition && referencedDxs.Count >= 1 ? referencedDxs[0] : 0f;
                        var referencedMeasureDy = useInitialPosition && referencedDys.Count >= 1 ? referencedDys[0] : 0f;
                        currentX = referencedMeasureX + referencedMeasureDx;
                        currentY = referencedMeasureY + referencedMeasureDy;
                        ApplyBaselineShiftToResetInitialAxes(svgTextRef, viewport, assetLoader, referencedMeasureResetX, referencedMeasureResetY, ref currentX, ref currentY);

                        var referencedMeasuredBounds = MeasureTextStringBounds(svgTextRef, referencedMeasureText!, currentX, currentY, viewport, assetLoader, referencedMeasureRotations, out var referencedMeasureAdvance);
                        UnionBounds(ref bounds, referencedMeasuredBounds);
                        ApplyInlineAdvance(svgTextRef, ref currentX, ref currentY, referencedMeasureAdvance);
                        useInitialPosition = false;
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = referencedMeasureText!.EndsWith(" ", StringComparison.Ordinal);
                        absolutePositionState?.Consume(referencedCodepointCount);
                        break;
                    }

                case SvgTextSpan svgTextSpan:
                    if (!CanRenderTextSubtree(svgTextSpan))
                    {
                        break;
                    }

                    var childTrimLeadingWhitespace = trimLeadingWhitespace || previousEndedWithSpace || StartsPositionedTextChunk(svgTextSpan);
                    MeasureTextBase(
                        svgTextSpan,
                        ref currentX,
                        ref currentY,
                        viewport,
                        assetLoader,
                        ref bounds,
                        rotationState,
                        absolutePositionState,
                        childTrimLeadingWhitespace);
                    AdvanceInheritedAbsolutePositionState(absolutePositionState, svgTextSpan, childTrimLeadingWhitespace);
                    AdvanceInheritedRotationState(rotationState, svgTextSpan, childTrimLeadingWhitespace);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = EndsWithCollapsedSpace(svgTextSpan);
                    break;
            }
        }
    }
}

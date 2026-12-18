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

    private static void DrawTextNodes(
        IEnumerable<ISvgNode> contentNodes,
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        ref bool useInitialPosition,
        ref bool trimLeadingWhitespace,
        ref bool previousEndedWithSpace,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        SKRect rootGeometryBounds,
        Func<SvgElement?, string?>? getElementAddressKey,
        RotationState? rotationState,
        AbsolutePositionState? absolutePositionState,
        SvgSceneContextPaint? contextPaint)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        var contentNodeList = ToContentNodeList(contentNodes);
        for (var nodeIndex = 0; nodeIndex < contentNodeList.Count; nodeIndex++)
        {
            var node = contentNodeList[nodeIndex];
            if (useInitialPosition &&
                (node is SvgAnchor || node is SvgTextBase))
            {
                ApplyInitialChildContainerOffsets(svgTextBase, viewport, assetLoader, ref currentX, ref currentY);
            }

            switch (node)
            {
                case SvgAnchor svgAnchor:
                    if (!CanRenderTextSubtree(svgAnchor, ignoreAttributes))
                    {
                        break;
                    }

                    var anchorStyleSource = CreateAnchorTextStyleSource(svgAnchor);
                    DrawTextNodes(GetContentNodeList(svgAnchor), anchorStyleSource, ref currentX, ref currentY, ref useInitialPosition, ref trimLeadingWhitespace, ref previousEndedWithSpace, viewport, ignoreAttributes, canvas, assetLoader, references, rootGeometryBounds, getElementAddressKey, rotationState, absolutePositionState, contextPaint);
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

                    var isValidFill = SvgScenePaintingService.IsValidFill(svgTextBase);
                    var isValidStroke = SvgScenePaintingService.IsValidStroke(svgTextBase, rootGeometryBounds);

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

                    if (!isValidFill && !isValidStroke)
                    {
                        AdvanceInvisibleTextRun(svgTextBase, text!, xs, ys, dxs, dys, rotations, useInitialPosition, ref currentX, ref currentY, viewport, rootGeometryBounds, assetLoader);
                        useInitialPosition = false;
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                        absolutePositionState?.Consume(codepointCount);
                        break;
                    }

                    if (useInitialPosition &&
                        TryCreatePositionedCodepointPoints(svgTextBase, text!, xs, ys, dxs, dys, currentX, currentY, rootGeometryBounds, assetLoader, rotations, out var positionedPoints))
                    {
                        using var commandSource = PushTextCommandSource(canvas, svgTextBase, getElementAddressKey);
                        var advance = DrawTextPaintOrder(svgTextBase, includeFill: true, includeStroke: true, includeDecorations: true, phase =>
                        {
                            switch (phase)
                            {
                                case TextPaintPhase.Fill:
                                    if (SvgScenePaintingService.IsValidFill(svgTextBase))
                                    {
                                        var fillPaint = SvgScenePaintingService.GetFillPaint(svgTextBase, rootGeometryBounds, assetLoader, ignoreAttributes, contextPaint);
                                        if (fillPaint is not null)
                                        {
                                            return DrawPositionedTextRuns(svgTextBase, text!, positionedPoints, rootGeometryBounds, fillPaint, canvas, assetLoader, rotations);
                                        }
                                    }

                                    break;

                                case TextPaintPhase.Stroke:
                                    if (SvgScenePaintingService.IsValidStroke(svgTextBase, rootGeometryBounds))
                                    {
                                        var strokePaint = SvgScenePaintingService.GetStrokePaint(svgTextBase, rootGeometryBounds, assetLoader, ignoreAttributes, contextPaint);
                                        if (strokePaint is not null)
                                        {
                                            return DrawPositionedTextRuns(svgTextBase, text!, positionedPoints, rootGeometryBounds, strokePaint, canvas, assetLoader, rotations);
                                        }
                                    }

                                    break;

                                case TextPaintPhase.Decorations:
                                    var decorationLayers = ResolveTextDecorationLayers(svgTextBase);
                                    if (decorationLayers.Count > 0)
                                    {
                                        DrawTextDecorations(
                                            decorationLayers,
                                            svgTextBase,
                                            text!,
                                            CreatePositionedCodepointPlacements(svgTextBase, text!, positionedPoints, rotations),
                                            rootGeometryBounds,
                                            ignoreAttributes,
                                            canvas,
                                            assetLoader,
                                            contextPaint);
                                    }

                                    break;
                            }

                            return 0f;
                        });

                        MoveToAfterPositionedRun(svgTextBase, positionedPoints[positionedPoints.Length - 1], advance, out currentX, out currentY);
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
                    DrawTextString(svgTextBase, text!, ref currentX, ref currentY, rootGeometryBounds, ignoreAttributes, canvas, assetLoader, references, getElementAddressKey, rotations, contextPaint);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                    absolutePositionState?.Consume(codepointCount);
                    break;

                case SvgAltGlyph svgAltGlyph:
                    if (!CanRenderTextSubtree(svgAltGlyph, ignoreAttributes) ||
                        !IsEmptyAltGlyph(svgAltGlyph))
                    {
                        break;
                    }

                    var altGlyphFill = SvgScenePaintingService.IsValidFill(svgAltGlyph);
                    var altGlyphStroke = SvgScenePaintingService.IsValidStroke(svgAltGlyph, rootGeometryBounds);
                    if (!altGlyphFill && !altGlyphStroke)
                    {
                        break;
                    }

                    var altGlyphXs = new List<float>();
                    var altGlyphYs = new List<float>();
                    var altGlyphDxs = new List<float>();
                    var altGlyphDys = new List<float>();
                    if (absolutePositionState is null)
                    {
                        GetPositionsX(svgAltGlyph, viewport, assetLoader, altGlyphXs);
                        GetPositionsY(svgAltGlyph, viewport, assetLoader, altGlyphYs);
                    }

                    GetPositionsDX(svgAltGlyph, viewport, assetLoader, altGlyphDxs);
                    GetPositionsDY(svgAltGlyph, viewport, assetLoader, altGlyphDys);
                    var altGlyphResetX = useInitialPosition && altGlyphXs.Count >= 1;
                    var altGlyphResetY = useInitialPosition && altGlyphYs.Count >= 1;
                    var altGlyphX = altGlyphResetX ? altGlyphXs[0] : currentX;
                    var altGlyphY = altGlyphResetY ? altGlyphYs[0] : currentY;
                    var altGlyphDx = useInitialPosition && altGlyphDxs.Count >= 1 ? altGlyphDxs[0] : 0f;
                    var altGlyphDy = useInitialPosition && altGlyphDys.Count >= 1 ? altGlyphDys[0] : 0f;
                    currentX = altGlyphX + altGlyphDx;
                    currentY = altGlyphY + altGlyphDy;
                    ApplyBaselineShiftToResetInitialAxes(svgAltGlyph, viewport, assetLoader, altGlyphResetX, altGlyphResetY, ref currentX, ref currentY);
                    DrawTextString(svgAltGlyph, string.Empty, ref currentX, ref currentY, rootGeometryBounds, ignoreAttributes, canvas, assetLoader, references, getElementAddressKey, rotations: null, contextPaint);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = false;
                    break;

                case SvgTextPath svgTextPath:
                    if (!CanRenderTextSubtree(svgTextPath, ignoreAttributes))
                    {
                        break;
                    }

                    var drewTextPath = DrawTextPath(svgTextPath, ref currentX, ref currentY, useInitialPosition, viewport, ignoreAttributes, canvas, assetLoader, references, getElementAddressKey, contextPaint);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = EndsWithCollapsedSpace(svgTextPath);
                    if (drewTextPath == TextPathRenderResult.MissingGeometry &&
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

                        if (!CanRenderTextSubtree(svgTextRef, ignoreAttributes) ||
                            !IsTextReferenceRenderingEnabled(assetLoader) ||
                            SvgService.HasRecursiveReference(svgTextRef, static e => SvgService.GetEffectiveReferenceUri(e, e.ReferencedElement), new HashSet<Uri>()) ||
                            !TryResolveTextReferenceContent(svgTextRef, out var rawReferencedText))
                        {
                            break;
                        }

                        var referencedText = PrepareResolvedContent(svgTextRef, rawReferencedText!, trimLeadingWhitespace, previousEndedWithSpace);
                        var referencedFill = SvgScenePaintingService.IsValidFill(svgTextRef);
                        var referencedStroke = SvgScenePaintingService.IsValidStroke(svgTextRef, rootGeometryBounds);
                        if (string.IsNullOrEmpty(referencedText))
                        {
                            break;
                        }

                        var referencedCodepointCount = CountCodepoints(referencedText!);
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
                        var referencedRotations = ConsumeRotations(rotationState, referencedText!);

                        if (!referencedFill && !referencedStroke)
                        {
                            AdvanceInvisibleTextRun(svgTextRef, referencedText!, referencedXs, referencedYs, referencedDxs, referencedDys, referencedRotations, useInitialPosition, ref currentX, ref currentY, viewport, rootGeometryBounds, assetLoader);
                            useInitialPosition = false;
                            trimLeadingWhitespace = false;
                            previousEndedWithSpace = referencedText!.EndsWith(" ", StringComparison.Ordinal);
                            absolutePositionState?.Consume(referencedCodepointCount);
                            break;
                        }

                        if (useInitialPosition &&
                            TryCreatePositionedCodepointPoints(svgTextRef, referencedText!, referencedXs, referencedYs, referencedDxs, referencedDys, currentX, currentY, rootGeometryBounds, assetLoader, referencedRotations, out var referencedPoints))
                        {
                            using var commandSource = PushTextCommandSource(canvas, svgTextRef, getElementAddressKey);
                            var advance = DrawTextPaintOrder(svgTextRef, includeFill: true, includeStroke: true, includeDecorations: true, phase =>
                            {
                                switch (phase)
                                {
                                    case TextPaintPhase.Fill:
                                        if (SvgScenePaintingService.IsValidFill(svgTextRef))
                                        {
                                            var fillPaint = SvgScenePaintingService.GetFillPaint(svgTextRef, rootGeometryBounds, assetLoader, ignoreAttributes, contextPaint);
                                            if (fillPaint is not null)
                                            {
                                                return DrawPositionedTextRuns(svgTextRef, referencedText!, referencedPoints, rootGeometryBounds, fillPaint, canvas, assetLoader, referencedRotations);
                                            }
                                        }

                                        break;

                                    case TextPaintPhase.Stroke:
                                        if (SvgScenePaintingService.IsValidStroke(svgTextRef, rootGeometryBounds))
                                        {
                                            var strokePaint = SvgScenePaintingService.GetStrokePaint(svgTextRef, rootGeometryBounds, assetLoader, ignoreAttributes, contextPaint);
                                            if (strokePaint is not null)
                                            {
                                                return DrawPositionedTextRuns(svgTextRef, referencedText!, referencedPoints, rootGeometryBounds, strokePaint, canvas, assetLoader, referencedRotations);
                                            }
                                        }

                                        break;

                                    case TextPaintPhase.Decorations:
                                        var decorationLayers = ResolveTextDecorationLayers(svgTextRef);
                                        if (decorationLayers.Count > 0)
                                        {
                                            DrawTextDecorations(
                                                decorationLayers,
                                                svgTextRef,
                                                referencedText!,
                                                CreatePositionedCodepointPlacements(svgTextRef, referencedText!, referencedPoints, referencedRotations),
                                                rootGeometryBounds,
                                                ignoreAttributes,
                                                canvas,
                                                assetLoader,
                                                contextPaint);
                                        }

                                        break;
                                }

                                return 0f;
                            });

                            MoveToAfterPositionedRun(svgTextRef, referencedPoints[referencedPoints.Length - 1], advance, out currentX, out currentY);
                            useInitialPosition = false;
                            trimLeadingWhitespace = false;
                            previousEndedWithSpace = referencedText!.EndsWith(" ", StringComparison.Ordinal);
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
                        DrawTextString(svgTextRef, referencedText!, ref currentX, ref currentY, rootGeometryBounds, ignoreAttributes, canvas, assetLoader, references, getElementAddressKey, referencedRotations, contextPaint);
                        useInitialPosition = false;
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = referencedText!.EndsWith(" ", StringComparison.Ordinal);
                        absolutePositionState?.Consume(referencedCodepointCount);
                        break;
                    }

                case SvgTextSpan svgTextSpan:
                    if (!CanRenderTextSubtree(svgTextSpan, ignoreAttributes))
                    {
                        break;
                    }

                    var childTrimLeadingWhitespace = trimLeadingWhitespace || previousEndedWithSpace || StartsPositionedTextChunk(svgTextSpan);
                    DrawTextBase(
                        svgTextSpan,
                        ref currentX,
                        ref currentY,
                        viewport,
                        ignoreAttributes,
                        canvas,
                        assetLoader,
                        references,
                        rootGeometryBounds,
                        getElementAddressKey,
                        rotationState,
                        absolutePositionState,
                        childTrimLeadingWhitespace,
                        contextPaint);
                    AdvanceInheritedAbsolutePositionState(absolutePositionState, svgTextSpan, childTrimLeadingWhitespace);
                    AdvanceInheritedRotationState(rotationState, svgTextSpan, childTrimLeadingWhitespace);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = EndsWithCollapsedSpace(svgTextSpan);
                    break;
            }
        }
    }

    private static bool TryDrawWrappedInlineSizeTextLengthLayout(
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
        if (!TryCreateWrappedInlineSizeTextLengthLayout(
                svgTextBase,
                currentX,
                currentY,
                viewport,
                geometryBounds,
                assetLoader,
                trimLeadingWhitespaceAtStart,
                out var layout) ||
            layout is null)
        {
            return false;
        }

        for (var lineIndex = 0; lineIndex < layout.Lines.Count; lineIndex++)
        {
            var line = layout.Lines[lineIndex];
            for (var runIndex = 0; runIndex < line.Runs.Length; runIndex++)
            {
                var run = line.Runs[runIndex];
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
                                    if (!TryDrawPositionedTextBlob(run.StyleSource, run.Text, run.Placements, geometryBounds, fillPaint, canvas, assetLoader))
                                    {
                                        _ = DrawCodepointPlacements(run.StyleSource, run.Text, run.Placements, geometryBounds, fillPaint, canvas, assetLoader);
                                    }
                                }
                            }

                            break;

                        case TextPaintPhase.Stroke:
                            if (SvgScenePaintingService.IsValidStroke(run.StyleSource, geometryBounds))
                            {
                                var strokePaint = SvgScenePaintingService.GetStrokePaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                                if (strokePaint is not null)
                                {
                                    if (!TryDrawPositionedTextBlob(run.StyleSource, run.Text, run.Placements, geometryBounds, strokePaint, canvas, assetLoader))
                                    {
                                        _ = DrawCodepointPlacements(run.StyleSource, run.Text, run.Placements, geometryBounds, strokePaint, canvas, assetLoader);
                                    }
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

        currentX = layout.FinalX;
        currentY = layout.FinalY;
        return true;
    }

    private static bool TryDrawFlattenedTextLengthLayout(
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
        if (!TryCreateFlattenedTextLengthRuns(svgTextBase, currentX, currentY, viewport, geometryBounds, assetLoader, trimLeadingWhitespaceAtStart, out var runs, out var totalAdvance, out var finalY))
        {
            return false;
        }

        for (var i = 0; i < runs.Length; i++)
        {
            var run = runs[i];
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
                                if (!TryDrawPositionedTextBlob(run.StyleSource, run.Text, run.Placements, geometryBounds, fillPaint, canvas, assetLoader))
                                {
                                    _ = DrawCodepointPlacements(run.StyleSource, run.Text, run.Placements, geometryBounds, fillPaint, canvas, assetLoader);
                                }
                            }
                        }

                        break;

                    case TextPaintPhase.Stroke:
                        if (SvgScenePaintingService.IsValidStroke(run.StyleSource, geometryBounds))
                        {
                            var strokePaint = SvgScenePaintingService.GetStrokePaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                            if (strokePaint is not null)
                            {
                                if (!TryDrawPositionedTextBlob(run.StyleSource, run.Text, run.Placements, geometryBounds, strokePaint, canvas, assetLoader))
                                {
                                    _ = DrawCodepointPlacements(run.StyleSource, run.Text, run.Placements, geometryBounds, strokePaint, canvas, assetLoader);
                                }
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

        currentX = ApplyTextAnchor(svgTextBase, currentX, geometryBounds, totalAdvance) + totalAdvance;
        currentY = finalY;
        return true;
    }

    private static bool HasRenderableTextContentBefore(IReadOnlyList<ISvgNode> contentNodes, int index)
    {
        for (var i = index - 1; i >= 0; i--)
        {
            if (contentNodes[i] is SvgTextBase textBase)
            {
                if (CanRenderTextSubtree(textBase) && CountRenderedTextCodepoints(textBase, StartsPositionedTextChunk(textBase)) > 0)
                {
                    return true;
                }

                continue;
            }

            if (!string.IsNullOrWhiteSpace(contentNodes[i].Content))
            {
                return true;
            }
        }

        return false;
    }
}

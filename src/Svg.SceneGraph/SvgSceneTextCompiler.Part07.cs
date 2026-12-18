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

    private static void AppendTextClipPathNodes(
        IEnumerable<ISvgNode> contentNodes,
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        ref bool useInitialPosition,
        ref bool trimLeadingWhitespace,
        ref bool previousEndedWithSpace,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        SKRect rootGeometryBounds,
        SKPath path,
        RotationState? rotationState,
        AbsolutePositionState? absolutePositionState)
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
                    if (!CanRenderTextSubtree(svgAnchor))
                    {
                        break;
                    }

                    var anchorStyleSource = CreateAnchorTextStyleSource(svgAnchor);
                    AppendTextClipPathNodes(GetContentNodeList(svgAnchor), anchorStyleSource, ref currentX, ref currentY, ref useInitialPosition, ref trimLeadingWhitespace, ref previousEndedWithSpace, viewport, assetLoader, rootGeometryBounds, path, rotationState, absolutePositionState);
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
                        TryCreatePositionedCodepointPoints(svgTextBase, text!, xs, ys, dxs, dys, currentX, currentY, rootGeometryBounds, assetLoader, rotations, out var positionedPoints))
                    {
                        AppendPositionedTextStringPath(svgTextBase, text!, positionedPoints, rootGeometryBounds, assetLoader, path, rotations);
                        MeasurePositionedTextStringBounds(svgTextBase, text!, positionedPoints, rootGeometryBounds, assetLoader, rotations, out var positionedAdvance);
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
                    AppendTextStringPath(svgTextBase, text!, currentX, currentY, rootGeometryBounds, assetLoader, path, rotations);
                    MeasureTextStringBounds(svgTextBase, text!, currentX, currentY, rootGeometryBounds, assetLoader, rotations, out var advance);
                    ApplyInlineAdvance(svgTextBase, ref currentX, ref currentY, advance);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                    absolutePositionState?.Consume(codepointCount);
                    break;

                case SvgAltGlyph svgAltGlyph:
                    if (!CanRenderTextSubtree(svgAltGlyph) ||
                        !IsEmptyAltGlyph(svgAltGlyph))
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
                    AppendTextStringPath(svgAltGlyph, string.Empty, currentX, currentY, rootGeometryBounds, assetLoader, path, rotations: null);
                    MeasureTextStringBounds(svgAltGlyph, string.Empty, currentX, currentY, rootGeometryBounds, assetLoader, rotations: null, out var altGlyphAdvance);
                    ApplyInlineAdvance(svgAltGlyph, ref currentX, ref currentY, altGlyphAdvance);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = false;
                    break;

                case SvgTextPath svgTextPath:
                    if (!CanRenderTextSubtree(svgTextPath))
                    {
                        break;
                    }

                    var appendedTextPathClip = AppendTextPathClip(svgTextPath, ref currentX, ref currentY, useInitialPosition, viewport, assetLoader, path);
                    useInitialPosition = false;
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = EndsWithCollapsedSpace(svgTextPath);
                    if (appendedTextPathClip == TextPathRenderResult.MissingGeometry &&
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

                        var referencedClipText = PrepareResolvedContent(svgTextRef, rawReferencedText!, trimLeadingWhitespace, previousEndedWithSpace);
                        if (string.IsNullOrEmpty(referencedClipText))
                        {
                            break;
                        }

                        var referencedCodepointCount = CountCodepoints(referencedClipText!);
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
                        var referencedClipRotations = ConsumeRotations(rotationState, referencedClipText!);

                        if (useInitialPosition &&
                            TryCreatePositionedCodepointPoints(svgTextRef, referencedClipText!, referencedXs, referencedYs, referencedDxs, referencedDys, currentX, currentY, rootGeometryBounds, assetLoader, referencedClipRotations, out var referencedClipPoints))
                        {
                            AppendPositionedTextStringPath(svgTextRef, referencedClipText!, referencedClipPoints, rootGeometryBounds, assetLoader, path, referencedClipRotations);
                            MeasurePositionedTextStringBounds(svgTextRef, referencedClipText!, referencedClipPoints, rootGeometryBounds, assetLoader, referencedClipRotations, out var referencedClipAdvance);
                            MoveToAfterPositionedRun(svgTextRef, referencedClipPoints[referencedClipPoints.Length - 1], referencedClipAdvance, out currentX, out currentY);
                            useInitialPosition = false;
                            trimLeadingWhitespace = false;
                            previousEndedWithSpace = referencedClipText!.EndsWith(" ", StringComparison.Ordinal);
                            absolutePositionState?.Consume(referencedCodepointCount);
                            break;
                        }

                        var referencedClipResetX = useInitialPosition && referencedXs.Count >= 1;
                        var referencedClipResetY = useInitialPosition && referencedYs.Count >= 1;
                        var referencedClipX = referencedClipResetX ? referencedXs[0] : currentX;
                        var referencedClipY = referencedClipResetY ? referencedYs[0] : currentY;
                        var referencedClipDx = useInitialPosition && referencedDxs.Count >= 1 ? referencedDxs[0] : 0f;
                        var referencedClipDy = useInitialPosition && referencedDys.Count >= 1 ? referencedDys[0] : 0f;
                        currentX = referencedClipX + referencedClipDx;
                        currentY = referencedClipY + referencedClipDy;
                        ApplyBaselineShiftToResetInitialAxes(svgTextRef, viewport, assetLoader, referencedClipResetX, referencedClipResetY, ref currentX, ref currentY);
                        AppendTextStringPath(svgTextRef, referencedClipText!, currentX, currentY, rootGeometryBounds, assetLoader, path, referencedClipRotations);
                        MeasureTextStringBounds(svgTextRef, referencedClipText!, currentX, currentY, rootGeometryBounds, assetLoader, referencedClipRotations, out var referencedClipStringAdvance);
                        ApplyInlineAdvance(svgTextRef, ref currentX, ref currentY, referencedClipStringAdvance);
                        useInitialPosition = false;
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = referencedClipText!.EndsWith(" ", StringComparison.Ordinal);
                        absolutePositionState?.Consume(referencedCodepointCount);
                        break;
                    }

                case SvgTextSpan svgTextSpan:
                    if (!CanRenderTextSubtree(svgTextSpan))
                    {
                        break;
                    }

                    var childTrimLeadingWhitespace = trimLeadingWhitespace || previousEndedWithSpace || StartsPositionedTextChunk(svgTextSpan);
                    AppendTextClipPathBase(
                        svgTextSpan,
                        ref currentX,
                        ref currentY,
                        viewport,
                        assetLoader,
                        rootGeometryBounds,
                        path,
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

    private static void AppendTextClipPathBase(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        SKRect rootGeometryBounds,
        SKPath path,
        RotationState? inheritedRotationState,
        AbsolutePositionState? inheritedAbsolutePositionState,
        bool trimLeadingWhitespaceAtStart)
    {
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        var localCurrentX = currentX + baselineShift.X;
        var localCurrentY = currentY + baselineShift.Y;
        var rotationState = ResolveRotationState(svgTextBase, inheritedRotationState);
        var absolutePositionState = ResolveAbsolutePositionState(svgTextBase, inheritedAbsolutePositionState, viewport);

        if (inheritedRotationState is null &&
            inheritedAbsolutePositionState is null &&
            TryAppendSequentialTextRunsClipPath(svgTextBase, ref localCurrentX, ref localCurrentY, viewport, rootGeometryBounds, assetLoader, path, trimLeadingWhitespaceAtStart))
        {
            currentX = localCurrentX - baselineShift.X;
            currentY = localCurrentY - baselineShift.Y;
            return;
        }

        var useInitialPosition = true;
        var trimLeadingWhitespace = trimLeadingWhitespaceAtStart;
        var previousEndedWithSpace = false;
        AppendTextClipPathNodes(
            GetContentNodeList(svgTextBase),
            svgTextBase,
            ref localCurrentX,
            ref localCurrentY,
            ref useInitialPosition,
            ref trimLeadingWhitespace,
            ref previousEndedWithSpace,
            viewport,
            assetLoader,
            rootGeometryBounds,
            path,
            rotationState,
            absolutePositionState);
        currentX = localCurrentX - baselineShift.X;
        currentY = localCurrentY - baselineShift.Y;
    }
    /// <summary>
    /// Advances the text cursor over a run that has neither a valid fill nor a valid stroke.
    /// SVG 1.1 §10.5: invisible glyphs still take part in text layout, so the following runs
    /// must be placed after them (as <see cref="MeasureTextNodes"/> does).
    /// </summary>
    private static void AdvanceInvisibleTextRun(
        SvgTextBase svgTextBase,
        string text,
        List<float> xs,
        List<float> ys,
        List<float> dxs,
        List<float> dys,
        float[]? rotations,
        bool useInitialPosition,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        SKRect rootGeometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (useInitialPosition &&
            TryCreatePositionedCodepointPoints(svgTextBase, text, xs, ys, dxs, dys, currentX, currentY, rootGeometryBounds, assetLoader, rotations, out var positionedPoints))
        {
            _ = MeasurePositionedTextStringBounds(svgTextBase, text, positionedPoints, viewport, assetLoader, rotations, out var positionedAdvance);
            MoveToAfterPositionedRun(svgTextBase, positionedPoints[positionedPoints.Length - 1], positionedAdvance, out currentX, out currentY);
            return;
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
        _ = MeasureTextStringBounds(svgTextBase, text, currentX, currentY, viewport, assetLoader, rotations, out var advance);
        ApplyInlineAdvance(svgTextBase, ref currentX, ref currentY, advance);
    }
}

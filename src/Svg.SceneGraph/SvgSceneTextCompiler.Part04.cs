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

    private static bool TryResolveSequentialCompileRuns(
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out List<ResolvedSequentialCompileRun> resolvedRuns)
    {
        resolvedRuns = new List<ResolvedSequentialCompileRun>(runs.Count);
        for (var i = 0; i < runs.Count; i++)
        {
            if (!TryResolveSequentialCompileRun(runs[i], geometryBounds, assetLoader, out var resolvedRun))
            {
                resolvedRuns.Clear();
                return false;
            }

            resolvedRuns.Add(resolvedRun);
        }

        return resolvedRuns.Count > 0;
    }

    private static bool TryResolveSequentialCompileRun(
        SequentialTextRun run,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out ResolvedSequentialCompileRun resolvedRun)
    {
        resolvedRun = default;
        var lineStats = MeasureLineStats(run.StyleSource, run.Text, geometryBounds, assetLoader);
        if (!lineStats.UsesResolvedRunTypeface ||
            string.IsNullOrEmpty(lineStats.DrawText))
        {
            return false;
        }

        resolvedRun = new ResolvedSequentialCompileRun(
            run.StyleSource,
            lineStats.DrawText,
            lineStats.Typeface,
            lineStats.Advance,
            lineStats.RelativeBounds);
        return true;
    }

    private static void DrawResolvedSequentialCompileRuns(
        IReadOnlyList<ResolvedSequentialCompileRun> resolvedRuns,
        float startX,
        float startY,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        var currentX = startX;
        var currentY = startY;
        for (var i = 0; i < resolvedRuns.Count; i++)
        {
            var run = resolvedRuns[i];
            using var commandSource = PushTextCommandSource(canvas, run.StyleSource, getElementAddressKey);
            if (CanDrawResolvedSequentialCompileRunFillOnly(run.StyleSource, geometryBounds))
            {
                DrawResolvedSequentialCompileRunFill(run, currentX, currentY, geometryBounds, ignoreAttributes, canvas, assetLoader, contextPaint);
                ApplyInlineAdvance(run.StyleSource, ref currentX, ref currentY, run.Advance);
                continue;
            }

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
                                PaintingService.SetPaintText(run.StyleSource, geometryBounds, fillPaint, run.Typeface);
                                fillPaint.TextAlign = SKTextAlign.Left;
                                canvas.DrawText(run.DrawText, currentX, currentY, fillPaint);
                            }
                        }

                        break;

                    case TextPaintPhase.Stroke:
                        if (SvgScenePaintingService.IsValidStroke(run.StyleSource, geometryBounds))
                        {
                            var strokePaint = SvgScenePaintingService.GetStrokePaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                            if (strokePaint is not null)
                            {
                                PaintingService.SetPaintText(run.StyleSource, geometryBounds, strokePaint, run.Typeface);
                                strokePaint.TextAlign = SKTextAlign.Left;
                                canvas.DrawText(run.DrawText, currentX, currentY, strokePaint);
                            }
                        }

                        break;

                    case TextPaintPhase.Decorations:
                        DrawResolvedTextDecorations(
                            run.StyleSource,
                            run.DrawText,
                            currentX,
                            currentY,
                            geometryBounds,
                            ignoreAttributes,
                            canvas,
                            assetLoader,
                            rotations: null,
                            forceLeftAlign: true,
                            contextPaint);
                        break;
                }

                return 0f;
            });

            ApplyInlineAdvance(run.StyleSource, ref currentX, ref currentY, run.Advance);
        }
    }

    private static bool CanDrawResolvedSequentialCompileRunFillOnly(SvgTextBase svgTextBase, SKRect geometryBounds)
    {
        return !SvgScenePaintingService.IsValidStroke(svgTextBase, geometryBounds) &&
               !HasTextDecorationLayers(svgTextBase);
    }

    private static void DrawResolvedSequentialCompileRunFill(
        ResolvedSequentialCompileRun run,
        float x,
        float y,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        SvgSceneContextPaint? contextPaint)
    {
        var fillPaint = SvgScenePaintingService.GetFillPaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
        if (fillPaint is null)
        {
            return;
        }

        PaintingService.SetPaintText(run.StyleSource, geometryBounds, fillPaint, run.Typeface);
        fillPaint.TextAlign = SKTextAlign.Left;
        canvas.DrawText(run.DrawText, x, y, fillPaint);
    }

    private static bool TryResolveAlignedSequentialCompileRuns(
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out List<AlignedSequentialCompileRun> resolvedRuns,
        out float totalAdvance)
    {
        resolvedRuns = new List<AlignedSequentialCompileRun>(runs.Count);
        totalAdvance = 0f;

        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            if (!CanUseAlignedSequentialCompileRun(run, geometryBounds, assetLoader) ||
                !TryCreateAlignedCodepointPlacements(
                    run.StyleSource,
                    run.Text,
                    anchorX: 0f,
                    anchorY: 0f,
                    geometryBounds,
                    SKTextAlign.Left,
                    assetLoader,
                    explicitRotations: null,
                    out var placements,
                    out var runAdvance,
                    out var codepoints,
                    out _))
            {
                resolvedRuns.Clear();
                totalAdvance = 0f;
                return false;
            }

            if (codepoints is null)
            {
                resolvedRuns.Clear();
                totalAdvance = 0f;
                return false;
            }

            var boundaryAdvance = GetSequentialRunBoundaryAdvance(runs, i, geometryBounds);
            resolvedRuns.Add(new AlignedSequentialCompileRun(
                run.StyleSource,
                run.Text,
                placements,
                codepoints,
                runAdvance,
                boundaryAdvance));
            totalAdvance += runAdvance + boundaryAdvance;
        }

        return resolvedRuns.Count > 0 && totalAdvance > 0f;
    }

    private static bool TryResolveSimpleAlignedSpacingSequentialCompileRuns(
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out List<SimplePositionedSequentialCompileRun> resolvedRuns,
        out float totalAdvance)
    {
        resolvedRuns = new List<SimplePositionedSequentialCompileRun>(runs.Count);
        totalAdvance = 0f;

        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            if (!TryCreateSimpleAlignedSpacingSequentialCompileRun(run, geometryBounds, assetLoader, out var resolvedRun))
            {
                resolvedRuns.Clear();
                totalAdvance = 0f;
                return false;
            }

            var boundaryAdvance = GetSequentialRunBoundaryAdvance(runs, i, geometryBounds);
            resolvedRun = resolvedRun with { BoundaryAdvance = boundaryAdvance };
            resolvedRuns.Add(resolvedRun);
            totalAdvance += resolvedRun.Advance + boundaryAdvance;
        }

        return resolvedRuns.Count > 0 && totalAdvance > 0f;
    }

    private static bool TryCreateSimpleAlignedTextLengthSpacingSequentialCompileRun(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out SimplePositionedSequentialCompileRun resolvedRun)
    {
        resolvedRun = default;
        if (runs.Count != 1)
        {
            return false;
        }

        var run = runs[0];
        var styleSource = run.StyleSource;
        var text = run.Text;
        if (!CanUseSimpleAlignedTextLengthSpacingSequentialCompileRun(svgTextBase, run, geometryBounds, assetLoader))
        {
            return false;
        }

        if (!TryGetOwnTextLength(svgTextBase, geometryBounds, isVertical: false, out var specifiedLength) ||
            specifiedLength <= TextLengthTolerance)
        {
            return false;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count < 2 || codepoints.Count != text.Length)
        {
            return false;
        }

        var paint = CreateTextMetricsPaint(styleSource, geometryBounds);
        paint.TextAlign = SKTextAlign.Left;
        if (!TryCreateSingleSpanShapingPaint(text, paint, assetLoader, out var shapingPaint) ||
            shapingPaint.Typeface is null ||
            !TryGetRenderedTextLocalBounds(text, shapingPaint, assetLoader, out var localBounds) ||
            localBounds.IsEmpty)
        {
            return false;
        }

        var naturalAdvances = MeasureNaturalCodepointAdvances(styleSource, text, codepoints, geometryBounds, assetLoader);
        if (naturalAdvances.Length != codepoints.Count)
        {
            return false;
        }

        var naturalLength = 0f;
        for (var i = 0; i < naturalAdvances.Length; i++)
        {
            var advance = naturalAdvances[i];
            if (!IsFinitePositionedTextBlobCoordinate(advance) || advance < 0f)
            {
                return false;
            }

            naturalLength += advance;
        }

        if (naturalLength <= TextLengthTolerance ||
            Math.Abs(naturalLength - specifiedLength) <= TextLengthTolerance)
        {
            return false;
        }

        var gapCount = codepoints.Count - 1;
        var extraGapAdvance = (specifiedLength - naturalLength) / gapCount;
        if (!IsFinitePositionedTextBlobCoordinate(extraGapAdvance))
        {
            return false;
        }

        var points = new SKPoint[codepoints.Count];
        var currentX = 0f;
        for (var i = 0; i < codepoints.Count; i++)
        {
            points[i] = new SKPoint(currentX, 0f);
            if (i >= codepoints.Count - 1)
            {
                continue;
            }

            var clusterAdvance = naturalAdvances[i] + extraGapAdvance;
            if (!IsFinitePositionedTextBlobCoordinate(clusterAdvance) || clusterAdvance < 0f)
            {
                return false;
            }

            currentX += clusterAdvance;
        }

        var finalAdvance = currentX + naturalAdvances[naturalAdvances.Length - 1];
        if (!IsFinitePositionedTextBlobCoordinate(finalAdvance) ||
            Math.Abs(finalAdvance - specifiedLength) > TextLengthTolerance)
        {
            return false;
        }

        var insertedSpacing = extraGapAdvance * gapCount;
        var relativeBounds = new SKRect(
            localBounds.Left,
            localBounds.Top,
            localBounds.Right + Math.Max(0f, insertedSpacing),
            localBounds.Bottom);
        if (relativeBounds.IsEmpty)
        {
            return false;
        }

        resolvedRun = new SimplePositionedSequentialCompileRun(
            styleSource,
            text,
            points,
            shapingPaint.Typeface,
            relativeBounds,
            specifiedLength,
            BoundaryAdvance: 0f);
        return true;
    }

    private static bool TryCreateSimpleScaledTextLengthSequentialCompileRun(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out SimpleScaledTextLengthSequentialCompileRun resolvedRun)
    {
        resolvedRun = default;
        if (runs.Count != 1)
        {
            return false;
        }

        var run = runs[0];
        var styleSource = run.StyleSource;
        var text = run.Text;
        if (!CanUseSimpleScaledTextLengthSequentialCompileRun(svgTextBase, run, geometryBounds, assetLoader) ||
            !TryGetOwnTextLength(svgTextBase, geometryBounds, isVertical: false, out var specifiedLength) ||
            specifiedLength <= TextLengthTolerance)
        {
            return false;
        }

        var naturalAdvance = MeasureNaturalTextAdvanceHorizontal(styleSource, text, geometryBounds, assetLoader);
        if (naturalAdvance <= TextLengthTolerance ||
            Math.Abs(naturalAdvance - specifiedLength) <= TextLengthTolerance)
        {
            return false;
        }

        var scaleX = specifiedLength / naturalAdvance;
        if (!IsFinitePositionedTextBlobCoordinate(scaleX) || scaleX <= 0f)
        {
            return false;
        }

        var paint = CreateTextMetricsPaint(styleSource, geometryBounds);
        paint.TextAlign = SKTextAlign.Left;
        if (!TryCreateSingleSpanShapingPaint(text, paint, assetLoader, out var shapingPaint) ||
            shapingPaint.Typeface is null ||
            !TryGetRenderedTextLocalBounds(text, shapingPaint, assetLoader, out var localBounds) ||
            localBounds.IsEmpty)
        {
            return false;
        }

        var relativeBounds = CreateScaledTextLengthRelativeBounds(localBounds, specifiedLength, scaleX);
        if (relativeBounds.IsEmpty)
        {
            return false;
        }

        resolvedRun = new SimpleScaledTextLengthSequentialCompileRun(
            styleSource,
            text,
            shapingPaint.Typeface,
            scaleX,
            relativeBounds,
            specifiedLength);
        return true;
    }

    private static bool CanUseSimpleScaledTextLengthSequentialCompileRun(
        SvgTextBase lengthSource,
        SequentialTextRun run,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var styleSource = run.StyleSource;
        if (!ReferenceEquals(styleSource, lengthSource) ||
            styleSource is SvgAltGlyph ||
            string.IsNullOrEmpty(run.Text) ||
            !IsSimpleAsciiSequentialCompileText(run.Text) ||
            IsVerticalWritingMode(styleSource) ||
            HasMultipleTextPositionValues(styleSource) ||
            HasRotateValues(styleSource) ||
            HasInheritedRotateValues(styleSource) ||
            HasNonBaselineShift(styleSource) ||
            GetOwnLengthAdjust(lengthSource) != SvgTextLengthAdjust.SpacingAndGlyphs ||
            ResolveTextDecorationLayers(styleSource).Count > 0 ||
            HasEffectiveSpacingAdjustments(styleSource, run.Text) ||
            RequiresSyntheticSmallCaps(styleSource, run.Text) ||
            ShouldUseBrowserCompatibleRunTypeface(styleSource, run.Text) ||
            ContainsMixedStrongDirections(run.Text) ||
            HasCustomTextOpenTypePaintProperty(styleSource) ||
            !TryResolveSimpleTextMetricsFontSize(styleSource, geometryBounds, out _) ||
            !HasSupportedAlignedSequentialCompileTextLength(lengthSource))
        {
            return false;
        }

        return CanUseSkiaTextMetrics(styleSource, run.Text, geometryBounds, assetLoader);
    }

    private static SKRect CreateScaledTextLengthRelativeBounds(SKRect localBounds, float specifiedLength, float scaleX)
    {
        var scaledLeft = localBounds.Left * scaleX;
        var scaledRight = localBounds.Right * scaleX;
        return new SKRect(
            Math.Min(scaledLeft, 0f),
            localBounds.Top,
            Math.Max(scaledRight, specifiedLength),
            localBounds.Bottom);
    }

    private static bool CanUseSimpleAlignedTextLengthSpacingSequentialCompileRun(
        SvgTextBase lengthSource,
        SequentialTextRun run,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var styleSource = run.StyleSource;
        if (styleSource is SvgAltGlyph ||
            string.IsNullOrEmpty(run.Text) ||
            !IsSimpleAsciiSequentialCompileText(run.Text) ||
            IsVerticalWritingMode(styleSource) ||
            HasRotateValues(styleSource) ||
            HasInheritedRotateValues(styleSource) ||
            HasNonBaselineShift(styleSource) ||
            (!ReferenceEquals(styleSource, lengthSource) && HasOwnTextLengthAdjustment(styleSource)) ||
            GetOwnLengthAdjust(lengthSource) != SvgTextLengthAdjust.Spacing ||
            ResolveTextDecorationLayers(styleSource).Count > 0 ||
            HasEffectiveSpacingAdjustments(styleSource, run.Text) ||
            RequiresSyntheticSmallCaps(styleSource, run.Text) ||
            ContainsMixedStrongDirections(run.Text) ||
            HasCustomTextOpenTypePaintProperty(styleSource) ||
            !TryResolveSimpleTextMetricsFontSize(styleSource, geometryBounds, out _) ||
            !HasSupportedAlignedSequentialCompileTextLength(lengthSource))
        {
            return false;
        }

        return CanUseSkiaTextMetrics(styleSource, run.Text, geometryBounds, assetLoader);
    }
}

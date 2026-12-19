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

    private static bool TryCreateSimpleAlignedSpacingSequentialCompileRun(
        SequentialTextRun run,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out SimplePositionedSequentialCompileRun resolvedRun)
    {
        resolvedRun = default;
        var styleSource = run.StyleSource;
        var text = run.Text;
        if (!CanUseSimpleAlignedSpacingSequentialCompileRun(run, geometryBounds, assetLoader))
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

        var letterSpacingUnit = styleSource.LetterSpacing;
        var wordSpacingUnit = styleSource.WordSpacing;
        var hasLetterSpacingAdjustment = HasSpacingAdjustment(letterSpacingUnit) && !SuppressesLetterSpacingForRun(codepoints);
        var hasWordSpacingAdjustment = HasSpacingAdjustment(wordSpacingUnit);
        var fixedLetterSpacing = hasLetterSpacingAdjustment
            ? letterSpacingUnit.ToDeviceValue(UnitRenderingType.Horizontal, styleSource, geometryBounds)
            : 0f;
        var fixedWordSpacing = hasWordSpacingAdjustment
            ? wordSpacingUnit.ToDeviceValue(UnitRenderingType.Horizontal, styleSource, geometryBounds)
            : 0f;

        if (fixedLetterSpacing < 0f || fixedWordSpacing < 0f)
        {
            return false;
        }

        var points = new SKPoint[codepoints.Count];
        var currentX = 0f;
        var currentY = 0f;
        var insertedSpacing = 0f;
        for (var i = 0; i < codepoints.Count; i++)
        {
            points[i] = new SKPoint(currentX, currentY);
            if (i >= codepoints.Count - 1)
            {
                continue;
            }

            var clusterAdvance = naturalAdvances[i];
            if (hasLetterSpacingAdjustment && SupportsLetterSpacing(codepoints[i]))
            {
                clusterAdvance += fixedLetterSpacing;
                insertedSpacing += fixedLetterSpacing;
            }

            if (hasWordSpacingAdjustment && IsWhitespaceCodepoint(codepoints[i]))
            {
                clusterAdvance += fixedWordSpacing;
                insertedSpacing += fixedWordSpacing;
            }

            if (!IsFinitePositionedTextBlobCoordinate(clusterAdvance) || clusterAdvance < 0f)
            {
                return false;
            }

            currentX += clusterAdvance;
        }

        var lastAdvance = naturalAdvances[naturalAdvances.Length - 1];
        if (!IsFinitePositionedTextBlobCoordinate(lastAdvance) || lastAdvance < 0f)
        {
            return false;
        }

        var totalAdvance = currentX + lastAdvance;
        if (!IsFinitePositionedTextBlobCoordinate(totalAdvance) || totalAdvance <= 0f)
        {
            return false;
        }

        var relativeBounds = new SKRect(
            localBounds.Left,
            localBounds.Top,
            localBounds.Right + insertedSpacing,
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
            totalAdvance,
            BoundaryAdvance: 0f);
        return true;
    }

    private static bool CanUseSimpleAlignedSpacingSequentialCompileRun(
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
            HasOwnTextLengthAdjustment(styleSource) ||
            ResolveTextDecorationLayers(styleSource).Count > 0 ||
            RequiresSyntheticSmallCaps(styleSource, run.Text) ||
            ContainsMixedStrongDirections(run.Text) ||
            HasCustomTextOpenTypePaintProperty(styleSource) ||
            !TryResolveSimpleTextMetricsFontSize(styleSource, geometryBounds, out _) ||
            !HasSupportedAlignedSequentialCompileSpacing(styleSource, run.Text))
        {
            return false;
        }

        if ((HasSpacingAdjustment(styleSource.LetterSpacing) && styleSource.LetterSpacing.Type == SvgUnitType.Percentage) ||
            (HasSpacingAdjustment(styleSource.WordSpacing) && styleSource.WordSpacing.Type == SvgUnitType.Percentage))
        {
            return false;
        }

        return CanUseSkiaTextMetrics(styleSource, run.Text, geometryBounds, assetLoader);
    }

    private static bool CanUseAlignedSequentialCompileRun(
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
            ResolveTextDecorationLayers(styleSource).Count > 0 ||
            RequiresSyntheticSmallCaps(styleSource, run.Text) ||
            ContainsMixedStrongDirections(run.Text) ||
            HasCustomTextOpenTypePaintProperty(styleSource) ||
            !TryResolveSimpleTextMetricsFontSize(styleSource, geometryBounds, out _))
        {
            return false;
        }

        var hasTextLengthAdjustment = HasSupportedAlignedSequentialCompileTextLength(styleSource);
        if (!HasSupportedAlignedSequentialCompileSpacing(styleSource, run.Text) &&
            !hasTextLengthAdjustment)
        {
            return false;
        }

        return CanUseSkiaTextMetrics(styleSource, run.Text, geometryBounds, assetLoader);
    }

    private static bool HasSupportedAlignedSequentialCompileSpacing(SvgTextBase styleSource, string text)
    {
        var hasLetterSpacing = HasSpacingAdjustment(styleSource.LetterSpacing);
        var hasWordSpacing = HasSpacingAdjustment(styleSource.WordSpacing);
        if (!hasLetterSpacing && !hasWordSpacing)
        {
            return false;
        }

        if ((hasLetterSpacing && styleSource.LetterSpacing.Type == SvgUnitType.Percentage) ||
            (hasWordSpacing && styleSource.WordSpacing.Type == SvgUnitType.Percentage))
        {
            return false;
        }

        return HasEffectiveSpacingAdjustments(styleSource, text);
    }

    private static bool HasSupportedAlignedSequentialCompileTextLength(SvgTextBase styleSource)
    {
        if (!HasOwnTextLengthAdjustment(styleSource))
        {
            return false;
        }

        return styleSource.TextLength.Type is not SvgUnitType.Percentage
            and not SvgUnitType.Em
            and not SvgUnitType.Ex;
    }

    private static void OffsetCodepointPlacements(
        PositionedCodepointPlacement[] placements,
        float offsetX,
        float offsetY)
    {
        if (placements.Length == 0 ||
            (Math.Abs(offsetX) <= 0.001f && Math.Abs(offsetY) <= 0.001f))
        {
            return;
        }

        for (var i = 0; i < placements.Length; i++)
        {
            var placement = placements[i];
            placements[i] = new PositionedCodepointPlacement(
                new SKPoint(placement.Point.X + offsetX, placement.Point.Y + offsetY),
                placement.RotationDegrees,
                placement.ScaleX,
                placement.ScaleOriginX + offsetX,
                placement.InlineOffset);
        }
    }

    private static void OffsetPositionedTextBlobPoints(
        SKPoint[] points,
        float offsetX,
        float offsetY)
    {
        if (points.Length == 0 ||
            (Math.Abs(offsetX) <= 0.001f && Math.Abs(offsetY) <= 0.001f))
        {
            return;
        }

        for (var i = 0; i < points.Length; i++)
        {
            points[i] = new SKPoint(points[i].X + offsetX, points[i].Y + offsetY);
        }
    }

    private static void DrawResolvedAlignedSequentialCompileRuns(
        IReadOnlyList<AlignedSequentialCompileRun> resolvedRuns,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        for (var i = 0; i < resolvedRuns.Count; i++)
        {
            var run = resolvedRuns[i];
            using var commandSource = PushTextCommandSource(canvas, run.StyleSource, getElementAddressKey);
            _ = DrawTextPaintOrder(run.StyleSource, includeFill: true, includeStroke: true, includeDecorations: false, phase =>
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
                }

                return 0f;
            });
        }
    }

    private static void DrawResolvedSimpleAlignedSpacingSequentialCompileRuns(
        IReadOnlyList<SimplePositionedSequentialCompileRun> resolvedRuns,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        for (var i = 0; i < resolvedRuns.Count; i++)
        {
            DrawResolvedSimpleAlignedSpacingSequentialCompileRun(resolvedRuns[i], geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, contextPaint);
        }
    }

    private static void DrawResolvedSimpleAlignedSpacingSequentialCompileRun(
        SimplePositionedSequentialCompileRun run,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        using var commandSource = PushTextCommandSource(canvas, run.StyleSource, getElementAddressKey);
        SKTextBlob? textBlob = null;
        _ = DrawTextPaintOrder(run.StyleSource, includeFill: true, includeStroke: true, includeDecorations: false, phase =>
        {
            switch (phase)
            {
                case TextPaintPhase.Fill:
                    if (SvgScenePaintingService.IsValidFill(run.StyleSource))
                    {
                        var fillPaint = SvgScenePaintingService.GetFillPaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                        if (fillPaint is not null)
                        {
                            DrawSimplePositionedTextBlob(run, geometryBounds, fillPaint, canvas, ref textBlob);
                        }
                    }

                    break;

                case TextPaintPhase.Stroke:
                    if (SvgScenePaintingService.IsValidStroke(run.StyleSource, geometryBounds))
                    {
                        var strokePaint = SvgScenePaintingService.GetStrokePaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                        if (strokePaint is not null)
                        {
                            DrawSimplePositionedTextBlob(run, geometryBounds, strokePaint, canvas, ref textBlob);
                        }
                    }

                    break;
            }

            return 0f;
        });
    }

    private static void DrawResolvedSimpleScaledTextLengthSequentialCompileRun(
        SimpleScaledTextLengthSequentialCompileRun run,
        float drawX,
        float drawY,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        using var commandSource = PushTextCommandSource(canvas, run.StyleSource, getElementAddressKey);
        _ = DrawTextPaintOrder(run.StyleSource, includeFill: true, includeStroke: true, includeDecorations: false, phase =>
        {
            switch (phase)
            {
                case TextPaintPhase.Fill:
                    if (SvgScenePaintingService.IsValidFill(run.StyleSource))
                    {
                        var fillPaint = SvgScenePaintingService.GetFillPaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                        if (fillPaint is not null)
                        {
                            DrawSimpleScaledTextLengthRun(run, drawX, drawY, geometryBounds, fillPaint, canvas);
                        }
                    }

                    break;

                case TextPaintPhase.Stroke:
                    if (SvgScenePaintingService.IsValidStroke(run.StyleSource, geometryBounds))
                    {
                        var strokePaint = SvgScenePaintingService.GetStrokePaint(run.StyleSource, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                        if (strokePaint is not null)
                        {
                            DrawSimpleScaledTextLengthRun(run, drawX, drawY, geometryBounds, strokePaint, canvas);
                        }
                    }

                    break;
            }

            return 0f;
        });
    }

    private static void DrawSimplePositionedTextBlob(
        SimplePositionedSequentialCompileRun run,
        SKRect geometryBounds,
        SKPaint paint,
        SKCanvas canvas,
        ref SKTextBlob? textBlob)
    {
        PaintingService.SetPaintText(run.StyleSource, geometryBounds, paint, run.Typeface);
        paint.TextAlign = SKTextAlign.Left;

        if (textBlob is null)
        {
            var font = new SKFont(run.Typeface, paint.TextSize)
            {
                Subpixel = paint.SubpixelText,
                Edging = paint.LcdRenderText ? SKFontEdging.SubpixelAntialias : SKFontEdging.Antialias
            };
            textBlob = SKTextBlob.CreatePositioned(run.Text, font, run.Points);
        }

        canvas.DrawText(textBlob, 0f, 0f, paint);
    }

    private static void DrawSimpleScaledTextLengthRun(
        SimpleScaledTextLengthSequentialCompileRun run,
        float drawX,
        float drawY,
        SKRect geometryBounds,
        SKPaint paint,
        SKCanvas canvas)
    {
        PaintingService.SetPaintText(run.StyleSource, geometryBounds, paint, run.Typeface);
        paint.TextAlign = SKTextAlign.Left;

        var font = new SKFont(run.Typeface, paint.TextSize, run.ScaleX)
        {
            Subpixel = paint.SubpixelText,
            Edging = paint.LcdRenderText ? SKFontEdging.SubpixelAntialias : SKFontEdging.Antialias
        };
        canvas.DrawText(run.Text, drawX, drawY, SKTextAlign.Left, font, paint);
    }

    private static bool TryDrawPositionedTextBlob(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKRect geometryBounds,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader)
    {
        if (string.IsNullOrEmpty(text) ||
            placements.Length == 0 ||
            placements.Length != text.Length ||
            !IsSimpleAsciiSequentialCompileText(text) ||
            RequiresSyntheticSmallCaps(svgTextBase, text))
        {
            return false;
        }

        var scaleX = placements[0].ScaleX;
        var scaleOriginX = placements[0].ScaleOriginX;
        if (!IsFinitePositionedTextBlobCoordinate(scaleX) ||
            scaleX <= 0f ||
            !IsFinitePositionedTextBlobCoordinate(scaleOriginX))
        {
            return false;
        }

        var useFontScale = !NearlyEquals(scaleX, 1f);
        var points = new SKPoint[placements.Length];
        for (var i = 0; i < placements.Length; i++)
        {
            var placement = placements[i];
            if (placement.RotationDegrees != 0f ||
                !NearlyEquals(placement.ScaleX, scaleX) ||
                !NearlyEquals(placement.ScaleOriginX, scaleOriginX) ||
                !IsFinitePositionedTextBlobCoordinate(placement.Point.X) ||
                !IsFinitePositionedTextBlobCoordinate(placement.Point.Y))
            {
                return false;
            }

            points[i] = useFontScale
                ? new SKPoint(scaleOriginX + ((placement.Point.X - scaleOriginX) * scaleX), placement.Point.Y)
                : placement.Point;
        }

        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;

        if (!CanUseSkiaTextMetrics(svgTextBase, text, paint, assetLoader))
        {
            return false;
        }

        if (!TryCreateSingleRunShapingPaint(text, paint, assetLoader, out var blobPaint) ||
            blobPaint.Typeface is null)
        {
            return false;
        }

        var font = new SKFont(blobPaint.Typeface, blobPaint.TextSize, scaleX)
        {
            Subpixel = blobPaint.SubpixelText,
            Edging = blobPaint.LcdRenderText ? SKFontEdging.SubpixelAntialias : SKFontEdging.Antialias
        };

        var textBlob = SKTextBlob.CreatePositioned(text, font, points);
        canvas.DrawText(textBlob, 0f, 0f, blobPaint);
        return true;
    }
}

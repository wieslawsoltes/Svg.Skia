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

    private static bool TryDrawSimpleScaledTextLengthRun(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect geometryBounds,
        SKTextAlign textAlign,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        float[]? rotations,
        out float advance)
    {
        advance = 0f;
        if (string.IsNullOrEmpty(text) ||
            rotations is { Length: > 0 } ||
            !IsSimpleAsciiSequentialCompileText(text) ||
            IsVerticalWritingMode(svgTextBase) ||
            HasMultipleTextPositionValues(svgTextBase) ||
            HasEffectiveSpacingAdjustments(svgTextBase, text) ||
            GetOwnLengthAdjust(svgTextBase) != SvgTextLengthAdjust.SpacingAndGlyphs ||
            RequiresSyntheticSmallCaps(svgTextBase, text) ||
            ShouldUseBrowserCompatibleRunTypeface(svgTextBase, text) ||
            !TryGetOwnTextLength(svgTextBase, geometryBounds, isVertical: false, out var specifiedLength))
        {
            return false;
        }

        var naturalAdvance = MeasureNaturalTextAdvanceHorizontal(svgTextBase, text, geometryBounds, assetLoader);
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

        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;

        if (!CanUseSkiaTextMetrics(svgTextBase, text, paint, assetLoader))
        {
            return false;
        }

        if (!TryCreateSingleSpanShapingPaint(text, paint, assetLoader, out var runPaint) ||
            runPaint.Typeface is null)
        {
            return false;
        }

        var font = new SKFont(runPaint.Typeface, runPaint.TextSize, scaleX)
        {
            Subpixel = runPaint.SubpixelText,
            Edging = runPaint.LcdRenderText ? SKFontEdging.SubpixelAntialias : SKFontEdging.Antialias
        };
        var drawX = GetAlignedStartCoordinate(anchorX, specifiedLength, textAlign);
        canvas.DrawText(text, drawX, anchorY, SKTextAlign.Left, font, runPaint);
        advance = specifiedLength;
        return true;
    }

    private static bool IsFinitePositionedTextBlobCoordinate(float value)
        => !float.IsNaN(value) && !float.IsInfinity(value);

    private static SKRect OffsetRect(SKRect rect, float x, float y)
    {
        return new SKRect(rect.Left + x, rect.Top + y, rect.Right + x, rect.Bottom + y);
    }


    private static SKRect EstimateGeometryBounds(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader)
    {
        var x = svgTextBase.X.Count >= 1 ? svgTextBase.X[0].ToDeviceValue(UnitRenderingType.HorizontalOffset, svgTextBase, viewport) : 0f;
        var y = svgTextBase.Y.Count >= 1 ? svgTextBase.Y[0].ToDeviceValue(UnitRenderingType.VerticalOffset, svgTextBase, viewport) : 0f;
        var currentX = x;
        var currentY = y;
        var bounds = SKRect.Empty;
        MeasureTextBase(svgTextBase, ref currentX, ref currentY, viewport, assetLoader, ref bounds, inheritedRotationState: null, inheritedAbsolutePositionState: null, trimLeadingWhitespaceAtStart: true);
        return bounds;
    }

    private static void DrawText(
        SvgTextBase svgTextBase,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        SKRect geometryBounds,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        var xs = new List<float>();
        var ys = new List<float>();
        var dxs = new List<float>();
        var dys = new List<float>();
        GetPositionsX(svgTextBase, viewport, assetLoader, xs);
        GetPositionsY(svgTextBase, viewport, assetLoader, ys);
        GetPositionsDX(svgTextBase, viewport, assetLoader, dxs);
        GetPositionsDY(svgTextBase, viewport, assetLoader, dys);

        var x = xs.Count >= 1 ? xs[0] : 0f;
        var y = ys.Count >= 1 ? ys[0] : 0f;
        var currentX = x;
        var currentY = y;

        DrawTextBase(svgTextBase, ref currentX, ref currentY, viewport, ignoreAttributes, canvas, assetLoader, references, geometryBounds, getElementAddressKey, inheritedRotationState: null, inheritedAbsolutePositionState: null, trimLeadingWhitespaceAtStart: true, contextPaint);
    }

    internal static SKPath? CreateClipPath(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader)
    {
        var geometryBounds = EstimateGeometryBounds(svgTextBase, viewport, assetLoader);
        if (geometryBounds.IsEmpty)
        {
            return null;
        }

        var path = new SKPath();

        var xs = new List<float>();
        var ys = new List<float>();
        var dxs = new List<float>();
        var dys = new List<float>();
        GetPositionsX(svgTextBase, viewport, assetLoader, xs);
        GetPositionsY(svgTextBase, viewport, assetLoader, ys);
        GetPositionsDX(svgTextBase, viewport, assetLoader, dxs);
        GetPositionsDY(svgTextBase, viewport, assetLoader, dys);

        var x = xs.Count >= 1 ? xs[0] : 0f;
        var y = ys.Count >= 1 ? ys[0] : 0f;
        var currentX = x;
        var currentY = y;

        if (TryAppendSequentialTextRunsClipPath(svgTextBase, ref currentX, ref currentY, viewport, geometryBounds, assetLoader, path, trimLeadingWhitespaceAtStart: true))
        {
            return path.IsEmpty ? null : path;
        }

        var useInitialPosition = true;
        var trimLeadingWhitespace = true;
        var previousEndedWithSpace = false;
        AppendTextClipPathNodes(
            GetContentNodeList(svgTextBase),
            svgTextBase,
            ref currentX,
            ref currentY,
            ref useInitialPosition,
            ref trimLeadingWhitespace,
            ref previousEndedWithSpace,
            viewport,
            assetLoader,
            geometryBounds,
            path,
            rotationState: ResolveRotationState(svgTextBase, null),
            absolutePositionState: null);
        return path.IsEmpty ? null : path;
    }

    private static void DrawTextBase(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        SKRect rootGeometryBounds,
        Func<SvgElement?, string?>? getElementAddressKey,
        RotationState? inheritedRotationState,
        AbsolutePositionState? inheritedAbsolutePositionState,
        bool trimLeadingWhitespaceAtStart,
        SvgSceneContextPaint? contextPaint)
    {
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        var localCurrentX = currentX + baselineShift.X;
        var localCurrentY = currentY + baselineShift.Y;
        var rotationState = ResolveRotationState(svgTextBase, inheritedRotationState);
        var absolutePositionState = ResolveAbsolutePositionState(svgTextBase, inheritedAbsolutePositionState, viewport);

        if (TryDrawSharedInlineSizeTextLayout(svgTextBase, ref localCurrentX, ref localCurrentY, viewport, ignoreAttributes, canvas, assetLoader, rootGeometryBounds, getElementAddressKey, trimLeadingWhitespaceAtStart, contextPaint))
        {
            currentX = localCurrentX - baselineShift.X;
            currentY = localCurrentY - baselineShift.Y;
            return;
        }

        if (TryDrawWrappedInlineSizeTextLengthLayout(svgTextBase, ref localCurrentX, ref localCurrentY, viewport, ignoreAttributes, canvas, assetLoader, rootGeometryBounds, getElementAddressKey, trimLeadingWhitespaceAtStart, contextPaint))
        {
            currentX = localCurrentX - baselineShift.X;
            currentY = localCurrentY - baselineShift.Y;
            return;
        }

        if (TryDrawFlattenedTextLengthLayout(svgTextBase, ref localCurrentX, ref localCurrentY, viewport, ignoreAttributes, canvas, assetLoader, rootGeometryBounds, getElementAddressKey, trimLeadingWhitespaceAtStart, contextPaint))
        {
            currentX = localCurrentX - baselineShift.X;
            currentY = localCurrentY - baselineShift.Y;
            return;
        }

        if (inheritedRotationState is null &&
            inheritedAbsolutePositionState is null &&
            TryDrawFlattenedRotatedSvgFontLayout(svgTextBase, ref localCurrentX, ref localCurrentY, viewport, ignoreAttributes, canvas, assetLoader, rootGeometryBounds, getElementAddressKey, trimLeadingWhitespaceAtStart, contextPaint))
        {
            currentX = localCurrentX - baselineShift.X;
            currentY = localCurrentY - baselineShift.Y;
            return;
        }

        if (inheritedRotationState is null &&
            inheritedAbsolutePositionState is null &&
            TryDrawSequentialTextRuns(svgTextBase, ref localCurrentX, ref localCurrentY, viewport, rootGeometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, trimLeadingWhitespaceAtStart, contextPaint))
        {
            currentX = localCurrentX - baselineShift.X;
            currentY = localCurrentY - baselineShift.Y;
            return;
        }

        var useInitialPosition = true;
        var trimLeadingWhitespace = trimLeadingWhitespaceAtStart;
        var previousEndedWithSpace = false;
        DrawTextNodes(
            GetContentNodeList(svgTextBase),
            svgTextBase,
            ref localCurrentX,
            ref localCurrentY,
            ref useInitialPosition,
            ref trimLeadingWhitespace,
            ref previousEndedWithSpace,
            viewport,
            ignoreAttributes,
            canvas,
            assetLoader,
            references,
            rootGeometryBounds,
            getElementAddressKey,
            rotationState,
            absolutePositionState,
            contextPaint);
        currentX = localCurrentX - baselineShift.X;
        currentY = localCurrentY - baselineShift.Y;
    }

    private static bool TryAppendSequentialTextRunsClipPath(
        SvgTextBase svgTextBase,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        SKPath path,
        bool trimLeadingWhitespaceAtStart)
    {
        if (HasPreparedSequentialTextContainerBarriers(svgTextBase))
        {
            return false;
        }

        if (!TryCollectSequentialTextRuns(svgTextBase, requireAnchorContent: false, IsTextReferenceRenderingEnabled(assetLoader), trimLeadingWhitespaceAtStart, out var runs))
        {
            return false;
        }

        PreparedSequentialText? preparedText = null;
        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);
        var isVertical = IsVerticalWritingMode(svgTextBase);
        var textAlign = GetTextAnchorAlign(svgTextBase, geometryBounds);
        if (textAlign == SKTextAlign.Left)
        {
            var startAlignedX = currentX;
            var startAlignedY = currentY;
            for (var i = 0; i < runs.Count; i++)
            {
                AppendTextStringPathAlignedLeft(runs[i].StyleSource, runs[i].Text, ref startAlignedX, ref startAlignedY, geometryBounds, assetLoader, path);
            }

            currentX = startAlignedX;
            currentY = startAlignedY;
            return true;
        }

        if (!TryPrepareSequentialTextRuns(runs, geometryBounds, assetLoader, out preparedText) ||
            preparedText is null)
        {
            return false;
        }

        var totalAdvance = preparedText.TotalAdvance;
        var inlineOrigin = isVertical
            ? GetVerticalInlineStartCoordinate(svgTextBase, currentY, totalAdvance, textAlign)
            : GetAlignedStartCoordinate(currentX, totalAdvance, textAlign);
        var drawX = isVertical ? currentX : inlineOrigin;
        var drawY = isVertical ? inlineOrigin : currentY;

        for (var i = 0; i < preparedText.Runs.Count; i++)
        {
            var preparedRun = preparedText.Runs[i];
            AppendTextStringPathAlignedLeft(preparedRun.StyleSource, preparedRun.Text, ref drawX, ref drawY, geometryBounds, assetLoader, path);
        }

        currentX = drawX;
        currentY = drawY;

        return true;
    }

    private static SvgTextBase CreateAnchorTextStyleSource(SvgAnchor svgAnchor)
    {
        // Text layout still flows through the surrounding SvgTextBase, but anchor-scoped CSS needs
        // a style source whose inheritance chain runs through the <a> element. Without that, mixed
        // text runs such as `prefix <a>link</a> suffix` measure and draw the anchor glyphs with the
        // parent text container's fill/font state, so :link styling never reaches the linked span.
        var scopedStyleSource = new SvgTextSpan();
        scopedStyleSource._parent = svgAnchor;
        return scopedStyleSource;
    }

    private static IDisposable PushTextCommandSource(
        SKCanvas canvas,
        SvgTextBase svgTextBase,
        Func<SvgElement?, string?>? getElementAddressKey)
    {
        var sourceElement = ResolveTextCommandSourceElement(svgTextBase);
        var addressKey = (getElementAddressKey ?? SvgSceneCompiler.TryGetElementAddressKey)(sourceElement);
        return canvas.PushCommandSource(sourceElement.ID, addressKey, SvgSceneCompiler.GetElementTypeName(sourceElement));
    }

    private static SvgElement ResolveTextCommandSourceElement(SvgTextBase svgTextBase)
    {
        return string.IsNullOrWhiteSpace(svgTextBase.ID) && svgTextBase.Parent is SvgAnchor svgAnchor
            ? svgAnchor
            : svgTextBase;
    }

    private static float DrawTextPaintOrder(
        SvgVisualElement paintOrderSource,
        bool includeFill,
        bool includeStroke,
        bool includeDecorations,
        Func<TextPaintPhase, float> drawPhase)
    {
        // SVG 1.1 10.12 (text.TextDecorationProperties#2, #3) and CSS 2.1 16.3.1: underline and
        // overline are drawn before the text is filled and stroked, line-through after it.
        var advance = 0f;
        if (includeDecorations)
        {
            advance = Math.Max(advance, DrawDecorationKinds(SvgTextDecoration.Underline | SvgTextDecoration.Overline, drawPhase));
        }

        for (var i = 0; i < 3; i++)
        {
            var phase = GetTextPaintPhase(paintOrderSource, i);
            if (phase == TextPaintPhase.Decorations ||
                !ShouldDrawTextPaintPhase(phase, includeFill, includeStroke, includeDecorations))
            {
                continue;
            }

            advance = Math.Max(advance, drawPhase(phase));
        }

        if (includeDecorations)
        {
            advance = Math.Max(advance, DrawDecorationKinds(SvgTextDecoration.LineThrough, drawPhase));
        }

        return advance;
    }

    [ThreadStatic]
    private static SvgTextDecoration? s_decorationKindFilter;

    private static float DrawDecorationKinds(SvgTextDecoration kinds, Func<TextPaintPhase, float> drawPhase)
    {
        var previous = s_decorationKindFilter;
        s_decorationKindFilter = kinds;
        try
        {
            return drawPhase(TextPaintPhase.Decorations);
        }
        finally
        {
            s_decorationKindFilter = previous;
        }
    }

    private static bool ShouldDrawDecorationKind(SvgTextDecoration kind)
        => s_decorationKindFilter is not { } filter || (filter & kind) != 0;

    private static TextPaintPhase GetTextPaintPhase(SvgVisualElement paintOrderSource, int index)
    {
        return paintOrderSource.PaintOrder switch
        {
            SvgPaintOrder.FillMarkersStroke => index switch
            {
                0 => TextPaintPhase.Fill,
                1 => TextPaintPhase.Decorations,
                _ => TextPaintPhase.Stroke
            },
            SvgPaintOrder.StrokeFillMarkers => index switch
            {
                0 => TextPaintPhase.Stroke,
                1 => TextPaintPhase.Fill,
                _ => TextPaintPhase.Decorations
            },
            SvgPaintOrder.StrokeMarkersFill => index switch
            {
                0 => TextPaintPhase.Stroke,
                1 => TextPaintPhase.Decorations,
                _ => TextPaintPhase.Fill
            },
            SvgPaintOrder.MarkersFillStroke => index switch
            {
                0 => TextPaintPhase.Decorations,
                1 => TextPaintPhase.Fill,
                _ => TextPaintPhase.Stroke
            },
            SvgPaintOrder.MarkersStrokeFill => index switch
            {
                0 => TextPaintPhase.Decorations,
                1 => TextPaintPhase.Stroke,
                _ => TextPaintPhase.Fill
            },
            _ => index switch
            {
                0 => TextPaintPhase.Fill,
                1 => TextPaintPhase.Stroke,
                _ => TextPaintPhase.Decorations
            }
        };
    }

    private static bool ShouldDrawTextPaintPhase(
        TextPaintPhase phase,
        bool includeFill,
        bool includeStroke,
        bool includeDecorations)
    {
        return phase switch
        {
            TextPaintPhase.Fill => includeFill,
            TextPaintPhase.Stroke => includeStroke,
            TextPaintPhase.Decorations => includeDecorations,
            _ => false
        };
    }
}

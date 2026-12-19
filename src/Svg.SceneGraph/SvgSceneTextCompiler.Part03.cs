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

    private static bool TryCompileAlignedSequentialText(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint,
        out SKRect geometryBounds,
        out SKPicture? localModel)
    {
        geometryBounds = SKRect.Empty;
        localModel = null;

        if (TryCompileSimpleAlignedSpacingSequentialText(
                svgTextBase,
                runs,
                viewport,
                ignoreAttributes,
                assetLoader,
                getElementAddressKey,
                contextPaint,
                out geometryBounds,
                out localModel))
        {
            return true;
        }

        if (TryCompileSimpleAlignedTextLengthSpacingSequentialText(
                svgTextBase,
                runs,
                viewport,
                ignoreAttributes,
                assetLoader,
                getElementAddressKey,
                contextPaint,
                out geometryBounds,
                out localModel))
        {
            return true;
        }

        if (!TryResolveAlignedSequentialCompileRuns(runs, viewport, assetLoader, out var resolvedRuns, out var totalAdvance))
        {
            return false;
        }

        var x = svgTextBase.X.Count >= 1
            ? svgTextBase.X[0].ToDeviceValue(UnitRenderingType.HorizontalOffset, svgTextBase, viewport)
            : 0f;
        var y = svgTextBase.Y.Count >= 1
            ? svgTextBase.Y[0].ToDeviceValue(UnitRenderingType.VerticalOffset, svgTextBase, viewport)
            : 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        var currentX = x + baselineShift.X;
        var currentY = y + baselineShift.Y;
        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);

        var textAlign = GetTextAnchorAlign(svgTextBase, viewport);
        var inlineOrigin = GetAlignedStartCoordinate(currentX, totalAdvance, textAlign);
        var runX = inlineOrigin;
        var runY = currentY;
        for (var i = 0; i < resolvedRuns.Count; i++)
        {
            var run = resolvedRuns[i];
            OffsetCodepointPlacements(run.Placements, runX, runY);
            var runBounds = MeasureCodepointPlacementBounds(
                run.StyleSource,
                run.Text,
                run.Codepoints,
                run.Placements,
                viewport,
                assetLoader,
                out _);
            UnionBounds(ref geometryBounds, runBounds);
            ApplyInlineAdvance(run.StyleSource, ref runX, ref runY, run.Advance + run.BoundaryAdvance);
        }

        var cullRect = CreateTextLocalCullRect(geometryBounds);
        if (cullRect.IsEmpty)
        {
            return true;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        DrawResolvedAlignedSequentialCompileRuns(resolvedRuns, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, contextPaint);
        var recordedModel = recorder.EndRecording();
        localModel = recordedModel.Commands is { Count: > 0 } ? recordedModel : null;
        return true;
    }

    private static bool TryCompileSimpleAlignedSpacingSequentialText(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint,
        out SKRect geometryBounds,
        out SKPicture? localModel)
    {
        geometryBounds = SKRect.Empty;
        localModel = null;

        if (runs.Count == 1)
        {
            if (!TryCreateSimpleAlignedSpacingSequentialCompileRun(runs[0], viewport, assetLoader, out var resolvedRun))
            {
                return false;
            }

            var singleX = svgTextBase.X.Count >= 1
                ? svgTextBase.X[0].ToDeviceValue(UnitRenderingType.HorizontalOffset, svgTextBase, viewport)
                : 0f;
            var singleY = svgTextBase.Y.Count >= 1
                ? svgTextBase.Y[0].ToDeviceValue(UnitRenderingType.VerticalOffset, svgTextBase, viewport)
                : 0f;
            var singleBaselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
            var singleCurrentX = singleX + singleBaselineShift.X;
            var singleCurrentY = singleY + singleBaselineShift.Y;
            ApplyInitialSequentialOffsets(svgTextBase, viewport, ref singleCurrentX, ref singleCurrentY);

            var singleTextAlign = GetTextAnchorAlign(svgTextBase, viewport);
            var singleInlineOrigin = GetAlignedStartCoordinate(singleCurrentX, resolvedRun.Advance, singleTextAlign);
            OffsetPositionedTextBlobPoints(resolvedRun.Points, singleInlineOrigin, singleCurrentY);
            geometryBounds = OffsetRect(resolvedRun.RelativeBounds, singleInlineOrigin, singleCurrentY);

            var singleCullRect = CreateTextLocalCullRect(geometryBounds);
            if (singleCullRect.IsEmpty)
            {
                return true;
            }

            var singleRecorder = new SKPictureRecorder();
            var singleCanvas = singleRecorder.BeginRecording(singleCullRect);
            DrawResolvedSimpleAlignedSpacingSequentialCompileRun(resolvedRun, geometryBounds, ignoreAttributes, singleCanvas, assetLoader, getElementAddressKey, contextPaint);
            var singleRecordedModel = singleRecorder.EndRecording();
            localModel = singleRecordedModel.Commands is { Count: > 0 } ? singleRecordedModel : null;
            return true;
        }

        if (!TryResolveSimpleAlignedSpacingSequentialCompileRuns(runs, viewport, assetLoader, out var resolvedRuns, out var totalAdvance))
        {
            return false;
        }

        var x = svgTextBase.X.Count >= 1
            ? svgTextBase.X[0].ToDeviceValue(UnitRenderingType.HorizontalOffset, svgTextBase, viewport)
            : 0f;
        var y = svgTextBase.Y.Count >= 1
            ? svgTextBase.Y[0].ToDeviceValue(UnitRenderingType.VerticalOffset, svgTextBase, viewport)
            : 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        var currentX = x + baselineShift.X;
        var currentY = y + baselineShift.Y;
        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);

        var textAlign = GetTextAnchorAlign(svgTextBase, viewport);
        var inlineOrigin = GetAlignedStartCoordinate(currentX, totalAdvance, textAlign);
        var runX = inlineOrigin;
        var runY = currentY;
        for (var i = 0; i < resolvedRuns.Count; i++)
        {
            var run = resolvedRuns[i];
            OffsetPositionedTextBlobPoints(run.Points, runX, runY);
            UnionBounds(ref geometryBounds, OffsetRect(run.RelativeBounds, runX, runY));
            ApplyInlineAdvance(run.StyleSource, ref runX, ref runY, run.Advance + run.BoundaryAdvance);
        }

        var cullRect = CreateTextLocalCullRect(geometryBounds);
        if (cullRect.IsEmpty)
        {
            return true;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        DrawResolvedSimpleAlignedSpacingSequentialCompileRuns(resolvedRuns, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, contextPaint);
        var recordedModel = recorder.EndRecording();
        localModel = recordedModel.Commands is { Count: > 0 } ? recordedModel : null;
        return true;
    }

    private static bool TryCompileSimpleAlignedTextLengthSpacingSequentialText(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint,
        out SKRect geometryBounds,
        out SKPicture? localModel)
    {
        geometryBounds = SKRect.Empty;
        localModel = null;

        if (!TryCreateSimpleAlignedTextLengthSpacingSequentialCompileRun(svgTextBase, runs, viewport, assetLoader, out var resolvedRun))
        {
            return false;
        }

        var x = svgTextBase.X.Count >= 1
            ? svgTextBase.X[0].ToDeviceValue(UnitRenderingType.HorizontalOffset, svgTextBase, viewport)
            : 0f;
        var y = svgTextBase.Y.Count >= 1
            ? svgTextBase.Y[0].ToDeviceValue(UnitRenderingType.VerticalOffset, svgTextBase, viewport)
            : 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        var currentX = x + baselineShift.X;
        var currentY = y + baselineShift.Y;
        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);

        var textAlign = GetTextAnchorAlign(svgTextBase, viewport);
        var inlineOrigin = GetAlignedStartCoordinate(currentX, resolvedRun.Advance, textAlign);
        OffsetPositionedTextBlobPoints(resolvedRun.Points, inlineOrigin, currentY);
        geometryBounds = OffsetRect(resolvedRun.RelativeBounds, inlineOrigin, currentY);

        var cullRect = CreateTextLocalCullRect(geometryBounds);
        if (cullRect.IsEmpty)
        {
            return true;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        DrawResolvedSimpleAlignedSpacingSequentialCompileRun(resolvedRun, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, contextPaint);
        var recordedModel = recorder.EndRecording();
        localModel = recordedModel.Commands is { Count: > 0 } ? recordedModel : null;
        return true;
    }

    private static bool TryCompileSimpleScaledTextLengthSequentialText(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint,
        out SKRect geometryBounds,
        out SKPicture? localModel)
    {
        geometryBounds = SKRect.Empty;
        localModel = null;

        if (!TryCreateSimpleScaledTextLengthSequentialCompileRun(svgTextBase, runs, viewport, assetLoader, out var resolvedRun))
        {
            return false;
        }

        var x = svgTextBase.X.Count >= 1
            ? svgTextBase.X[0].ToDeviceValue(UnitRenderingType.HorizontalOffset, svgTextBase, viewport)
            : 0f;
        var y = svgTextBase.Y.Count >= 1
            ? svgTextBase.Y[0].ToDeviceValue(UnitRenderingType.VerticalOffset, svgTextBase, viewport)
            : 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        var currentX = x + baselineShift.X;
        var currentY = y + baselineShift.Y;
        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);

        var textAlign = GetTextAnchorAlign(svgTextBase, viewport);
        var drawX = GetAlignedStartCoordinate(currentX, resolvedRun.Advance, textAlign);
        geometryBounds = OffsetRect(resolvedRun.RelativeBounds, drawX, currentY);

        var cullRect = CreateTextLocalCullRect(geometryBounds);
        if (cullRect.IsEmpty)
        {
            return true;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        DrawResolvedSimpleScaledTextLengthSequentialCompileRun(resolvedRun, drawX, currentY, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, contextPaint);
        var recordedModel = recorder.EndRecording();
        localModel = recordedModel.Commands is { Count: > 0 } ? recordedModel : null;
        return true;
    }

    private static bool TryCompileDirectTextPathText(
        SvgTextBase svgTextBase,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint,
        out SKRect geometryBounds,
        out SKPicture? localModel)
    {
        geometryBounds = SKRect.Empty;
        localModel = null;

        if (HasInlineSizeLayout(svgTextBase) ||
            HasPreparedSequentialTextContainerBarriers(svgTextBase))
        {
            return false;
        }

        var drawIgnoreAttributes = ignoreAttributes | DrawAttributes.ClipPath | DrawAttributes.Mask | DrawAttributes.Opacity;
        if (!TryCollectDirectTextPathChildren(svgTextBase, drawIgnoreAttributes, out var textPaths))
        {
            return false;
        }

        var x = svgTextBase.X.Count >= 1
            ? svgTextBase.X[0].ToDeviceValue(UnitRenderingType.HorizontalOffset, svgTextBase, viewport)
            : 0f;
        var y = svgTextBase.Y.Count >= 1
            ? svgTextBase.Y[0].ToDeviceValue(UnitRenderingType.VerticalOffset, svgTextBase, viewport)
            : 0f;
        var currentX = x;
        var currentY = y;
        var useCurrentPositionOffset = true;
        var groups = new List<DirectTextPathRenderGroup>(textPaths.Count);

        for (var i = 0; i < textPaths.Count; i++)
        {
            if (!TryCreateDirectTextPathRenderGroup(
                    textPaths[i],
                    ref currentX,
                    ref currentY,
                    useCurrentPositionOffset,
                    viewport,
                    assetLoader,
                    out var group,
                    out var runBounds))
            {
                return false;
            }

            useCurrentPositionOffset = false;
            groups.Add(group);
            UnionBounds(ref geometryBounds, runBounds);
        }

        var cullRect = CreateTextLocalCullRect(geometryBounds);
        if (cullRect.IsEmpty)
        {
            return true;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        for (var i = 0; i < groups.Count; i++)
        {
            var group = groups[i];
            DrawPositionedTextPathRuns(
                group.Runs,
                viewport,
                group.GeometryBounds,
                drawIgnoreAttributes,
                canvas,
                assetLoader,
                references,
                getElementAddressKey,
                contextPaint);
        }

        var recordedModel = recorder.EndRecording();
        localModel = recordedModel.Commands is { Count: > 0 } ? recordedModel : null;
        return true;
    }

    private static bool TryCollectDirectTextPathChildren(
        SvgTextBase svgTextBase,
        DrawAttributes ignoreAttributes,
        out List<SvgTextPath> textPaths)
    {
        textPaths = new List<SvgTextPath>();
        var contentNodes = GetContentNodeList(svgTextBase);
        if (contentNodes.Count == 0)
        {
            return false;
        }

        for (var i = 0; i < contentNodes.Count; i++)
        {
            switch (contentNodes[i])
            {
                case SvgTextPath { Method: SvgTextPathMethod.Align } svgTextPath
                    when CanRenderTextSubtree(svgTextPath, ignoreAttributes) &&
                         !HasRecursiveTextPathReference(svgTextPath):
                    textPaths.Add(svgTextPath);
                    break;

                case SvgTextPath:
                case SvgElement:
                    return false;

                default:
                    if (!string.IsNullOrWhiteSpace(contentNodes[i].Content))
                    {
                        return false;
                    }

                    break;
            }
        }

        return textPaths.Count > 0;
    }

    private static bool TryCreateDirectTextPathRenderGroup(
        SvgTextPath svgTextPath,
        ref float currentX,
        ref float currentY,
        bool useCurrentPositionOffset,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out DirectTextPathRenderGroup group,
        out SKRect runBounds)
    {
        group = default;
        runBounds = SKRect.Empty;

        if (!TryResolveTextPathGeometry(svgTextPath, viewport, out _, out var skPath, out var geometryBounds, out var pathSamples, out var pathLength, out var isClosedLoop) ||
            !TryCollectTextPathRuns(svgTextPath, viewport, out var runs) ||
            runs.Count == 0)
        {
            return false;
        }

        ResolveTextPathChunkOffsets(svgTextPath, useCurrentPositionOffset, currentX, currentY, viewport, assetLoader, pathSamples, out var horizontalOffset, out var verticalOffset);
        var startOffset = horizontalOffset + ResolveTextPathStartOffset(svgTextPath, skPath, viewport, pathLength);
        var hOffset = ResolveTextPathHorizontalOffset(svgTextPath, startOffset, pathLength, geometryBounds, runs, assetLoader);

        if (!TryCreateTextPathRunPlacements(runs, pathSamples, isClosedLoop, hOffset, verticalOffset, viewport, geometryBounds, assetLoader, out var positionedRuns, out var endOffset, out var endVOffset))
        {
            return false;
        }

        var fallbackResolver = positionedRuns.Count > 0
            ? GetFallbackCodepointResolver(positionedRuns[0].StyleSource)
            : GetFallbackCodepointResolver(svgTextPath);
        for (var i = 0; i < positionedRuns.Count; i++)
        {
            var bounds = GetPositionedTextPathRunBounds(positionedRuns[i], geometryBounds, assetLoader, fallbackResolver);
            UnionBounds(ref runBounds, bounds);
        }

        var textPathCursorDistance = GetTextPathCursorDistance(svgTextPath, pathLength, endOffset);
        AdvanceTextPathPosition(pathSamples, textPathCursorDistance, endVOffset, isClosedLoop, ref currentX, ref currentY);

        group = new DirectTextPathRenderGroup(geometryBounds, positionedRuns);
        return true;
    }

    private static bool HasInlineSizeLayout(SvgTextBase svgTextBase)
    {
        return HasExplicitInlineSizeLayout(svgTextBase) ||
               HasNonNoneCssTextProperty(svgTextBase.ShapeInside);
    }

    private static bool HasExplicitInlineSizeLayout(SvgTextBase svgTextBase)
    {
        return !string.IsNullOrWhiteSpace(svgTextBase.InlineSize) &&
               !svgTextBase.InlineSize.Trim().Equals("auto", StringComparison.OrdinalIgnoreCase);
    }

    private static bool CanUseSequentialCompileFastPath(IReadOnlyList<SequentialTextRun> runs)
    {
        for (var i = 0; i < runs.Count; i++)
        {
            if (HasPerGlyphLayoutAdjustments(runs[i].StyleSource, runs[i].Text) ||
                !IsSimpleAsciiSequentialCompileText(runs[i].Text))
            {
                return false;
            }
        }

        return true;
    }

    private static bool MayUseSvgFontSequentialTextRuns(
        IReadOnlyList<SequentialTextRun> runs,
        ISvgAssetLoader assetLoader)
    {
        for (var i = 0; i < runs.Count; i++)
        {
            if (SvgFontTextRenderer.HasFontEntries(runs[i].StyleSource, assetLoader))
            {
                return true;
            }
        }

        return false;
    }

    private static bool HasGenericSequentialCompileFontFamily(SvgTextBase svgTextBase)
    {
        var fontFamily = svgTextBase.FontFamily;
        if (string.IsNullOrWhiteSpace(fontFamily))
        {
            return true;
        }

        var remaining = fontFamily.AsSpan();
        while (remaining.Length > 0)
        {
            var commaIndex = remaining.IndexOf(',');
            var family = commaIndex >= 0 ? remaining.Slice(0, commaIndex) : remaining;
            family = TrimFontFamilyToken(family);
            if (!family.IsEmpty)
            {
                if (!IsGenericSequentialCompileFontFamily(family))
                {
                    return false;
                }
            }

            if (commaIndex < 0)
            {
                break;
            }

            remaining = remaining.Slice(commaIndex + 1);
        }

        return true;
    }

    private static ReadOnlySpan<char> TrimFontFamilyToken(ReadOnlySpan<char> family)
    {
        family = family.Trim();
        while (!family.IsEmpty && (family[0] == '\'' || family[0] == '"'))
        {
            family = family.Slice(1);
        }

        while (!family.IsEmpty && (family[family.Length - 1] == '\'' || family[family.Length - 1] == '"'))
        {
            family = family.Slice(0, family.Length - 1);
        }

        return family.Trim();
    }

    private static bool IsGenericSequentialCompileFontFamily(ReadOnlySpan<char> family)
    {
        return family.Equals("sans-serif".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
               family.Equals("serif".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
               family.Equals("monospace".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
               family.Equals("cursive".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
               family.Equals("fantasy".AsSpan(), StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsSimpleAsciiSequentialCompileText(string text)
    {
        if (string.IsNullOrEmpty(text))
        {
            return false;
        }

        for (var i = 0; i < text.Length; i++)
        {
            var ch = text[i];
            if (ch > 0x7F ||
                char.IsControl(ch))
            {
                return false;
            }
        }

        return true;
    }
}

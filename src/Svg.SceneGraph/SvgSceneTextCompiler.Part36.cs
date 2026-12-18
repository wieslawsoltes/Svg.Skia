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

    private static bool HasPositionedDescendantTextChunk(SvgElement element)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        foreach (var node in GetContentNodes(element))
        {
            if (node is SvgTextBase textBase)
            {
                if (StartsPositionedTextChunk(textBase))
                {
                    return true;
                }

                if (HasPositionedDescendantTextChunk(textBase))
                {
                    return true;
                }
            }
        }

        return false;
    }

    private static bool HasAbsolutelyPositionedDescendantTextChunk(SvgElement element)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        foreach (var node in GetContentNodes(element))
        {
            if (node is not SvgTextBase textBase)
            {
                continue;
            }

            if (textBase.X.Count > 0 || textBase.Y.Count > 0)
            {
                return true;
            }

            if (HasAbsolutelyPositionedDescendantTextChunk(textBase))
            {
                return true;
            }
        }

        return false;
    }

    private static bool ContainsUnsupportedFlattenedTextLengthContent(SvgElement element)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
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
                        IsVerticalWritingMode(textBase) ||
                        ContainsUnsupportedFlattenedTextLengthContent(textBase))
                    {
                        return true;
                    }

                    break;
            }
        }

        return false;
    }

    private static void ApplyInitialSequentialOffsets(SvgTextBase svgTextBase, SKRect viewport, ref float currentX, ref float currentY)
    {
        if (svgTextBase.Parent is SvgTextBase)
        {
            return;
        }

        if (svgTextBase.Dx.Count > 0)
        {
            currentX += svgTextBase.Dx[0].ToDeviceValue(UnitRenderingType.HorizontalOffset, svgTextBase, viewport);
        }

        if (svgTextBase.Dy.Count > 0)
        {
            currentY += svgTextBase.Dy[0].ToDeviceValue(UnitRenderingType.VerticalOffset, svgTextBase, viewport);
        }
    }

    private static void ApplyInitialChildContainerOffsets(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader, ref float currentX, ref float currentY)
    {
        var resetX = false;
        var resetY = false;
        if (svgTextBase.X.Count > 0)
        {
            currentX = ResolveTextUnitValue(svgTextBase.X[0], UnitRenderingType.HorizontalOffset, svgTextBase, viewport, assetLoader);
            resetX = true;
        }

        if (svgTextBase.Y.Count > 0)
        {
            currentY = ResolveTextUnitValue(svgTextBase.Y[0], UnitRenderingType.VerticalOffset, svgTextBase, viewport, assetLoader);
            resetY = true;
        }

        if (svgTextBase.Dx.Count > 0)
        {
            currentX += ResolveTextUnitValue(svgTextBase.Dx[0], UnitRenderingType.HorizontalOffset, svgTextBase, viewport, assetLoader);
        }

        if (svgTextBase.Dy.Count > 0)
        {
            currentY += ResolveTextUnitValue(svgTextBase.Dy[0], UnitRenderingType.VerticalOffset, svgTextBase, viewport, assetLoader);
        }

        ApplyBaselineShiftToResetInitialAxes(svgTextBase, viewport, assetLoader, resetX, resetY, ref currentX, ref currentY);
    }

    private static void ApplyBaselineShiftToResetInitialAxes(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        bool resetX,
        bool resetY,
        ref float currentX,
        ref float currentY)
    {
        if (!resetX && !resetY)
        {
            return;
        }

        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        if (resetX)
        {
            currentX += baselineShift.X;
        }

        if (resetY)
        {
            currentY += baselineShift.Y;
        }
    }

    private static bool HasSequentialTextRunBarriers(SvgTextBase svgTextBase)
    {
        if (HasRotateValues(svgTextBase) || HasNonBaselineShift(svgTextBase))
        {
            return true;
        }

        var hasOwnInitialPositioning = svgTextBase.X.Count > 0 || svgTextBase.Y.Count > 0 || svgTextBase.Dx.Count > 0 || svgTextBase.Dy.Count > 0;
        if (!hasOwnInitialPositioning)
        {
            return false;
        }

        if (svgTextBase.Parent is not SvgTextBase)
        {
            return svgTextBase.X.Count > 1 ||
                   svgTextBase.Y.Count > 1 ||
                   svgTextBase.Dx.Count > 1 ||
                   svgTextBase.Dy.Count > 1;
        }

        return true;
    }

    private static bool HasPreparedSequentialTextContainerBarriers(SvgTextBase svgTextBase)
    {
        return HasSequentialTextRunBarriers(svgTextBase) ||
               ContainsPreparedSequentialTextSubtreeBarrier(svgTextBase);
    }

    private static bool ContainsPreparedSequentialTextSubtreeBarrier(SvgTextBase svgTextBase)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        if (IsVerticalWritingMode(svgTextBase) ||
            HasOwnTextLengthAdjustment(svgTextBase))
        {
            return true;
        }

        foreach (var node in GetContentNodes(svgTextBase))
        {
            if (node is SvgTextBase childTextBase &&
                CanRenderTextSubtree(childTextBase) &&
                ContainsPreparedSequentialTextSubtreeBarrier(childTextBase))
            {
                return true;
            }
        }

        return false;
    }

    private static bool IsTextReferenceRenderingEnabled(ISvgAssetLoader assetLoader)
    {
        return assetLoader is not ISvgTextReferenceRenderingOptions { EnableTextReferences: false };
    }

    private static bool CanRenderTextSubtree(SvgElement svgElement)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        return CanRenderTextSubtree(svgElement, DrawAttributes.None);
    }

    private static bool CanRenderTextSubtree(SvgElement svgElement, DrawAttributes ignoreAttributes)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        return HasFeatures(svgElement, ignoreAttributes) &&
               (svgElement is not SvgVisualElement visualElement || MaskingService.CanDraw(visualElement, ignoreAttributes));
    }

    private readonly record struct ArcParameters(
        SKPoint Center,
        float Rx,
        float Ry,
        float StartAngle,
        float DeltaAngle,
        float CosPhi,
        float SinPhi);

    private enum TextPathRenderResult
    {
        NotRendered,
        Rendered,
        MissingGeometry
    }

    private static bool HasPerGlyphLayoutAdjustments(SvgTextBase svgTextBase, string? text = null)
    {
        return HasRotateValues(svgTextBase) ||
               HasInheritedRotateValues(svgTextBase) ||
               HasNonBaselineShift(svgTextBase) ||
               (text is null
                   ? HasSpacingAdjustments(svgTextBase)
                   : HasEffectiveSpacingAdjustments(svgTextBase, text)) ||
               HasOwnTextLengthAdjustment(svgTextBase);
    }

    private static bool HasInheritedRotateValues(SvgTextBase svgTextBase)
    {
        for (SvgElement? current = svgTextBase.Parent; current is not null; current = current.Parent)
        {
            if (current is SvgTextBase inheritedTextBase &&
                !string.IsNullOrWhiteSpace(inheritedTextBase.Rotate))
            {
                return true;
            }
        }

        return false;
    }

    private static bool HasSpacingAdjustments(SvgTextBase svgTextBase)
    {
        return HasSpacingAdjustment(svgTextBase.LetterSpacing) ||
               HasSpacingAdjustment(svgTextBase.WordSpacing);
    }

    private static bool CanNeedMixedScriptSpacingRunLayout(
        SvgTextBase svgTextBase,
        string text,
        ISvgAssetLoader assetLoader)
    {
        return !string.IsNullOrEmpty(text) &&
               HasSpacingAdjustment(svgTextBase.LetterSpacing) &&
               ContainsMixedStrongDirections(text) &&
               assetLoader is ISvgTextDirectedGlyphRunResolver;
    }

    private static bool HasEffectiveSpacingAdjustments(SvgTextBase svgTextBase, string text)
    {
        if (string.IsNullOrEmpty(text) ||
            !HasSpacingAdjustments(svgTextBase))
        {
            return false;
        }

        return HasEffectiveSpacingAdjustmentsByScalar(svgTextBase, text);
    }

    private static bool HasEffectiveSpacingAdjustmentsByScalar(SvgTextBase svgTextBase, string text)
    {
        var hasLetterSpacing = HasSpacingAdjustment(svgTextBase.LetterSpacing);
        var hasWordSpacing = HasSpacingAdjustment(svgTextBase.WordSpacing);
        if (!hasLetterSpacing && !hasWordSpacing)
        {
            return false;
        }

        var codepointCount = 0;
        var hasLetterSpacingCandidate = false;
        var hasWordSpacingCandidate = false;
        var hasCursiveCodepoint = false;
        var hasSupportedNonWhitespaceCodepoint = false;
        var hasPreviousScalar = false;
        var previousScalar = 0;
        var charIndex = 0;

        while (TryReadNextScalar(text, ref charIndex, out var scalar))
        {
            codepointCount++;
            if (hasPreviousScalar)
            {
                if (hasLetterSpacing && !IsCursiveTrackingScalar(previousScalar))
                {
                    hasLetterSpacingCandidate = true;
                }

                if (hasWordSpacing && IsWhitespaceScalar(previousScalar))
                {
                    hasWordSpacingCandidate = true;
                }
            }

            if (!IsWhitespaceScalar(scalar))
            {
                if (IsCursiveTrackingScalar(scalar))
                {
                    hasCursiveCodepoint = true;
                }
                else
                {
                    hasSupportedNonWhitespaceCodepoint = true;
                }
            }

            hasPreviousScalar = true;
            previousScalar = scalar;
        }

        if (codepointCount < 2)
        {
            return false;
        }

        var suppressesLetterSpacing = hasCursiveCodepoint && !hasSupportedNonWhitespaceCodepoint;
        return (hasLetterSpacing && !suppressesLetterSpacing && hasLetterSpacingCandidate) ||
               (hasWordSpacing && hasWordSpacingCandidate);
    }

    private static bool HasEffectiveSpacingAdjustments(SvgTextBase svgTextBase, IReadOnlyList<string> codepoints)
    {
        if (codepoints.Count < 2)
        {
            return false;
        }

        var hasLetterSpacing = HasSpacingAdjustment(svgTextBase.LetterSpacing) && !SuppressesLetterSpacingForRun(codepoints);
        var hasWordSpacing = HasSpacingAdjustment(svgTextBase.WordSpacing);
        if (!hasLetterSpacing && !hasWordSpacing)
        {
            return false;
        }

        for (var i = 0; i < codepoints.Count - 1; i++)
        {
            if (hasLetterSpacing && SupportsLetterSpacing(codepoints[i]))
            {
                return true;
            }

            if (hasWordSpacing && IsWhitespaceCodepoint(codepoints[i]))
            {
                return true;
            }
        }

        return false;
    }

    private static bool SuppressesLetterSpacingForRun(string text)
    {
        return !string.IsNullOrEmpty(text) && SuppressesLetterSpacingForRun(SplitCodepointsReadOnly(text));
    }

    private static bool ContainsCursiveTrackingCodepoint(string text)
    {
        if (string.IsNullOrEmpty(text))
        {
            return false;
        }

        var charIndex = 0;
        while (TryReadNextScalar(text, ref charIndex, out var scalar))
        {
            if (IsCursiveTrackingScalar(scalar))
            {
                return true;
            }
        }

        return false;
    }

    private static bool ContainsEmojiPresentationCodepoint(string text)
    {
        if (string.IsNullOrEmpty(text))
        {
            return false;
        }

        var charIndex = 0;
        while (TryReadNextScalar(text, ref charIndex, out var scalar))
        {
            if (IsEmojiPresentationScalar(scalar))
            {
                return true;
            }
        }

        return false;
    }

    private static bool ContainsBrowserCompatibleRunCodepoint(string text)
    {
        var charIndex = 0;
        while (TryReadNextScalar(text, ref charIndex, out var scalar))
        {
            if (IsEmojiPresentationScalar(scalar) || IsCursiveTrackingScalar(scalar))
            {
                return true;
            }
        }

        return false;
    }

    private static bool SuppressesLetterSpacingForRun(IReadOnlyList<string> codepoints)
    {
        var hasCursiveCodepoint = false;
        var hasSupportedNonWhitespaceCodepoint = false;
        for (var i = 0; i < codepoints.Count; i++)
        {
            var codepoint = codepoints[i];
            if (string.IsNullOrEmpty(codepoint) || IsWhitespaceCodepoint(codepoint))
            {
                continue;
            }

            if (IsCursiveTrackingCodepoint(codepoint))
            {
                hasCursiveCodepoint = true;
                continue;
            }

            if (SupportsLetterSpacing(codepoint))
            {
                hasSupportedNonWhitespaceCodepoint = true;
            }
        }

        return hasCursiveCodepoint && !hasSupportedNonWhitespaceCodepoint;
    }

    private static bool HasOwnTextLengthAdjustment(SvgTextBase svgTextBase)
    {
        return svgTextBase.TryGetAttribute("textLength", out var rawTextLength) &&
               !string.IsNullOrWhiteSpace(rawTextLength);
    }

    private static bool TryGetOwnTextLength(SvgTextBase svgTextBase, SKRect viewport, bool isVertical, out float specifiedLength)
    {
        specifiedLength = 0f;
        if (!HasOwnTextLengthAdjustment(svgTextBase))
        {
            return false;
        }

        specifiedLength = svgTextBase.TextLength.ToDeviceValue(
            isVertical ? UnitRenderingType.Vertical : UnitRenderingType.Horizontal,
            svgTextBase,
            viewport);
        return specifiedLength > 0f;
    }

    private static SvgTextLengthAdjust GetOwnLengthAdjust(SvgTextBase svgTextBase)
    {
        return svgTextBase.TryGetAttribute("lengthAdjust", out var rawLengthAdjust) &&
               !string.IsNullOrWhiteSpace(rawLengthAdjust)
            ? svgTextBase.LengthAdjust
            : SvgTextLengthAdjust.Spacing;
    }

    private static bool HasSpacingAdjustment(SvgUnit spacing)
    {
        return spacing != SvgUnit.None &&
               spacing != SvgUnit.Empty &&
               spacing.Value != 0f;
    }

    private static float ResolveSpacingValue(SvgTextBase svgTextBase, SvgUnit spacing, SKRect geometryBounds, float clusterAdvance)
    {
        if (spacing == SvgUnit.None || spacing == SvgUnit.Empty)
        {
            return 0f;
        }

        if (spacing.Type == SvgUnitType.Percentage)
        {
            var basis = ResolveSpacingPercentageBasis(svgTextBase, geometryBounds, clusterAdvance);
            return basis * (spacing.Value / 100f);
        }

        return spacing.ToDeviceValue(UnitRenderingType.Horizontal, svgTextBase, geometryBounds);
    }

    private static float ResolveSpacingPercentageBasis(SvgTextBase svgTextBase, SKRect geometryBounds, float fallbackAdvance)
    {
        var metricsPaint = CreateTextMetricsPaint(svgTextBase, geometryBounds);
        return metricsPaint.TextSize > 0f
            ? metricsPaint.TextSize * 1.5f
            : Math.Max(0f, fallbackAdvance);
    }

    private static bool IsWhitespaceCodepoint(string codepoint)
    {
        return codepoint.Length > 0 && char.IsWhiteSpace(codepoint, 0);
    }

    private static bool IsTextPathWhitespace(
        bool isSimpleAsciiText,
        string text,
        IReadOnlyList<string> codepoints,
        int index)
    {
        return isSimpleAsciiText
            ? (uint)index < (uint)text.Length && char.IsWhiteSpace(text[index])
            : IsWhitespaceCodepoint(codepoints[index]);
    }

    private static bool SupportsLetterSpacing(string codepoint)
    {
        if (string.IsNullOrEmpty(codepoint))
        {
            return false;
        }

        return !IsCursiveTrackingCodepoint(codepoint);
    }

    private static bool SupportsTextPathLetterSpacing(
        bool isSimpleAsciiText,
        string text,
        IReadOnlyList<string> codepoints,
        int index)
    {
        return isSimpleAsciiText
            ? (uint)index < (uint)text.Length
            : SupportsLetterSpacing(codepoints[index]);
    }
}

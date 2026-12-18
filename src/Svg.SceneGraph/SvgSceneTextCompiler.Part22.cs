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

    private static bool CanUseInlineSizeTextOverflowLayout(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        if (!HasInlineSizeLayout(svgTextBase) ||
            runs.Count == 0 ||
            (HasOwnTextLengthAdjustment(svgTextBase) &&
             AllowsInlineSizeWrapping(svgTextBase) &&
             !HasExplicitLineBreakRun(runs)))
        {
            return false;
        }

        var canIgnoreRootTextLength = HasOwnTextLengthAdjustment(svgTextBase) &&
                                      HasExplicitLineBreakRun(runs);
        var combinedText = string.Concat(runs.Select(static run => run.Text));
        if (SvgTextBidiResolver.NeedsVisualOrdering(svgTextBase, combinedText) &&
            !CanUseInlineSizeBidiOrdering(svgTextBase, combinedText))
        {
            return false;
        }

        for (var i = 0; i < runs.Count; i++)
        {
            if ((!ReferenceEquals(runs[i].StyleSource, svgTextBase) && HasActiveShapeTextLayout(runs[i].StyleSource)) ||
                !CanPrepareInlineSizeTextRun(
                    runs[i],
                    geometryBounds,
                    assetLoader,
                    canIgnoreRootTextLength && ReferenceEquals(runs[i].StyleSource, svgTextBase)))
            {
                return false;
            }
        }

        return true;
    }

    private static bool HasExplicitLineBreakRun(IReadOnlyList<SequentialTextRun> runs)
    {
        for (var i = 0; i < runs.Count; i++)
        {
            if (runs[i].Text.IndexOf('\n') >= 0)
            {
                return true;
            }
        }

        return false;
    }

    private static bool IsInlineSizeBreakOpportunityWhitespace(
        string codepoint,
        string? previousCodepoint = null,
        string? nextCodepoint = null,
        bool insideBidiFormatting = false)
    {
        return SvgTextLineBreakPlanner.IsBreakOpportunityWhitespace(
            codepoint,
            previousCodepoint,
            nextCodepoint,
            insideBidiFormatting);
    }

    private static bool IsInlineSizeInvisibleBreakOpportunity(
        string codepoint,
        string? previousCodepoint = null,
        string? nextCodepoint = null,
        bool insideBidiFormatting = false)
    {
        return SvgTextLineBreakPlanner.IsInvisibleBreakOpportunity(
            codepoint,
            previousCodepoint,
            nextCodepoint,
            insideBidiFormatting);
    }

    private static int UpdateInlineSizeBidiFormattingDepth(int depth, string codepoint)
    {
        return SvgTextLineBreakPlanner.UpdateBidiFormattingDepth(depth, codepoint);
    }

    private static bool IsInlineSizeNoBreakAdjacentFormatControl(string? codepoint)
    {
        return SvgTextLineBreakPlanner.IsNoBreakAdjacentFormatControl(codepoint);
    }

    private static InlineSizeLineBreakOptions GetInlineSizeLineBreakOptions(SvgTextBase styleSource)
    {
        var overflowWrap = styleSource.ComputedStyle.OverflowWrap;
        var wordBreak = styleSource.ComputedStyle.WordBreak;
        var lineBreak = styleSource.ComputedStyle.LineBreak;
        return new InlineSizeLineBreakOptions(
            OverflowWrapAnywhere: IsCssIdentifier(overflowWrap, "anywhere", "break-word") ||
                                  IsCssIdentifier(wordBreak, "break-word"),
            WordBreakBreakAll: IsCssIdentifier(wordBreak, "break-all"),
            WordBreakKeepAll: IsCssIdentifier(wordBreak, "keep-all"),
            LineBreakAnywhere: IsCssIdentifier(lineBreak, "anywhere"),
            LineBreakLoose: IsCssIdentifier(lineBreak, "loose"),
            StrictLineBreak: IsCssIdentifier(lineBreak, "strict"));
    }

    private static bool IsCssIdentifier(string? value, params string[] identifiers)
    {
        for (var i = 0; i < identifiers.Length; i++)
        {
            if (string.Equals(value, identifiers[i], StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }
        }

        return false;
    }

    private static bool IsInlineSizeCharacterBreakOpportunity(
        IReadOnlyList<string> codepoints,
        int index,
        InlineSizeLineBreakOptions options)
    {
        return AllowsInlineSizeSoftWrapOpportunity(codepoints, index, options);
    }

    private static bool CanBreakAfterInlineSizeCodepoint(
        IReadOnlyList<string> codepoints,
        int index,
        bool ignoreLineBreakProhibitions)
    {
        var currentScalar = char.ConvertToUtf32(codepoints[index], 0);
        if (IsCombiningOrJoiningCodepoint(currentScalar) ||
            (!ignoreLineBreakProhibitions && IsLineBreakProhibitedAfter(currentScalar, default)))
        {
            return false;
        }

        if (index + 1 >= codepoints.Count)
        {
            return true;
        }

        var nextScalar = char.ConvertToUtf32(codepoints[index + 1], 0);
        return !IsCombiningOrJoiningCodepoint(nextScalar) &&
               (ignoreLineBreakProhibitions || !IsLineBreakProhibitedBefore(nextScalar, default));
    }

    private static bool IsDashInlineBreakCodepoint(int scalar)
    {
        return scalar is 0x002D or 0x058A or 0x05BE or 0x1400 or 0x1806 or 0x2010 or 0x2012 or 0x2013 or 0x2014 or 0x2E17 or 0x30A0 or 0xFE31 or 0xFE32 or 0xFE58 or 0xFE63 or 0xFF0D or 0x10EAD;
    }

    private static bool IsCjkInlineBreakCodepoint(int scalar)
    {
        return scalar switch
        {
            >= 0x3040 and <= 0x30FF => true,
            >= 0x31F0 and <= 0x31FF => true,
            >= 0x3400 and <= 0x4DBF => true,
            >= 0x4E00 and <= 0x9FFF => true,
            >= 0xAC00 and <= 0xD7AF => true,
            >= 0xF900 and <= 0xFAFF => true,
            >= 0x20000 and <= 0x2A6DF => true,
            >= 0x2A700 and <= 0x2B73F => true,
            >= 0x2B740 and <= 0x2B81F => true,
            >= 0x2B820 and <= 0x2CEAF => true,
            >= 0x2CEB0 and <= 0x2EBEF => true,
            >= 0x30000 and <= 0x3134F => true,
            _ => false
        };
    }

    private static bool IsLineBreakAllowedAfterPunctuation(int scalar)
    {
        return scalar switch
        {
            0x0021 or 0x0025 or 0x0029 or 0x002C or 0x002E or 0x003A or 0x003B or 0x003F or 0x005D or 0x007D => true,
            0x2019 or 0x201D => true,
            0x3001 or 0x3002 or 0x3005 or 0x3009 or 0x300B or 0x300D or 0x300F => true,
            0x3011 or 0x3015 or 0x3017 or 0x3019 or 0x301B or 0x301E or 0x301F => true,
            0xFF01 or 0xFF05 or 0xFF09 or 0xFF0C or 0xFF0E or 0xFF1A or 0xFF1B or 0xFF1F or 0xFF3D or 0xFF5D => true,
            _ => false
        };
    }

    private static bool IsLineBreakProhibitedBefore(int scalar, InlineSizeLineBreakOptions options)
    {
        return scalar switch
        {
            0x0021 or 0x0025 or 0x0029 or 0x002C or 0x002E or 0x003A or 0x003B or 0x003F or 0x005D or 0x007D => true,
            0x2019 or 0x201D => true,
            0x3001 or 0x3002 or 0x3005 or 0x3009 or 0x300B or 0x300D or 0x300F => true,
            0x3011 or 0x3015 or 0x3017 or 0x3019 or 0x301B or 0x301E or 0x301F => true,
            0xFF01 or 0xFF05 or 0xFF09 or 0xFF0C or 0xFF0E or 0xFF1A or 0xFF1B or 0xFF1F or 0xFF3D or 0xFF5D => true,
            _ => options.StrictLineBreak && IsStrictLineBreakProhibitedBefore(scalar)
        };
    }

    private static bool IsLineBreakProhibitedAfter(int scalar, InlineSizeLineBreakOptions options)
    {
        return scalar switch
        {
            0x0028 or 0x005B or 0x007B => true,
            0x2018 or 0x201C => true,
            0x3008 or 0x300A or 0x300C or 0x300E or 0x3010 or 0x3014 or 0x3016 or 0x3018 or 0x301A => true,
            0xFF08 or 0xFF3B or 0xFF5B => true,
            _ => false
        };
    }

    private static bool IsStrictLineBreakProhibitedBefore(int scalar)
    {
        return scalar switch
        {
            0x3041 or 0x3043 or 0x3045 or 0x3047 or 0x3049 or 0x3063 or 0x3083 or 0x3085 or 0x3087 or 0x308E => true,
            0x3095 or 0x3096 => true,
            0x30A1 or 0x30A3 or 0x30A5 or 0x30A7 or 0x30A9 or 0x30C3 or 0x30E3 or 0x30E5 or 0x30E7 or 0x30EE => true,
            0x30F5 or 0x30F6 => true,
            0x31F0 or 0x31F1 or 0x31F2 or 0x31F3 or 0x31F4 or 0x31F5 or 0x31F6 or 0x31F7 or 0x31F8 or 0x31F9 or 0x31FA or 0x31FB or 0x31FC or 0x31FD or 0x31FE or 0x31FF => true,
            0xFF67 or 0xFF68 or 0xFF69 or 0xFF6A or 0xFF6B or 0xFF6C or 0xFF6D or 0xFF6E or 0xFF6F => true,
            _ => false
        };
    }

    private static bool IsCombiningOrJoiningCodepoint(int scalar)
    {
        return SvgTextBoundaryResolver.Default.IsCombiningOrJoiningCodepoint(scalar);
    }

    private static bool CanPrepareInlineSizeTextRun(
        SequentialTextRun run,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool ignoreOwnTextLength = false)
    {
        if (!IsVerticalWritingMode(run.StyleSource))
        {
            return CanPrepareSequentialTextRun(run, geometryBounds, assetLoader, ignoreOwnTextLength);
        }

        return (!HasOwnTextLengthAdjustment(run.StyleSource) || ignoreOwnTextLength) &&
               !HasEffectiveSpacingAdjustments(run.StyleSource, run.Text);
    }

    private static bool HasActiveShapeTextLayout(SvgTextBase svgTextBase)
    {
        return HasNonNoneCssTextProperty(svgTextBase.ShapeInside);
    }

    private static bool HasNonNoneCssTextProperty(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        var trimmed = value!.Trim();
        return !trimmed.Equals("none", StringComparison.OrdinalIgnoreCase) &&
               !trimmed.Equals("auto", StringComparison.OrdinalIgnoreCase);
    }

    private static bool HasFiniteVerticalBounds(SKRect bounds)
    {
        return !float.IsNaN(bounds.Top) &&
               !float.IsNaN(bounds.Bottom) &&
               !float.IsInfinity(bounds.Top) &&
               !float.IsInfinity(bounds.Bottom);
    }

    private static bool HasFiniteHorizontalBounds(SKRect bounds)
    {
        return !float.IsNaN(bounds.Left) &&
               !float.IsNaN(bounds.Right) &&
               !float.IsInfinity(bounds.Left) &&
               !float.IsInfinity(bounds.Right);
    }

    private static bool TryCreateInlineSizeTextArea(
        SvgTextBase svgTextBase,
        IReadOnlyList<PreparedSequentialRun> preparedRuns,
        float currentX,
        float currentY,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        SKTextAlign textAlign,
        out InlineSizeTextArea? textArea,
        out float firstLineBlockCoordinate)
    {
        textArea = null;
        var isVertical = IsVerticalWritingMode(svgTextBase);
        firstLineBlockCoordinate = isVertical ? currentX : currentY;

        if (TryCreateShapeInsideTextArea(
                svgTextBase,
                preparedRuns,
                viewport,
                geometryBounds,
                assetLoader,
                isVertical,
                out textArea,
                out var shapeFirstLineBlockCoordinate))
        {
            firstLineBlockCoordinate = shapeFirstLineBlockCoordinate;
            return true;
        }

        if (HasActiveShapeTextLayout(svgTextBase))
        {
            return false;
        }

        if (!TryGetInlineSize(svgTextBase, viewport, assetLoader, isVertical, out var inlineSize) ||
            inlineSize <= 0f)
        {
            return false;
        }

        if (!TryResolveShapeSubtractShapes(svgTextBase, viewport, geometryBounds, assetLoader, isVertical, out var subtractShapes))
        {
            return false;
        }

        if (isVertical)
        {
            var contentStartY = GetAlignedStartCoordinate(currentY, inlineSize, textAlign);
            var flow = GetInlineSizeFlow(svgTextBase);
            textArea = new InlineSizeTextArea(
                new SKRect(float.NegativeInfinity, contentStartY, float.PositiveInfinity, contentStartY + inlineSize),
                insideShape: null,
                subtractShapes: subtractShapes,
                isShapeInside: false,
                isVertical: true,
                flow: flow,
                isInlineDirectionReversed: GetInlineAdvanceDirection(svgTextBase) < 0);
        }
        else
        {
            var contentStartX = GetAlignedStartCoordinate(currentX, inlineSize, textAlign);
            textArea = new InlineSizeTextArea(
                new SKRect(contentStartX, float.NegativeInfinity, contentStartX + inlineSize, float.PositiveInfinity),
                insideShape: null,
                subtractShapes: subtractShapes,
                isShapeInside: false,
                isVertical: false,
                flow: GetInlineSizeFlow(svgTextBase));
        }

        return true;
    }

    private static bool TryCreateShapeInsideTextArea(
        SvgTextBase svgTextBase,
        IReadOnlyList<PreparedSequentialRun> preparedRuns,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool isVertical,
        out InlineSizeTextArea? textArea,
        out float firstLineBlockCoordinate)
    {
        textArea = null;
        firstLineBlockCoordinate = 0f;
        if (!HasNonNoneCssTextProperty(svgTextBase.ShapeInside))
        {
            return false;
        }

        var shapePadding = ResolveShapeSpacing(svgTextBase, "shape-padding", viewport, assetLoader, isVertical);
        if (!TryResolveShapeTextShapes(svgTextBase, svgTextBase.ShapeInside, viewport, geometryBounds, assetLoader, shapePadding, 0f, isVertical, out var shapes) ||
            shapes.Length == 0)
        {
            return false;
        }

        if (!TryResolveShapeSubtractShapes(svgTextBase, viewport, geometryBounds, assetLoader, isVertical, out var subtractShapes))
        {
            return false;
        }

        var bounds = GetShapeTextBounds(shapes);
        var firstBaselineOffset = GetShapeInsideFirstBaselineOffset(preparedRuns, geometryBounds, assetLoader);
        var firstShapeBounds = shapes[0].EffectiveBounds;
        var flow = GetInlineSizeFlow(svgTextBase);
        firstLineBlockCoordinate = isVertical
            ? GetInlineSizeBlockProgression(flow) < 0
                ? firstShapeBounds.Right - firstBaselineOffset
                : firstShapeBounds.Left + firstBaselineOffset
            : firstShapeBounds.Top + firstBaselineOffset;
        textArea = new InlineSizeTextArea(
            bounds,
            shapes,
            subtractShapes,
            isShapeInside: true,
            isVertical: isVertical,
            flow: flow,
            shapeFirstBaselineOffset: firstBaselineOffset,
            isInlineDirectionReversed: isVertical && GetInlineAdvanceDirection(svgTextBase) < 0);
        return true;
    }

    private static bool TryResolveShapeSubtractShapes(
        SvgTextBase svgTextBase,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool isVertical,
        out InlineSizeTextShape[] subtractShapes)
    {
        subtractShapes = Array.Empty<InlineSizeTextShape>();
        if (!HasNonNoneCssTextProperty(svgTextBase.ShapeSubtract))
        {
            return true;
        }

        var shapeMargin = ResolveShapeSpacing(svgTextBase, "shape-margin", viewport, assetLoader, isVertical);
        return TryResolveShapeTextShapes(svgTextBase, svgTextBase.ShapeSubtract, viewport, geometryBounds, assetLoader, 0f, shapeMargin, isVertical, out subtractShapes, skipInvalidTokens: true);
    }

    private static bool TryResolveShapeTextShapes(
        SvgTextBase svgTextBase,
        string? value,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        float padding,
        float margin,
        bool isVertical,
        out InlineSizeTextShape[] shapes,
        bool skipInvalidTokens = false)
    {
        shapes = Array.Empty<InlineSizeTextShape>();
        if (string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        var tokens = SplitCssShapeReferenceList(value!);
        if (tokens.Length == 0)
        {
            return false;
        }

        var resolvedShapes = new List<InlineSizeTextShape>(tokens.Length);
        for (var i = 0; i < tokens.Length; i++)
        {
            if (!TryResolveShapeTextShapeToken(svgTextBase, tokens[i], viewport, geometryBounds, assetLoader, padding, margin, isVertical, out var shape) ||
                shape.Bounds.Width <= 0f ||
                shape.Bounds.Height <= 0f)
            {
                if (skipInvalidTokens)
                {
                    continue;
                }

                return false;
            }

            resolvedShapes.Add(shape);
        }

        shapes = resolvedShapes.ToArray();
        return skipInvalidTokens || shapes.Length > 0;
    }

    private static bool TryResolveShapeTextShapeToken(
        SvgTextBase svgTextBase,
        string value,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        float padding,
        float margin,
        bool isVertical,
        out InlineSizeTextShape shape)
    {
        if (TryResolveBasicShapeTextShape(svgTextBase, value, viewport, geometryBounds, assetLoader, padding, margin, out shape))
        {
            return true;
        }

        if (TryCreateCssReferenceUri(value, out var uri) &&
            TryResolveShapeTextShape(svgTextBase, uri, viewport, assetLoader, padding, margin, isVertical, out shape))
        {
            return true;
        }

        return TryResolveImageShapeTextShape(svgTextBase, value, viewport, geometryBounds, assetLoader, padding, margin, out shape);
    }

    private static bool TryResolveImageShapeTextShape(
        SvgTextBase svgTextBase,
        string value,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        float padding,
        float margin,
        out InlineSizeTextShape shape)
    {
        shape = default;
        if (!TryParseImageShapeToken(value, out var href, out var shapeBoxKeyword))
        {
            return false;
        }

        var image = SvgService.GetImage(href, svgTextBase, assetLoader);
        if (image is not SKImage skImage ||
            skImage.Data is null ||
            !TryResolveImageShapeAlpha(skImage, assetLoader, out var imageWidth, out var imageHeight, out var alpha))
        {
            return false;
        }

        SKRect referenceBox;
        if (string.IsNullOrWhiteSpace(shapeBoxKeyword))
        {
            referenceBox = SKRect.Create(0f, 0f, imageWidth, imageHeight);
        }
        else if (!TryResolveShapeBoxKeyword(svgTextBase, shapeBoxKeyword, viewport, geometryBounds, out referenceBox, out _))
        {
            return false;
        }

        if (!SvgCssShapeImageSampler.TryCreateAlphaPath(imageWidth, imageHeight, alpha, referenceBox, ResolveShapeImageThreshold(svgTextBase), out var path))
        {
            return false;
        }

        var samples = BuildPathSamples(path);
        var bounds = samples.Count > 0 ? GetPathSampleBounds(samples) : path.Bounds;
        shape = new InlineSizeTextShape(bounds, samples.ToArray(), padding, margin, path.FillType);
        return bounds.Width > 0f && bounds.Height > 0f;
    }

    private static bool TryResolveImageShapeAlpha(
        SKImage image,
        ISvgAssetLoader assetLoader,
        out int width,
        out int height,
        out byte[] alpha)
    {
        if (assetLoader is ISvgImageAlphaProvider alphaProvider &&
            alphaProvider.TryGetImageAlpha(image, out width, out height, out alpha) &&
            width > 0 &&
            height > 0 &&
            alpha.Length >= width * height)
        {
            return true;
        }

        if (SvgCssShapeImageSampler.TryDecodeAlpha(image.Data, out width, out height, out alpha))
        {
            return true;
        }

        width = 0;
        height = 0;
        alpha = Array.Empty<byte>();
        return false;
    }
}

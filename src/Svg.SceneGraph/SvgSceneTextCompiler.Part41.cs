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

    private static bool TryUseAlreadyPreparedText(
        string value,
        SvgTextWhiteSpaceModel whiteSpace,
        bool trimLeadingWhitespace,
        bool trimTrailingWhitespace,
        out string preparedValue)
    {
        preparedValue = value;
        if (whiteSpace.DiscardsDocumentWhiteSpace)
        {
            return false;
        }

        if (value.Length == 0)
        {
            return true;
        }

        // The shortcut must agree with the full path: collapsing white space also trims at a requested leading or
        // trailing edge (xml:space default), so `a <tspan> b</tspan>` keeps a single space, as in Chrome.
        var collapsesEdges = !whiteSpace.PreservesTextWhitespace;
        if (trimLeadingWhitespace &&
            (whiteSpace.TrimsLeadingWhitespace || collapsesEdges) &&
            IsCssDocumentWhiteSpace(value[0]))
        {
            return false;
        }

        if (trimTrailingWhitespace &&
            (whiteSpace.TrimsTrailingWhitespace || collapsesEdges) &&
            IsCssDocumentWhiteSpace(value[value.Length - 1]))
        {
            return false;
        }

        var collapsesSpaces = !whiteSpace.PreservesTextWhitespace;
        var previousWasSpace = false;
        for (var i = 0; i < value.Length; i++)
        {
            var ch = value[i];
            if (ch is '\r' or '\n' or '\t' or '\f')
            {
                return false;
            }

            if (collapsesSpaces && ch == ' ')
            {
                if (previousWasSpace)
                {
                    return false;
                }

                previousWasSpace = true;
                continue;
            }

            previousWasSpace = false;
        }

        return true;
    }

    private static SvgTextWhiteSpaceModel GetTextWhiteSpaceModel(SvgTextBase svgTextBase)
    {
        if (HasDeclaredWhiteSpace(svgTextBase))
        {
            return GetInlineSizeWhiteSpaceModel(svgTextBase);
        }

        return svgTextBase.SpaceHandling == XmlSpaceHandling.Preserve
            ? SvgTextWhiteSpaceModel.FromLegacy(SvgWhiteSpace.Pre)
            : SvgTextWhiteSpaceModel.FromLegacy(svgTextBase.WhiteSpace);
    }

    private static string NormalizeTextWhiteSpace(string value, SvgTextWhiteSpaceModel whiteSpace, bool preserveLineBreaks)
    {
        var builder = new StringBuilder(value)
            .Replace("\r\n", "\n")
            .Replace('\r', '\n');

        switch (whiteSpace.Collapse)
        {
            case SvgTextWhiteSpaceCollapseMode.Preserve:
            case SvgTextWhiteSpaceCollapseMode.BreakSpaces:
                if (!preserveLineBreaks)
                {
                    builder.Replace('\n', ' ');
                }

                builder.Replace('\t', ' ');
                return builder.ToString();

            case SvgTextWhiteSpaceCollapseMode.PreserveBreaks:
                if (!preserveLineBreaks)
                {
                    builder.Replace('\n', ' ');
                }

                builder.Replace('\t', ' ');
                return builder.ToString();

            case SvgTextWhiteSpaceCollapseMode.PreserveSpaces:
            case SvgTextWhiteSpaceCollapseMode.Collapse:
            case SvgTextWhiteSpaceCollapseMode.Discard:
            default:
                return builder
                    .Replace('\n', ' ')
                    .Replace('\t', ' ')
                    .ToString();
        }
    }

    private static string ApplyWhiteSpaceTrim(
        string value,
        SvgTextWhiteSpaceModel whiteSpace,
        bool trimLeadingWhitespace,
        bool trimTrailingWhitespace)
    {
        if (whiteSpace.Trim.HasFlag(SvgTextWhiteSpaceTrimMode.DiscardInner))
        {
            value = TrimCssDocumentWhiteSpaceAroundLineBreaks(value);
        }

        if (trimLeadingWhitespace && whiteSpace.TrimsLeadingWhitespace)
        {
            value = TrimCssDocumentWhiteSpaceStart(value);
        }

        if (trimTrailingWhitespace && whiteSpace.TrimsTrailingWhitespace)
        {
            value = TrimCssDocumentWhiteSpaceEnd(value);
        }

        return value;
    }

    private static bool IsCssDocumentWhiteSpaceOnly(string value)
    {
        if (value.Length == 0)
        {
            return true;
        }

        for (var i = 0; i < value.Length; i++)
        {
            if (!IsCssDocumentWhiteSpace(value[i]))
            {
                return false;
            }
        }

        return true;
    }

    private static bool IsCssDocumentWhiteSpace(char ch)
    {
        return ch is ' ' or '\t' or '\n' or '\r' or '\f';
    }

    private static string TrimCssDocumentWhiteSpace(string value)
    {
        return TrimCssDocumentWhiteSpaceEnd(TrimCssDocumentWhiteSpaceStart(value));
    }

    private static string TrimCssDocumentWhiteSpaceStart(string value)
    {
        var start = 0;
        while (start < value.Length && IsCssDocumentWhiteSpace(value[start]))
        {
            start++;
        }

        return start == 0 ? value : value.Substring(start);
    }

    private static string TrimCssDocumentWhiteSpaceEnd(string value)
    {
        var end = value.Length;
        while (end > 0 && IsCssDocumentWhiteSpace(value[end - 1]))
        {
            end--;
        }

        return end == value.Length ? value : value.Substring(0, end);
    }

    private static string RemoveCssDocumentWhiteSpace(string value)
    {
        var builder = new StringBuilder(value.Length);
        for (var i = 0; i < value.Length; i++)
        {
            if (!IsCssDocumentWhiteSpace(value[i]))
            {
                builder.Append(value[i]);
            }
        }

        return builder.ToString();
    }

    private static string TrimCssDocumentWhiteSpaceAroundLineBreaks(string value)
    {
        if (value.IndexOf('\n') < 0)
        {
            return value;
        }

        var builder = new StringBuilder(value.Length);
        for (var i = 0; i < value.Length; i++)
        {
            if (value[i] != '\n')
            {
                builder.Append(value[i]);
                continue;
            }

            while (builder.Length > 0 && IsCssDocumentWhiteSpace(builder[builder.Length - 1]) && builder[builder.Length - 1] != '\n')
            {
                builder.Length--;
            }

            builder.Append('\n');
            while (i + 1 < value.Length && IsCssDocumentWhiteSpace(value[i + 1]) && value[i + 1] != '\n')
            {
                i++;
            }
        }

        return builder.ToString();
    }

    private static bool PreservesTextWhitespace(SvgTextBase svgTextBase)
    {
        if (HasDeclaredWhiteSpace(svgTextBase))
        {
            var model = GetInlineSizeWhiteSpaceModel(svgTextBase);
            return !model.DiscardsDocumentWhiteSpace && model.PreservesTextWhitespace;
        }

        return svgTextBase.SpaceHandling == XmlSpaceHandling.Preserve ||
               svgTextBase.WhiteSpace is SvgWhiteSpace.Pre or SvgWhiteSpace.PreWrap or SvgWhiteSpace.BreakSpaces;
    }

    private static bool UsesPreLineWhitespace(SvgTextBase svgTextBase)
    {
        return HasDeclaredWhiteSpace(svgTextBase)
            ? GetInlineSizeWhiteSpaceModel(svgTextBase).Collapse == SvgTextWhiteSpaceCollapseMode.PreserveBreaks
            : svgTextBase.WhiteSpace == SvgWhiteSpace.PreLine;
    }

    private static bool UsesPreLineWhitespaceInTextSubtree(SvgTextBase svgTextBase)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        if (UsesPreLineWhitespace(svgTextBase))
        {
            return true;
        }

        var contentNodes = GetContentNodeList(svgTextBase);
        for (var i = 0; i < contentNodes.Count; i++)
        {
            if (contentNodes[i] is SvgTextBase childTextBase &&
                UsesPreLineWhitespaceInTextSubtree(childTextBase))
            {
                return true;
            }
        }

        return false;
    }

    private static bool PreservesInlineLineBreaks(SvgTextBase svgTextBase)
    {
        return HasDeclaredWhiteSpace(svgTextBase)
            ? GetInlineSizeWhiteSpaceModel(svgTextBase).PreservesSegmentBreaks
            : svgTextBase.WhiteSpace is SvgWhiteSpace.PreLine or SvgWhiteSpace.PreWrap or SvgWhiteSpace.BreakSpaces;
    }

    private static bool PreservesInlineLineBreaksInTextSubtree(SvgTextBase svgTextBase)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        if (PreservesInlineLineBreaks(svgTextBase))
        {
            return true;
        }

        var contentNodes = GetContentNodeList(svgTextBase);
        for (var i = 0; i < contentNodes.Count; i++)
        {
            if (contentNodes[i] is SvgTextBase childTextBase &&
                PreservesInlineLineBreaksInTextSubtree(childTextBase))
            {
                return true;
            }
        }

        return false;
    }

    private static bool HasDeclaredWhiteSpace(SvgElement element)
    {
        for (var current = element; current is not null; current = current.Parent)
        {
            if ((current.TryGetOwnCascadedStyleValue("white-space", out var value) ||
                 current.TryGetOwnCascadedStyleValue("white-space-collapse", out value) ||
                 current.TryGetOwnCascadedStyleValue("text-wrap-mode", out value) ||
                 current.TryGetOwnCascadedStyleValue("white-space-trim", out value)) &&
                !string.IsNullOrWhiteSpace(value))
            {
                return true;
            }
        }

        return false;
    }

    private static bool CollapsesTextWhitespace(SvgTextBase svgTextBase)
    {
        return !PreservesTextWhitespace(svgTextBase);
    }

    private static string? PrepareResolvedContent(SvgTextBase svgTextBase, string? value, bool trimLeadingWhitespace, bool previousEndedWithSpace)
    {
        var prepared = PrepareText(svgTextBase, value, trimLeadingWhitespace);
        if (previousEndedWithSpace &&
            CollapsesTextWhitespace(svgTextBase) &&
            !string.IsNullOrEmpty(prepared) &&
            prepared![0] == ' ')
        {
            prepared = prepared.TrimStart(' ');
        }

        return prepared;
    }

    private static bool TryDrawFlattenedRotatedSvgFontLayout(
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
        if (!assetLoader.EnableSvgFonts ||
            IsVerticalWritingMode(svgTextBase) ||
            GetTextAnchorAlign(svgTextBase, geometryBounds) != SKTextAlign.Left ||
            HasOwnTextLengthAdjustment(svgTextBase) ||
            !ContainsRotateValuesInTextSubtree(svgTextBase) ||
            !TryCollectFlattenedTextCodepointsWithRotations(svgTextBase, trimLeadingWhitespaceAtStart, viewport, assetLoader, out var flattenedCodepoints) ||
            flattenedCodepoints.Count == 0 ||
            !flattenedCodepoints.Any(static codepoint => codepoint.Rotation.HasValue))
        {
            return false;
        }

        var codepoints = flattenedCodepoints.Select(static codepoint => codepoint.Codepoint).ToArray();
        var text = string.Concat(codepoints);
        var metricsPaint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, metricsPaint);
        metricsPaint.TextAlign = SKTextAlign.Left;
        if (!SvgFontTextRenderer.TryGetLayout(svgTextBase, text, metricsPaint, assetLoader, out var fullLayout) ||
            fullLayout is null)
        {
            return false;
        }

        var naturalAdvances = MeasureNaturalCodepointAdvances(svgTextBase, text, codepoints, geometryBounds, assetLoader);
        if (naturalAdvances.Length != flattenedCodepoints.Count)
        {
            return false;
        }

        var activeX = currentX;
        var activeY = currentY;
        var placements = new PositionedCodepointPlacement[flattenedCodepoints.Count];
        for (var i = 0; i < flattenedCodepoints.Count; i++)
        {
            var flattened = flattenedCodepoints[i];
            if (flattened.Y.HasValue)
            {
                activeY = flattened.Y.Value;
            }

            if (flattened.X.HasValue)
            {
                activeX = flattened.X.Value;
            }

            activeX += flattened.Dx;
            activeY += flattened.Dy;

            placements[i] = new PositionedCodepointPlacement(
                new SKPoint(activeX, activeY),
                flattened.Rotation ?? 0f,
                1f,
                activeX);

            if (i >= flattenedCodepoints.Count - 1)
            {
                continue;
            }

            var clusterAdvance = naturalAdvances[i];
            var styleSource = flattened.StyleSource;
            if (SupportsLetterSpacing(flattened.Codepoint))
            {
                clusterAdvance += ResolveSpacingValue(styleSource, styleSource.LetterSpacing, geometryBounds, naturalAdvances[i]);
            }

            if (IsWhitespaceCodepoint(flattened.Codepoint))
            {
                clusterAdvance += ResolveSpacingValue(styleSource, styleSource.WordSpacing, geometryBounds, naturalAdvances[i]);
            }

            if (!IsValidPositiveAdvance(clusterAdvance))
            {
                clusterAdvance = 0f;
            }

            activeX += clusterAdvance;
        }

        var finalIndex = flattenedCodepoints.Count - 1;
        currentX = placements[finalIndex].Point.X + naturalAdvances[finalIndex];
        currentY = placements[finalIndex].Point.Y;

        var groupStart = 0;
        while (groupStart < flattenedCodepoints.Count)
        {
            var groupStyle = flattenedCodepoints[groupStart].StyleSource;
            var builder = new StringBuilder();
            var groupPlacements = new List<PositionedCodepointPlacement>();
            var groupIndex = groupStart;
            while (groupIndex < flattenedCodepoints.Count && ReferenceEquals(flattenedCodepoints[groupIndex].StyleSource, groupStyle))
            {
                builder.Append(flattenedCodepoints[groupIndex].Codepoint);
                groupPlacements.Add(placements[groupIndex]);
                groupIndex++;
            }

            var runText = builder.ToString();
            var runPlacements = groupPlacements.ToArray();
            using var commandSource = PushTextCommandSource(canvas, groupStyle, getElementAddressKey);
            _ = DrawTextPaintOrder(groupStyle, includeFill: true, includeStroke: true, includeDecorations: true, phase =>
            {
                switch (phase)
                {
                    case TextPaintPhase.Fill:
                        if (SvgScenePaintingService.IsValidFill(groupStyle))
                        {
                            var fillPaint = SvgScenePaintingService.GetFillPaint(groupStyle, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                            if (fillPaint is not null)
                            {
                                _ = DrawCodepointPlacements(groupStyle, runText, runPlacements, geometryBounds, fillPaint, canvas, assetLoader);
                            }
                        }

                        break;

                    case TextPaintPhase.Stroke:
                        if (SvgScenePaintingService.IsValidStroke(groupStyle, geometryBounds))
                        {
                            var strokePaint = SvgScenePaintingService.GetStrokePaint(groupStyle, geometryBounds, assetLoader, ignoreAttributes, contextPaint);
                            if (strokePaint is not null)
                            {
                                _ = DrawCodepointPlacements(groupStyle, runText, runPlacements, geometryBounds, strokePaint, canvas, assetLoader);
                            }
                        }

                        break;

                    case TextPaintPhase.Decorations:
                        var decorationLayers = ResolveTextDecorationLayers(groupStyle);
                        if (decorationLayers.Count > 0)
                        {
                            DrawTextDecorations(
                                decorationLayers,
                                groupStyle,
                                runText,
                                runPlacements,
                                geometryBounds,
                                ignoreAttributes,
                                canvas,
                                assetLoader,
                                contextPaint);
                        }

                        break;
                }

                return 0f;
            });

            groupStart = groupIndex;
        }

        return true;
    }

    private static bool ContainsRotateValuesInTextSubtree(SvgTextBase svgTextBase)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        if (HasRotateValues(svgTextBase))
        {
            return true;
        }

        foreach (var node in GetContentNodes(svgTextBase))
        {
            if (node is SvgTextBase childTextBase &&
                CanRenderTextSubtree(childTextBase) &&
                ContainsRotateValuesInTextSubtree(childTextBase))
            {
                return true;
            }
        }

        return false;
    }
}

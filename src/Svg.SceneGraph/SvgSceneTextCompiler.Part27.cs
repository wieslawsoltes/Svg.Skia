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

    private static void DrawMixedScriptSpacingRun(
        SvgTextBase svgTextBase,
        MixedScriptSpacingRunLayout layout,
        float x,
        float y,
        SKRect geometryBounds,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader)
    {
        if (TryCreateAlignedCodepointPlacements(
                svgTextBase,
                layout.PrefixText,
                x,
                y,
                geometryBounds,
                SKTextAlign.Left,
                assetLoader,
                explicitRotations: null,
                out var prefixPlacements,
                out _))
        {
            _ = DrawCodepointPlacements(svgTextBase, layout.PrefixText, prefixPlacements, geometryBounds, paint, canvas, assetLoader);
        }
        else
        {
            canvas.DrawText(layout.PrefixText, x, y, paint);
        }

        var suffixX = x + layout.PrefixAdvance + layout.BoundaryAdvance;
        DrawShapedGlyphRun(layout.SuffixGlyphRun, suffixX, y, layout.SuffixPaint, canvas);
        if (!string.IsNullOrEmpty(layout.TrailingText))
        {
            canvas.DrawText(layout.TrailingText, suffixX + layout.SuffixAdvance, y, layout.SuffixPaint);
        }
    }

    private static void DrawShapedGlyphRun(
        ShapedGlyphRun shapedRun,
        float x,
        float y,
        SKPaint paint,
        SKCanvas canvas)
    {
        var absolutePoints = OffsetPoints(shapedRun.Points, x, y);
        var textBlob = SKTextBlob.CreatePositionedGlyphs(shapedRun.Glyphs, absolutePoints);
        canvas.DrawText(textBlob, 0f, 0f, paint);
    }

    private static bool TryMeasureShapedSequentialTextRuns(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        ref float currentX,
        ref float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref SKRect bounds)
    {
        if (!TryShapeSequentialRuns(svgTextBase, runs, viewport, assetLoader, out var combinedText, out var totalAdvance, out _))
        {
            return false;
        }

        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);
        var inlineOrigin = ApplyTextAnchor(svgTextBase, currentX, viewport, totalAdvance);
        var runBounds = MeasureTextStringBoundsAlignedLeft(runs[0].StyleSource, combinedText, inlineOrigin, currentY, viewport, assetLoader, rotations: null, out _);
        UnionBounds(ref bounds, runBounds);
        currentX = inlineOrigin + totalAdvance;
        return true;
    }

    private static bool TryShapeSequentialRuns(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out string combinedText,
        out float totalAdvance,
        out List<ShapedSequentialRunSegment> segments)
    {
        combinedText = string.Empty;
        totalAdvance = 0f;
        segments = new List<ShapedSequentialRunSegment>();
        if (runs.Count < 2 ||
            IsVerticalWritingMode(svgTextBase) ||
            assetLoader is not ISvgTextDirectedGlyphRunResolver glyphRunResolver ||
            !MayNeedShapedSequentialRuns(svgTextBase, runs))
        {
            return false;
        }

        combinedText = string.Concat(runs.Select(static run => run.Text));
        if (!SvgTextBidiResolver.NeedsVisualOrdering(svgTextBase, combinedText) &&
            !NeedsSequentialBidiOrdering(svgTextBase, runs))
        {
            return false;
        }

        if (!CanUseShapedSequentialRuns(runs, geometryBounds))
        {
            return false;
        }

        var runEndIndices = new int[runs.Count];
        var charIndex = 0;
        for (var i = 0; i < runs.Count; i++)
        {
            charIndex += runs[i].Text.Length;
            runEndIndices[i] = charIndex;
        }

        var segmentBuilders = new List<(SvgTextBase StyleSource, List<ushort> Glyphs, List<SKPoint> Points)>();
        var currentSegmentRunIndex = -1;
        List<ushort>? currentSegmentGlyphs = null;
        List<SKPoint>? currentSegmentPoints = null;

        void StartSegment(int runIndex)
        {
            currentSegmentRunIndex = runIndex;
            currentSegmentGlyphs = new List<ushort>();
            currentSegmentPoints = new List<SKPoint>();
            segmentBuilders.Add((runs[runIndex].StyleSource, currentSegmentGlyphs, currentSegmentPoints));
        }

        var shapingPaint = CreateTextMetricsPaint(runs[0].StyleSource, geometryBounds);
        shapingPaint.TextAlign = SKTextAlign.Left;
        var baseDirection = IsRightToLeft(svgTextBase) ? SvgTextDirection.RightToLeft : SvgTextDirection.LeftToRight;
        var bidiRuns = CreateLogicalBidiRuns(svgTextBase, combinedText, baseDirection, runs);
        if (bidiRuns.Count == 0)
        {
            return false;
        }

        foreach (var bidiRun in bidiRuns)
        {
            var bidiText = combinedText.Substring(bidiRun.StartCharIndex, bidiRun.Length);
            if (!glyphRunResolver.TryShapeGlyphRun(bidiText, shapingPaint, bidiRun.Direction == SvgTextDirection.RightToLeft, out var shapedRun) ||
                shapedRun.Glyphs.Length == 0 ||
                shapedRun.Points.Length != shapedRun.Glyphs.Length ||
                shapedRun.Clusters.Length != shapedRun.Glyphs.Length)
            {
                return false;
            }

            for (var i = 0; i < shapedRun.Glyphs.Length; i++)
            {
                var cluster = bidiRun.StartCharIndex + shapedRun.Clusters[i];
                var runIndex = GetSequentialRunIndex(runEndIndices, cluster);
                if (currentSegmentRunIndex != runIndex || currentSegmentGlyphs is null || currentSegmentPoints is null)
                {
                    StartSegment(runIndex);
                }

                currentSegmentGlyphs!.Add(shapedRun.Glyphs[i]);
                currentSegmentPoints!.Add(new SKPoint(shapedRun.Points[i].X + totalAdvance, shapedRun.Points[i].Y));
            }

            totalAdvance += shapedRun.Advance;
        }

        for (var i = 0; i < segmentBuilders.Count; i++)
        {
            segments.Add(new ShapedSequentialRunSegment(
                segmentBuilders[i].StyleSource,
                segmentBuilders[i].Glyphs.ToArray(),
                segmentBuilders[i].Points.ToArray()));
        }

        return segments.Any(static segment => segment.Glyphs.Length > 0);
    }

    private static bool MayNeedShapedSequentialRuns(
        SvgTextBase svgTextBase,
        IReadOnlyList<SequentialTextRun> runs)
    {
        if (GetInheritedTextAttribute(svgTextBase, "direction") is not null ||
            GetInheritedTextAttribute(svgTextBase, "unicode-bidi") is not null)
        {
            return true;
        }

        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            if (!ReferenceEquals(run.StyleSource, svgTextBase) &&
                (GetInheritedTextAttribute(run.StyleSource, "direction") is not null ||
                 GetInheritedTextAttribute(run.StyleSource, "unicode-bidi") is not null))
            {
                return true;
            }

            if (ContainsCursiveTrackingCodepoint(run.Text))
            {
                return true;
            }
        }

        return false;
    }

    private static List<LogicalBidiRun> CreateLogicalBidiRuns(SvgTextBase svgTextBase, string text, SvgTextDirection baseDirection)
    {
        var visualRuns = SvgTextBidiResolver.CreateVisualRuns(text, baseDirection, SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase));
        return ToLogicalBidiRuns(visualRuns);
    }

    private static List<LogicalBidiRun> CreateLogicalBidiRuns(
        SvgTextBase svgTextBase,
        string text,
        SvgTextDirection baseDirection,
        IReadOnlyList<InlineSizeTextRun> sourceRuns)
    {
        var spans = CreateBidiSpans(svgTextBase, sourceRuns);
        var visualRuns = spans.Length == 0
            ? SvgTextBidiResolver.CreateVisualRuns(text, baseDirection, SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase))
            : SvgTextBidiResolver.CreateVisualRuns(text, baseDirection, SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase), spans);
        return ToLogicalBidiRuns(visualRuns);
    }

    private static List<LogicalBidiRun> CreateLogicalBidiRuns(
        SvgTextBase svgTextBase,
        string text,
        SvgTextDirection baseDirection,
        IReadOnlyList<SequentialTextRun> sourceRuns)
    {
        var spans = CreateBidiSpans(svgTextBase, sourceRuns);
        var visualRuns = spans.Length == 0
            ? SvgTextBidiResolver.CreateVisualRuns(text, baseDirection, SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase))
            : SvgTextBidiResolver.CreateVisualRuns(text, baseDirection, SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase), spans);
        return ToLogicalBidiRuns(visualRuns);
    }

    private static List<LogicalBidiRun> ToLogicalBidiRuns(IReadOnlyList<SvgTextBidiRun> visualRuns)
    {
        var runs = new List<LogicalBidiRun>(visualRuns.Count);
        for (var i = 0; i < visualRuns.Count; i++)
        {
            runs.Add(new LogicalBidiRun(visualRuns[i].StartCharIndex, visualRuns[i].Length, visualRuns[i].Direction));
        }

        return runs;
    }

    private static SvgTextBidiSpan[] CreateBidiSpans(SvgTextBase svgTextBase, IReadOnlyList<InlineSizeTextRun> sourceRuns)
    {
        var spans = new List<SvgTextBidiSpan>();
        var charIndex = 0;
        for (var i = 0; i < sourceRuns.Count; i++)
        {
            var run = sourceRuns[i];
            AddBidiSpanIfNeeded(svgTextBase, run.StyleSource, charIndex, run.Text.Length, spans);
            charIndex += run.Text.Length;
        }

        return spans.ToArray();
    }

    private static SvgTextBidiSpan[] CreateBidiSpans(SvgTextBase svgTextBase, IReadOnlyList<SequentialTextRun> sourceRuns)
    {
        var spans = new List<SvgTextBidiSpan>();
        var charIndex = 0;
        for (var i = 0; i < sourceRuns.Count; i++)
        {
            var run = sourceRuns[i];
            AddBidiSpanIfNeeded(svgTextBase, run.StyleSource, charIndex, run.Text.Length, spans);
            charIndex += run.Text.Length;
        }

        return spans.ToArray();
    }

    private static void AddBidiSpanIfNeeded(
        SvgTextBase paragraph,
        SvgTextBase styleSource,
        int startCharIndex,
        int length,
        List<SvgTextBidiSpan> spans)
    {
        if (length <= 0)
        {
            return;
        }

        var mode = SvgTextBidiResolver.ResolveUnicodeBidi(styleSource);
        if (mode == SvgUnicodeBidiMode.Normal)
        {
            return;
        }

        var direction = SvgTextBidiResolver.ResolveDirection(styleSource);
        if (ReferenceEquals(styleSource, paragraph) &&
            mode == SvgTextBidiResolver.ResolveUnicodeBidi(paragraph) &&
            direction == SvgTextBidiResolver.ResolveDirection(paragraph))
        {
            return;
        }

        spans.Add(new SvgTextBidiSpan(startCharIndex, length, direction, mode));
    }

    private static bool NeedsSequentialBidiOrdering(SvgTextBase svgTextBase, IReadOnlyList<SequentialTextRun> sourceRuns)
    {
        var paragraphMode = SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase);
        var paragraphDirection = SvgTextBidiResolver.ResolveDirection(svgTextBase);
        for (var i = 0; i < sourceRuns.Count; i++)
        {
            var mode = SvgTextBidiResolver.ResolveUnicodeBidi(sourceRuns[i].StyleSource);
            if (mode == SvgUnicodeBidiMode.Normal)
            {
                continue;
            }

            var direction = SvgTextBidiResolver.ResolveDirection(sourceRuns[i].StyleSource);
            if (mode != paragraphMode || direction != paragraphDirection)
            {
                return true;
            }
        }

        return false;
    }

    private static bool CanUseShapedSequentialRuns(IReadOnlyList<SequentialTextRun> runs, SKRect geometryBounds)
    {
        if (runs.Count < 2)
        {
            return false;
        }

        var referencePaint = CreateTextMetricsPaint(runs[0].StyleSource, geometryBounds);
        for (var i = 0; i < runs.Count; i++)
        {
            if (ResolveTextDecorationLayers(runs[i].StyleSource).Count > 0 ||
                RequiresSyntheticSmallCaps(runs[i].StyleSource, runs[i].Text) ||
                HasPerGlyphLayoutAdjustments(runs[i].StyleSource, runs[i].Text))
            {
                return false;
            }

            var candidatePaint = CreateTextMetricsPaint(runs[i].StyleSource, geometryBounds);
            if (!HasCompatibleShapingPaint(referencePaint, candidatePaint))
            {
                return false;
            }
        }

        return true;
    }

    private static bool HasCompatibleShapingPaint(SKPaint left, SKPaint right)
    {
        static (string Family, int Weight, int Width, int Slant) GetTypefaceSignature(SKTypeface? typeface)
        {
            return typeface is null
                ? (string.Empty, 0, 0, 0)
                : (typeface.FamilyName ?? string.Empty, (int)typeface.FontWeight, (int)typeface.FontWidth, (int)typeface.FontSlant);
        }

        return Math.Abs(left.TextSize - right.TextSize) <= 0.001f &&
               left.TextEncoding == right.TextEncoding &&
               GetTypefaceSignature(left.Typeface) == GetTypefaceSignature(right.Typeface);
    }

    private static int GetSequentialRunIndex(IReadOnlyList<int> runEndIndices, int cluster)
    {
        var low = 0;
        var high = runEndIndices.Count - 1;
        while (low <= high)
        {
            var middle = low + ((high - low) >> 1);
            if (cluster < runEndIndices[middle])
            {
                high = middle - 1;
            }
            else
            {
                low = middle + 1;
            }
        }

        return Math.Min(low, runEndIndices.Count - 1);
    }

    private static SKPoint[] OffsetPoints(IReadOnlyList<SKPoint> points, float offsetX, float offsetY)
    {
        var result = new SKPoint[points.Count];
        for (var i = 0; i < points.Count; i++)
        {
            result[i] = new SKPoint(points[i].X + offsetX, points[i].Y + offsetY);
        }

        return result;
    }

    private static bool TryCollectSequentialTextRuns(
        SvgTextBase svgTextBase,
        bool requireAnchorContent,
        bool textReferencesEnabled,
        bool trimLeadingWhitespaceAtStart,
        out List<SequentialTextRun> runs,
        bool preservePreLineBreaks = false)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        runs = new List<SequentialTextRun>();
        var hasAnchorContent = false;
        var trimLeadingWhitespace = trimLeadingWhitespaceAtStart;
        var previousEndedWithSpace = false;
        if (!TryCollectSequentialTextRuns(GetContentNodeList(svgTextBase), svgTextBase, runs, ref hasAnchorContent, ref trimLeadingWhitespace, ref previousEndedWithSpace, textReferencesEnabled, preservePreLineBreaks))
        {
            return false;
        }

        return runs.Count > 0 && (!requireAnchorContent || hasAnchorContent);
    }

    private static bool TryCollectSequentialTextRuns(
        IEnumerable<ISvgNode> contentNodes,
        SvgTextBase styleSource,
        List<SequentialTextRun> runs,
        ref bool hasAnchorContent,
        ref bool trimLeadingWhitespace,
        ref bool previousEndedWithSpace,
        bool textReferencesEnabled,
        bool preservePreLineBreaks = false)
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

                    hasAnchorContent = true;
                    if (!TryCollectSequentialTextRuns(GetContentNodeList(svgAnchor), CreateAnchorTextStyleSource(svgAnchor), runs, ref hasAnchorContent, ref trimLeadingWhitespace, ref previousEndedWithSpace, textReferencesEnabled, preservePreLineBreaks))
                    {
                        return false;
                    }

                    break;

                case SvgAltGlyph svgAltGlyph when IsEmptyAltGlyph(svgAltGlyph):
                    return false;

                case SvgTextSpan svgTextSpan:
                    if (!CanRenderTextSubtree(svgTextSpan))
                    {
                        break;
                    }

                    if (HasExplicitTextPositioning(svgTextSpan))
                    {
                        return false;
                    }

                    var childTrimLeadingWhitespace = trimLeadingWhitespace || previousEndedWithSpace;
                    var childPreviousEndedWithSpace = false;
                    var beforeChildRuns = runs.Count;
                    if (!TryCollectSequentialTextRuns(GetContentNodeList(svgTextSpan), svgTextSpan, runs, ref hasAnchorContent, ref childTrimLeadingWhitespace, ref childPreviousEndedWithSpace, textReferencesEnabled, preservePreLineBreaks))
                    {
                        return false;
                    }

                    if (runs.Count > beforeChildRuns || childPreviousEndedWithSpace)
                    {
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = childPreviousEndedWithSpace;
                    }

                    break;

                case SvgTextPath:
                    return false;

                case SvgTextRef svgTextRef:
                    if (ShouldSuppressInlineTextReferenceContent(contentNodeList, nodeIndex))
                    {
                        break;
                    }

                    if (!CanRenderTextSubtree(svgTextRef) ||
                        HasExplicitTextPositioning(svgTextRef) ||
                        !textReferencesEnabled ||
                        !TryResolveTextReferenceContent(svgTextRef, out var referencedText))
                    {
                        return false;
                    }

                    var preparedReferencedText = PrepareResolvedContent(
                        svgTextRef,
                        referencedText,
                        trimLeadingWhitespace,
                        previousEndedWithSpace);
                    if (string.IsNullOrEmpty(preparedReferencedText))
                    {
                        break;
                    }

                    runs.Add(new SequentialTextRun(svgTextRef, preparedReferencedText!));
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = preparedReferencedText!.EndsWith(" ", StringComparison.Ordinal);
                    break;

                case not SvgTextBase:
                    if (string.IsNullOrEmpty(node.Content))
                    {
                        break;
                    }

                    var text = PrepareText(
                        styleSource,
                        node.Content,
                        trimLeadingWhitespace: trimLeadingWhitespace,
                        trimTrailingWhitespace: IsTerminalContentNode(contentNodeList, nodeIndex),
                        preservePreLineBreaks: preservePreLineBreaks);
                    if (!string.IsNullOrEmpty(text))
                    {
                        if (previousEndedWithSpace &&
                            CollapsesTextWhitespace(styleSource) &&
                            text![0] == ' ')
                        {
                            text = text.TrimStart(' ');
                        }

                        if (string.IsNullOrEmpty(text))
                        {
                            break;
                        }

                        runs.Add(new SequentialTextRun(styleSource, text!));
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                    }

                    break;
            }
        }

        return true;
    }

    private static bool TryCollectTextPathRuns(SvgTextPath svgTextPath, SKRect viewport, out List<TextPathRun> runs)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        runs = new List<TextPathRun>();
        var trimLeadingWhitespace = true;
        var previousEndedWithSpace = false;
        if (!TryCollectTextPathRuns(GetContentNodeList(svgTextPath), svgTextPath, svgTextPath, viewport, runs, ref trimLeadingWhitespace, ref previousEndedWithSpace) ||
            runs.Count == 0)
        {
            return false;
        }

        return true;
    }

    private static float GetSequentialRunBoundaryAdvance(
        IReadOnlyList<SequentialTextRun> runs,
        int runIndex,
        SKRect geometryBounds)
    {
        if (runIndex < 0 || runIndex >= runs.Count - 1)
        {
            return 0f;
        }

        return GetTextRunTrailingSpacingAdvance(runs[runIndex].StyleSource, runs[runIndex].Text, geometryBounds);
    }
}

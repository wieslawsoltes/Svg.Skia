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

    private static List<InlineSizeTextPathLogicalLine> CreateWrappedInlineSizeTextPathFlowLines(
        IReadOnlyList<InlineSizeTextPathFlowSegment> segments,
        IReadOnlyList<InlineSizeTextPathFlowRun> runs,
        Func<int, InlineSizeLineArea> resolveLineArea,
        int maxLineSearchCount,
        bool preserveLineEdgeWhitespace)
    {
        var sharedSegments = new SvgSharedTextLayoutSegment[segments.Count];
        for (var i = 0; i < segments.Count; i++)
        {
            var segment = segments[i];
            var sharedRuns = new SvgSharedTextLayoutRun[segment.RunIndexes.Length];
            for (var j = 0; j < segment.RunIndexes.Length; j++)
            {
                var runIndex = segment.RunIndexes[j];
                var run = runs[runIndex];
                sharedRuns[j] = new SvgSharedTextLayoutRun(run.StyleSource, run.Text, run.Advance, runIndex);
            }

            sharedSegments[i] = new SvgSharedTextLayoutSegment(sharedRuns, segment.Advance, segment.IsWhitespace, segment.ForcesLineBreak);
        }

        var sharedLines = SvgSharedTextLayoutEngine.CreateWrappedLogicalLines(
            sharedSegments,
            lineIndex =>
            {
                var area = resolveLineArea(lineIndex);
                return new SvgSharedTextLineArea(area.Start, area.InlineSize, area.BlockCoordinate, ToSharedFragments(area.Fragments), area.InlineProgression);
            },
            maxLineSearchCount,
            preserveLineEdgeWhitespace,
            TextLengthTolerance,
            run => run.SourceCodepointIndex >= 0 &&
                   run.SourceCodepointIndex < runs.Count &&
                   runs[run.SourceCodepointIndex].Kind == InlineSizeTextPathFlowRunKind.Text &&
                   IsWhitespaceOnlyText(runs[run.SourceCodepointIndex].Text));

        var lines = new List<InlineSizeTextPathLogicalLine>(sharedLines.Count);
        for (var i = 0; i < sharedLines.Count; i++)
        {
            var sharedLine = sharedLines[i];
            var runIndexes = new int[sharedLine.Runs.Length];
            for (var j = 0; j < sharedLine.Runs.Length; j++)
            {
                runIndexes[j] = sharedLine.Runs[j].SourceCodepointIndex;
            }

            var area = new InlineSizeLineArea(
                sharedLine.Area.Start,
                sharedLine.Area.InlineSize,
                sharedLine.Area.BlockCoordinate,
                ToInlineFragments(sharedLine.Area.Fragments),
                sharedLine.Area.InlineProgression);
            lines.Add(new InlineSizeTextPathLogicalLine(runIndexes, sharedLine.Advance, area));
        }

        return lines;

        static SvgSharedTextLineAreaFragment[] ToSharedFragments(InlineSizeLineAreaFragment[]? fragments)
        {
            if (fragments is not { Length: > 0 })
            {
                return Array.Empty<SvgSharedTextLineAreaFragment>();
            }

            var sharedFragments = new SvgSharedTextLineAreaFragment[fragments.Length];
            for (var i = 0; i < fragments.Length; i++)
            {
                sharedFragments[i] = new SvgSharedTextLineAreaFragment(fragments[i].Start, fragments[i].End);
            }

            return sharedFragments;
        }

        static InlineSizeLineAreaFragment[] ToInlineFragments(SvgSharedTextLineAreaFragment[]? fragments)
        {
            if (fragments is not { Length: > 0 })
            {
                return Array.Empty<InlineSizeLineAreaFragment>();
            }

            var inlineFragments = new InlineSizeLineAreaFragment[fragments.Length];
            for (var i = 0; i < fragments.Length; i++)
            {
                inlineFragments[i] = new InlineSizeLineAreaFragment(fragments[i].Start, fragments[i].End);
            }

            return inlineFragments;
        }
    }

    private static List<InlineSizeTextPathLogicalLine> CreateSingleLineInlineSizeTextPathFlowLines(
        IReadOnlyList<InlineSizeTextPathFlowSegment> segments,
        IReadOnlyList<InlineSizeTextPathFlowRun> runs,
        InlineSizeLineArea area)
    {
        var runIndexes = new List<int>();
        var advance = 0f;
        for (var i = 0; i < segments.Count; i++)
        {
            var segment = segments[i];
            if (segment.ForcesLineBreak)
            {
                break;
            }

            if (segment.IsWhitespace && runIndexes.Count == 0 && !PreservesLineEdgeWhitespace(runs))
            {
                continue;
            }

            runIndexes.AddRange(segment.RunIndexes);
            advance += segment.Advance;
        }

        return runIndexes.Count > 0 && area.InlineSize > 0f
            ? new List<InlineSizeTextPathLogicalLine> { new(runIndexes.ToArray(), advance, area) }
            : new List<InlineSizeTextPathLogicalLine>();
    }

    private static InlineSizeTextRun[] CreateInlineSizeTextPathLineAdvanceRuns(IReadOnlyList<InlineSizeTextPathFlowRun> runs)
    {
        var lineAdvanceRuns = new InlineSizeTextRun[runs.Count];
        for (var i = 0; i < runs.Count; i++)
        {
            lineAdvanceRuns[i] = new InlineSizeTextRun(runs[i].StyleSource, string.IsNullOrEmpty(runs[i].Text) ? "M" : runs[i].Text, runs[i].Advance);
        }

        return lineAdvanceRuns;
    }

    private static bool AllowsInlineSizeTextPathFlowWrapping(SvgTextBase svgTextBase, IReadOnlyList<InlineSizeTextPathFlowRun> runs)
    {
        if (!AllowsInlineSizeWrapping(svgTextBase))
        {
            return false;
        }

        for (var i = 0; i < runs.Count; i++)
        {
            if (!AllowsInlineSizeWrapping(runs[i].StyleSource))
            {
                return false;
            }
        }

        return true;
    }

    private static bool PreservesLineEdgeWhitespace(IReadOnlyList<InlineSizeTextPathFlowRun> runs)
    {
        for (var i = 0; i < runs.Count; i++)
        {
            if (PreservesLineEdgeWhitespace(runs[i].StyleSource))
            {
                return true;
            }
        }

        return false;
    }

    private static bool TryApplyRootTextLengthToInlineSizeTextPathFlow(
        SvgTextBase svgTextBase,
        SKRect viewport,
        InlineSizeTextPathFlowRun[] runs,
        InlineSizeTextPathFlowSegment[] segments)
    {
        if (!HasOwnTextLengthAdjustment(svgTextBase))
        {
            return true;
        }

        if (!TryGetOwnTextLength(svgTextBase, viewport, isVertical: false, out var specifiedLength) ||
            specifiedLength <= 0f)
        {
            return false;
        }

        var naturalAdvance = 0f;
        var lastAdjustableRunIndex = -1;
        for (var i = 0; i < runs.Length; i++)
        {
            var run = runs[i];
            if (run.Advance <= TextLengthTolerance)
            {
                continue;
            }

            naturalAdvance += run.Advance;
            lastAdjustableRunIndex = i;
        }

        if (naturalAdvance <= TextLengthTolerance ||
            lastAdjustableRunIndex < 0)
        {
            return false;
        }

        var assignedAdvance = 0f;
        for (var i = 0; i < runs.Length; i++)
        {
            var run = runs[i];
            if (run.Advance <= TextLengthTolerance)
            {
                continue;
            }

            var targetAdvance = i == lastAdjustableRunIndex
                ? Math.Max(0f, specifiedLength - assignedAdvance)
                : specifiedLength * (run.Advance / naturalAdvance);
            assignedAdvance += targetAdvance;

            if (run.Kind == InlineSizeTextPathFlowRunKind.TextPath &&
                run.TextPathRuns is { Length: > 0 } textPathRuns)
            {
                var adjustedTextPathRuns = new TextPathRun[textPathRuns.Length];
                for (var textPathRunIndex = 0; textPathRunIndex < textPathRuns.Length; textPathRunIndex++)
                {
                    adjustedTextPathRuns[textPathRunIndex] = textPathRuns[textPathRunIndex] with { TextPathSource = svgTextBase };
                }

                runs[i] = run with
                {
                    Advance = targetAdvance,
                    TextPathRuns = adjustedTextPathRuns,
                    SpecifiedLengthOverride = targetAdvance
                };
                continue;
            }

            runs[i] = run with { Advance = targetAdvance };
        }

        for (var i = 0; i < segments.Length; i++)
        {
            var segment = segments[i];
            var segmentAdvance = 0f;
            for (var runIndex = 0; runIndex < segment.RunIndexes.Length; runIndex++)
            {
                var index = segment.RunIndexes[runIndex];
                if (index >= 0 && index < runs.Length)
                {
                    segmentAdvance += runs[index].Advance;
                }
            }

            segments[i] = segment with { Advance = segmentAdvance };
        }

        return true;
    }

    private static bool TryCollectInlineSizeTextPathFlowSegments(
        SvgTextBase svgTextBase,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out InlineSizeTextPathFlowRun[] runs,
        out InlineSizeTextPathFlowSegment[] segments)
    {
        var flowRuns = new List<InlineSizeTextPathFlowRun>();
        var flowSegments = new List<InlineSizeTextPathFlowSegment>();
        var segmentRunIndexes = new List<int>();
        var advanceCache = new Dictionary<TextRunAdvanceCacheKey, float>();
        float segmentAdvance = 0f;
        bool? segmentIsWhitespace = null;
        var trimLeadingWhitespace = true;
        var previousEndedWithSpace = false;

        runs = Array.Empty<InlineSizeTextPathFlowRun>();
        segments = Array.Empty<InlineSizeTextPathFlowSegment>();

        if (!Visit(GetContentNodeList(svgTextBase), svgTextBase, ref trimLeadingWhitespace, ref previousEndedWithSpace))
        {
            return false;
        }

        FlushSegment();
        if (flowRuns.Count == 0 || flowSegments.Count == 0)
        {
            return false;
        }

        runs = flowRuns.ToArray();
        segments = flowSegments.ToArray();
        return true;

        bool Visit(IReadOnlyList<ISvgNode> contentNodes, SvgTextBase styleSource, ref bool trimLeadingWhitespaceRef, ref bool previousEndedWithSpaceRef)
        {
            for (var nodeIndex = 0; nodeIndex < contentNodes.Count; nodeIndex++)
            {
                var node = contentNodes[nodeIndex];
                switch (node)
                {
                    case SvgAnchor svgAnchor:
                        if (!CanRenderTextSubtree(svgAnchor))
                        {
                            break;
                        }

                        if (!Visit(GetContentNodeList(svgAnchor), CreateAnchorTextStyleSource(svgAnchor), ref trimLeadingWhitespaceRef, ref previousEndedWithSpaceRef))
                        {
                            return false;
                        }

                        break;

                    case SvgTextSpan svgTextSpan:
                        if (!CanRenderTextSubtree(svgTextSpan))
                        {
                            break;
                        }

                        if (HasExplicitTextPositioning(svgTextSpan) ||
                            HasOwnTextLengthAdjustment(svgTextSpan) ||
                            IsVerticalWritingMode(svgTextSpan) ||
                            IsRightToLeft(svgTextSpan))
                        {
                            return false;
                        }

                        var childTrimLeadingWhitespace = trimLeadingWhitespaceRef || previousEndedWithSpaceRef;
                        var childPreviousEndedWithSpace = false;
                        if (!Visit(GetContentNodeList(svgTextSpan), svgTextSpan, ref childTrimLeadingWhitespace, ref childPreviousEndedWithSpace))
                        {
                            return false;
                        }

                        if (childPreviousEndedWithSpace || flowRuns.Count > 0)
                        {
                            trimLeadingWhitespaceRef = false;
                            previousEndedWithSpaceRef = childPreviousEndedWithSpace;
                        }

                        break;

                    case SvgTextPath textPath:
                        if (!CanRenderTextSubtree(textPath))
                        {
                            break;
                        }

                        FlushSegment();
                        if (!TryCreateInlineSizeTextPathFlowRun(textPath, viewport, geometryBounds, assetLoader, advanceCache, out var textPathRun))
                        {
                            return false;
                        }

                        var textPathRunIndex = flowRuns.Count;
                        flowRuns.Add(textPathRun);
                        flowSegments.Add(new InlineSizeTextPathFlowSegment(new[] { textPathRunIndex }, textPathRun.Advance, IsWhitespace: false, ForcesLineBreak: false));
                        trimLeadingWhitespaceRef = false;
                        previousEndedWithSpaceRef = EndsWithCollapsedSpace(textPath);
                        break;

                    case SvgTextRef:
                        return false;

                    case not SvgTextBase:
                        var rawContent = node.Content;
                        if (string.IsNullOrEmpty(rawContent))
                        {
                            break;
                        }

                        var text = PrepareText(
                            styleSource,
                            rawContent,
                            trimLeadingWhitespace: trimLeadingWhitespaceRef,
                            trimTrailingWhitespace: IsTerminalContentNode(contentNodes, nodeIndex),
                            preservePreLineBreaks: PreservesInlineLineBreaks(styleSource));
                        if (previousEndedWithSpaceRef &&
                            CollapsesTextWhitespace(styleSource) &&
                            !string.IsNullOrEmpty(text) &&
                            text![0] == ' ')
                        {
                            text = text.TrimStart(' ');
                        }

                        if (string.IsNullOrEmpty(text))
                        {
                            break;
                        }

                        AppendTextPieces(styleSource, text!, geometryBounds, assetLoader);
                        trimLeadingWhitespaceRef = false;
                        previousEndedWithSpaceRef = text!.EndsWith(" ", StringComparison.Ordinal);
                        break;
                }
            }

            return true;
        }

        void FlushSegment()
        {
            if (segmentRunIndexes.Count == 0 || !segmentIsWhitespace.HasValue)
            {
                return;
            }

            flowSegments.Add(new InlineSizeTextPathFlowSegment(segmentRunIndexes.ToArray(), segmentAdvance, segmentIsWhitespace.Value, ForcesLineBreak: false));
            segmentRunIndexes.Clear();
            segmentAdvance = 0f;
            segmentIsWhitespace = null;
        }

        void AppendLineBreak()
        {
            FlushSegment();
            flowSegments.Add(new InlineSizeTextPathFlowSegment(Array.Empty<int>(), 0f, IsWhitespace: true, ForcesLineBreak: true));
        }

        void AppendTextPiece(SvgTextBase styleSource, string text, bool isWhitespace)
        {
            if (string.IsNullOrEmpty(text))
            {
                return;
            }

            if (segmentIsWhitespace.HasValue && segmentIsWhitespace.Value != isWhitespace)
            {
                FlushSegment();
            }

            var advance = MeasureTextAdvanceCached(styleSource, text, geometryBounds, assetLoader, advanceCache);
            var runIndex = flowRuns.Count;
            flowRuns.Add(new InlineSizeTextPathFlowRun(InlineSizeTextPathFlowRunKind.Text, styleSource, text, advance));
            segmentRunIndexes.Add(runIndex);
            segmentAdvance += advance;
            segmentIsWhitespace = isWhitespace;
        }

        void AppendTextPieces(SvgTextBase styleSource, string text, SKRect bounds, ISvgAssetLoader loader)
        {
            var breakSpaces = GetInlineSizeWhiteSpaceModel(styleSource).BreaksAfterEveryPreservedSpace;
            var lineBreakOptions = GetInlineSizeLineBreakOptions(styleSource);
            var codepoints = SplitCodepointsReadOnly(text);
            var piece = new StringBuilder(text.Length);
            bool? pieceIsWhitespace = null;
            var bidiFormattingDepth = 0;
            string? previousCodepoint = null;
            for (var i = 0; i < codepoints.Count; i++)
            {
                var codepoint = codepoints[i];
                var nextCodepoint = i + 1 < codepoints.Count ? codepoints[i + 1] : null;
                if (codepoint == "\n")
                {
                    if (piece.Length > 0 && pieceIsWhitespace.HasValue)
                    {
                        AppendTextPiece(styleSource, piece.ToString(), pieceIsWhitespace.Value);
                        piece.Clear();
                        pieceIsWhitespace = null;
                    }

                    AppendLineBreak();
                    previousCodepoint = null;
                    continue;
                }

                if (IsInlineSizeInvisibleBreakOpportunity(codepoint, previousCodepoint, nextCodepoint, bidiFormattingDepth > 0))
                {
                    if (piece.Length > 0 && pieceIsWhitespace.HasValue)
                    {
                        AppendTextPiece(styleSource, piece.ToString(), pieceIsWhitespace.Value);
                        piece.Clear();
                        pieceIsWhitespace = null;
                    }

                    FlushSegment();
                    previousCodepoint = codepoint;
                    continue;
                }

                var codepointIsWhitespace = IsInlineSizeBreakOpportunityWhitespace(codepoint, previousCodepoint, nextCodepoint, bidiFormattingDepth > 0);
                if (breakSpaces && codepointIsWhitespace)
                {
                    if (piece.Length > 0 && pieceIsWhitespace.HasValue)
                    {
                        AppendTextPiece(styleSource, piece.ToString(), pieceIsWhitespace.Value);
                        piece.Clear();
                        pieceIsWhitespace = null;
                    }

                    AppendTextPiece(styleSource, codepoint, isWhitespace: true);
                    FlushSegment();
                    bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
                    previousCodepoint = codepoint;
                    continue;
                }

                if (!codepointIsWhitespace &&
                    bidiFormattingDepth == 0 &&
                    !IsInlineSizeNoBreakAdjacentFormatControl(previousCodepoint) &&
                    !IsInlineSizeNoBreakAdjacentFormatControl(nextCodepoint) &&
                    IsInlineSizeCharacterBreakOpportunity(codepoints, i, lineBreakOptions))
                {
                    if (piece.Length > 0 && pieceIsWhitespace.HasValue)
                    {
                        AppendTextPiece(styleSource, piece.ToString(), pieceIsWhitespace.Value);
                        piece.Clear();
                        pieceIsWhitespace = null;
                    }

                    AppendTextPiece(styleSource, codepoint, isWhitespace: false);
                    FlushSegment();
                    bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
                    previousCodepoint = codepoint;
                    continue;
                }

                if (pieceIsWhitespace.HasValue && pieceIsWhitespace.Value != codepointIsWhitespace)
                {
                    AppendTextPiece(styleSource, piece.ToString(), pieceIsWhitespace.Value);
                    piece.Clear();
                }

                pieceIsWhitespace = codepointIsWhitespace;
                piece.Append(codepoint);
                bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
                previousCodepoint = codepoint;
            }

            if (piece.Length > 0 && pieceIsWhitespace.HasValue)
            {
                AppendTextPiece(styleSource, piece.ToString(), pieceIsWhitespace.Value);
            }
        }
    }

    private static bool TryCreateInlineSizeTextPathFlowRun(
        SvgTextPath textPath,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        IDictionary<TextRunAdvanceCacheKey, float>? advanceCache,
        out InlineSizeTextPathFlowRun run)
    {
        run = default;
        if (IsVerticalWritingMode(textPath) ||
            IsRightToLeft(textPath) ||
            HasInlineSizeLayout(textPath) ||
            HasNestedTextPathContent(textPath) ||
            HasRecursiveTextPathReference(textPath) ||
            !TryResolveTextPathGeometry(textPath, viewport, out _, out var skPath, out var textPathGeometryBounds, out var pathSamples, out var pathLength, out var isClosedLoop) ||
            !TryCollectTextPathRuns(textPath, viewport, out var textPathRuns) ||
            textPathRuns.Count == 0 ||
            !TryMeasureInlineSizeTextPathRunsAdvance(textPath, textPathRuns, viewport, textPathGeometryBounds, assetLoader, out var totalAdvance, advanceCache) ||
            totalAdvance <= 0f)
        {
            return false;
        }

        var text = string.Concat(textPathRuns.Select(static textPathRun => textPathRun.Text));
        run = new InlineSizeTextPathFlowRun(
            InlineSizeTextPathFlowRunKind.TextPath,
            textPath,
            text,
            totalAdvance,
            textPath,
            textPathRuns.ToArray(),
            pathSamples,
            isClosedLoop,
            textPathGeometryBounds,
            pathLength,
            ResolveTextPathStartOffset(textPath, skPath, viewport, pathLength));
        return true;
    }
}

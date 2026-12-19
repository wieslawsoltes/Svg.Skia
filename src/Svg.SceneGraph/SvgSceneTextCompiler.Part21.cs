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

    private static bool TryGetNextWrappedTextLengthGroup(
        IReadOnlyList<InlineSizeTextRun> lineRuns,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        ref int start,
        out int groupStart,
        out int groupEnd,
        out SvgTextBase styleSource,
        out int renderedCount)
    {
        while (start < lineRuns.Count &&
               !IsValidWrappedTextLengthSourceIndex(lineRuns[start].SourceCodepointIndex, codepoints.Count))
        {
            start++;
        }

        if (start >= lineRuns.Count)
        {
            groupStart = 0;
            groupEnd = 0;
            styleSource = null!;
            renderedCount = 0;
            return false;
        }

        groupStart = start;
        var sourceIndex = lineRuns[start].SourceCodepointIndex;
        styleSource = codepoints[sourceIndex].StyleSource;
        renderedCount = 0;

        while (start < lineRuns.Count)
        {
            sourceIndex = lineRuns[start].SourceCodepointIndex;
            if (!IsValidWrappedTextLengthSourceIndex(sourceIndex, codepoints.Count))
            {
                start++;
                continue;
            }

            if (!ReferenceEquals(codepoints[sourceIndex].StyleSource, styleSource))
            {
                break;
            }

            renderedCount++;
            start++;
        }

        groupEnd = start;
        return renderedCount > 0;
    }

    private static string CreateWrappedTextLengthRunText(
        IReadOnlyList<InlineSizeTextRun> lineRuns,
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        int start,
        int end,
        int charCount)
    {
        if (charCount == 0)
        {
            return string.Empty;
        }

#if NET6_0_OR_GREATER
        return string.Create(
            charCount,
            (LineRuns: lineRuns, Codepoints: codepoints, Start: start, End: end),
            static (destination, state) =>
            {
                var offset = 0;
                for (var i = state.Start; i < state.End; i++)
                {
                    var sourceIndex = state.LineRuns[i].SourceCodepointIndex;
                    if (!IsValidWrappedTextLengthSourceIndex(sourceIndex, state.Codepoints.Count))
                    {
                        continue;
                    }

                    var codepoint = state.Codepoints[sourceIndex].Codepoint.AsSpan();
                    codepoint.CopyTo(destination.Slice(offset));
                    offset += codepoint.Length;
                }
            });
#else
        var chars = new char[charCount];
        var offset = 0;
        for (var i = start; i < end; i++)
        {
            var sourceIndex = lineRuns[i].SourceCodepointIndex;
            if (!IsValidWrappedTextLengthSourceIndex(sourceIndex, codepoints.Count))
            {
                continue;
            }

            var codepoint = codepoints[sourceIndex].Codepoint;
            codepoint.CopyTo(0, chars, offset, codepoint.Length);
            offset += codepoint.Length;
        }

        return new string(chars);
#endif
    }

    private static bool IsValidWrappedTextLengthSourceIndex(int sourceIndex, int codepointCount)
    {
        return sourceIndex >= 0 && sourceIndex < codepointCount;
    }

    private static bool AllowsInlineSizeWrapping(SvgTextBase svgTextBase, IReadOnlyList<PreparedSequentialRun> runs)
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

    private static bool AllowsInlineSizeWrapping(SvgTextBase svgTextBase)
    {
        return GetInlineSizeWhiteSpaceModel(svgTextBase).AllowsSoftWrapping;
    }

    private static SvgWhiteSpace GetInlineSizeWhiteSpace(SvgTextBase svgTextBase)
    {
        return HasDeclaredWhiteSpace(svgTextBase) &&
               svgTextBase.ComputedStyle.TryGetWhiteSpace(out var whiteSpace)
            ? whiteSpace
            : svgTextBase.WhiteSpace;
    }

    private static SvgTextWhiteSpaceModel GetInlineSizeWhiteSpaceModel(SvgTextBase svgTextBase)
    {
        var whiteSpace = GetInlineSizeWhiteSpace(svgTextBase);
        if (!HasDeclaredWhiteSpace(svgTextBase))
        {
            return SvgTextWhiteSpaceModel.FromLegacy(whiteSpace);
        }

        var collapse = ParseWhiteSpaceCollapse(svgTextBase.ComputedStyle.WhiteSpaceCollapse);
        var wrapMode = ParseTextWrapMode(svgTextBase.ComputedStyle.TextWrapMode);
        var trim = ParseWhiteSpaceTrim(svgTextBase.ComputedStyle.WhiteSpaceTrim);
        return new SvgTextWhiteSpaceModel(collapse, wrapMode, trim);
    }

    private static bool PreservesLineEdgeWhitespace(SvgWhiteSpace whiteSpace)
    {
        return SvgTextWhiteSpaceModel.FromLegacy(whiteSpace).PreservesLineEdgeWhitespace;
    }

    private static bool PreservesLineEdgeWhitespace(SvgTextBase svgTextBase)
    {
        return GetInlineSizeWhiteSpaceModel(svgTextBase).PreservesLineEdgeWhitespace;
    }

    private static bool PreservesLineEdgeWhitespace(IReadOnlyList<PreparedSequentialRun> runs)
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

    private static SvgTextWhiteSpaceCollapseMode ParseWhiteSpaceCollapse(string? value)
    {
        return value?.Trim().ToLowerInvariant() switch
        {
            "preserve" => SvgTextWhiteSpaceCollapseMode.Preserve,
            "preserve-breaks" => SvgTextWhiteSpaceCollapseMode.PreserveBreaks,
            "break-spaces" => SvgTextWhiteSpaceCollapseMode.BreakSpaces,
            "preserve-spaces" => SvgTextWhiteSpaceCollapseMode.PreserveSpaces,
            "discard" => SvgTextWhiteSpaceCollapseMode.Discard,
            _ => SvgTextWhiteSpaceCollapseMode.Collapse
        };
    }

    private static SvgTextWrapMode ParseTextWrapMode(string? value)
    {
        return string.Equals(value?.Trim(), "nowrap", StringComparison.OrdinalIgnoreCase)
            ? SvgTextWrapMode.NoWrap
            : SvgTextWrapMode.Wrap;
    }

    private static SvgTextWhiteSpaceTrimMode ParseWhiteSpaceTrim(string? value)
    {
        var trim = SvgTextWhiteSpaceTrimMode.None;
        if (string.IsNullOrWhiteSpace(value))
        {
            return trim;
        }

        var tokens = value!.Split([' ', '\t', '\r', '\n', '\f'], StringSplitOptions.RemoveEmptyEntries);
        for (var i = 0; i < tokens.Length; i++)
        {
            trim |= tokens[i].Trim().ToLowerInvariant() switch
            {
                "discard-before" => SvgTextWhiteSpaceTrimMode.DiscardBefore,
                "discard-after" => SvgTextWhiteSpaceTrimMode.DiscardAfter,
                "discard-inner" => SvgTextWhiteSpaceTrimMode.DiscardInner,
                _ => SvgTextWhiteSpaceTrimMode.None
            };
        }

        return trim;
    }

    private static List<InlineSizeTextSegment> CreateInlineSizeWrapSegments(
        IReadOnlyList<PreparedSequentialRun> runs,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var segments = new List<InlineSizeTextSegment>();
        var segmentRuns = new List<InlineSizeTextRun>();
        var advanceCache = new Dictionary<TextRunAdvanceCacheKey, float>();
        float segmentAdvance = 0f;
        bool? segmentIsWhitespace = null;
        void FlushSegment()
        {
            if (segmentRuns.Count == 0 || !segmentIsWhitespace.HasValue)
            {
                return;
            }

            segments.Add(new InlineSizeTextSegment(segmentRuns.ToArray(), segmentAdvance, segmentIsWhitespace.Value, ForcesLineBreak: false));
            segmentRuns.Clear();
            segmentAdvance = 0f;
            segmentIsWhitespace = null;
        }

        void AppendLineBreak()
        {
            FlushSegment();
            segments.Add(new InlineSizeTextSegment(Array.Empty<InlineSizeTextRun>(), 0f, IsWhitespace: true, ForcesLineBreak: true));
        }

        void AppendPiece(SvgTextBase styleSource, string text, bool isWhitespace)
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
            segmentIsWhitespace = isWhitespace;
            segmentRuns.Add(new InlineSizeTextRun(styleSource, text, advance));
            segmentAdvance += advance;
        }

        for (var runIndex = 0; runIndex < runs.Count; runIndex++)
        {
            var run = runs[runIndex];
            if (string.IsNullOrEmpty(run.Text))
            {
                continue;
            }

            var breakSpaces = GetInlineSizeWhiteSpaceModel(run.StyleSource).BreaksAfterEveryPreservedSpace;
            var lineBreakOptions = GetInlineSizeLineBreakOptions(run.StyleSource);
            var codepoints = SplitCodepointsReadOnly(run.Text);
            var piece = new StringBuilder(run.Text.Length);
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
                        AppendPiece(run.StyleSource, piece.ToString(), pieceIsWhitespace.Value);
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
                        AppendPiece(run.StyleSource, piece.ToString(), pieceIsWhitespace.Value);
                        piece.Clear();
                        pieceIsWhitespace = null;
                    }

                    FlushSegment();
                    previousCodepoint = codepoint;
                    continue;
                }

                var codepointIsWhitespace = IsInlineSizeBreakOpportunityWhitespace(
                    codepoint,
                    previousCodepoint,
                    nextCodepoint,
                    bidiFormattingDepth > 0);
                if (breakSpaces && codepointIsWhitespace)
                {
                    if (piece.Length > 0 && pieceIsWhitespace.HasValue)
                    {
                        AppendPiece(run.StyleSource, piece.ToString(), pieceIsWhitespace.Value);
                        piece.Clear();
                        pieceIsWhitespace = null;
                    }

                    AppendPiece(run.StyleSource, codepoint, isWhitespace: true);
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
                        AppendPiece(run.StyleSource, piece.ToString(), pieceIsWhitespace.Value);
                        piece.Clear();
                        pieceIsWhitespace = null;
                    }

                    AppendPiece(run.StyleSource, codepoint, isWhitespace: false);
                    FlushSegment();
                    bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
                    previousCodepoint = codepoint;
                    continue;
                }

                if (pieceIsWhitespace.HasValue && pieceIsWhitespace.Value != codepointIsWhitespace)
                {
                    AppendPiece(run.StyleSource, piece.ToString(), pieceIsWhitespace.Value);
                    piece.Clear();
                }

                pieceIsWhitespace = codepointIsWhitespace;
                piece.Append(codepoint);
                bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
                previousCodepoint = codepoint;
            }

            if (piece.Length > 0 && pieceIsWhitespace.HasValue)
            {
                AppendPiece(run.StyleSource, piece.ToString(), pieceIsWhitespace.Value);
            }
        }

        FlushSegment();
        return segments;
    }

    private static List<InlineSizeTextSegment> CreateInlineSizeWrapSegments(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances)
    {
        var segments = new List<InlineSizeTextSegment>();
        var segmentRuns = new List<InlineSizeTextRun>();
        float segmentAdvance = 0f;
        bool? segmentIsWhitespace = null;
        void FlushSegment()
        {
            if (segmentRuns.Count == 0 || !segmentIsWhitespace.HasValue)
            {
                return;
            }

            segments.Add(new InlineSizeTextSegment(segmentRuns.ToArray(), segmentAdvance, segmentIsWhitespace.Value, ForcesLineBreak: false));
            segmentRuns.Clear();
            segmentAdvance = 0f;
            segmentIsWhitespace = null;
        }

        void AppendLineBreak()
        {
            FlushSegment();
            segments.Add(new InlineSizeTextSegment(Array.Empty<InlineSizeTextRun>(), 0f, IsWhitespace: true, ForcesLineBreak: true));
        }

        void AppendCodepoint(int codepointIndex, bool isWhitespace)
        {
            if (segmentIsWhitespace.HasValue && segmentIsWhitespace.Value != isWhitespace)
            {
                FlushSegment();
            }

            var codepoint = codepoints[codepointIndex];
            var advance = naturalAdvances[codepointIndex];
            segmentIsWhitespace = isWhitespace;
            segmentRuns.Add(new InlineSizeTextRun(codepoint.StyleSource, codepoint.Codepoint, advance, codepointIndex));
            segmentAdvance += advance;
        }

        var codepointTexts = new FlattenedCodepointTextList(codepoints);
        var bidiFormattingDepth = 0;
        string? previousCodepoint = null;
        for (var i = 0; i < codepoints.Count; i++)
        {
            var codepoint = codepoints[i].Codepoint;
            var styleSource = codepoints[i].StyleSource;
            var nextCodepoint = i + 1 < codepoints.Count ? codepoints[i + 1].Codepoint : null;
            if (codepoint == "\n")
            {
                AppendLineBreak();
                previousCodepoint = null;
                continue;
            }

            if (IsInlineSizeInvisibleBreakOpportunity(codepoint, previousCodepoint, nextCodepoint, bidiFormattingDepth > 0))
            {
                FlushSegment();
                previousCodepoint = codepoint;
                continue;
            }

            var codepointIsWhitespace = IsInlineSizeBreakOpportunityWhitespace(
                codepoint,
                previousCodepoint,
                nextCodepoint,
                bidiFormattingDepth > 0);
            if (GetInlineSizeWhiteSpaceModel(styleSource).BreaksAfterEveryPreservedSpace && codepointIsWhitespace)
            {
                AppendCodepoint(i, isWhitespace: true);
                FlushSegment();
                bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
                previousCodepoint = codepoint;
                continue;
            }

            if (!codepointIsWhitespace &&
                bidiFormattingDepth == 0 &&
                !IsInlineSizeNoBreakAdjacentFormatControl(previousCodepoint) &&
                !IsInlineSizeNoBreakAdjacentFormatControl(nextCodepoint) &&
                IsInlineSizeCharacterBreakOpportunity(codepointTexts, i, GetInlineSizeLineBreakOptions(styleSource)))
            {
                AppendCodepoint(i, isWhitespace: false);
                FlushSegment();
                bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
                previousCodepoint = codepoint;
                continue;
            }

            AppendCodepoint(i, codepointIsWhitespace);
            bidiFormattingDepth = UpdateInlineSizeBidiFormattingDepth(bidiFormattingDepth, codepoint);
            previousCodepoint = codepoint;
        }

        FlushSegment();
        return segments;
    }

    private static List<InlineSizeLogicalLine> CreateWrappedInlineSizeLogicalLines(
        IReadOnlyList<InlineSizeTextSegment> segments,
        Func<int, InlineSizeLineArea> resolveLineArea,
        int maxLineSearchCount,
        bool preserveLineEdgeWhitespace)
    {
        static SvgSharedTextLayoutRun ToSharedRun(InlineSizeTextRun run)
        {
            return new SvgSharedTextLayoutRun(run.StyleSource, run.Text, run.Advance, run.SourceCodepointIndex);
        }

        static InlineSizeTextRun ToInlineRun(SvgSharedTextLayoutRun run)
        {
            return new InlineSizeTextRun(run.StyleSource, run.Text, run.Advance, run.SourceCodepointIndex);
        }

        var sharedSegments = new SvgSharedTextLayoutSegment[segments.Count];
        for (var i = 0; i < segments.Count; i++)
        {
            var segment = segments[i];
            var runs = new SvgSharedTextLayoutRun[segment.Runs.Length];
            for (var j = 0; j < segment.Runs.Length; j++)
            {
                runs[j] = ToSharedRun(segment.Runs[j]);
            }

            sharedSegments[i] = new SvgSharedTextLayoutSegment(runs, segment.Advance, segment.IsWhitespace, segment.ForcesLineBreak);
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
            run => IsWhitespaceOnlyText(run.Text));

        var lines = new List<InlineSizeLogicalLine>(sharedLines.Count);
        for (var i = 0; i < sharedLines.Count; i++)
        {
            var sharedLine = sharedLines[i];
            var runs = new InlineSizeTextRun[sharedLine.Runs.Length];
            for (var j = 0; j < sharedLine.Runs.Length; j++)
            {
                runs[j] = ToInlineRun(sharedLine.Runs[j]);
            }

            var area = new InlineSizeLineArea(
                sharedLine.Area.Start,
                sharedLine.Area.InlineSize,
                sharedLine.Area.BlockCoordinate,
                ToInlineFragments(sharedLine.Area.Fragments),
                sharedLine.Area.InlineProgression);
            lines.Add(new InlineSizeLogicalLine(runs, sharedLine.Advance, area, sharedLine.LineIndex));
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
}

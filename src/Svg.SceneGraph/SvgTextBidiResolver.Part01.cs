using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using Svg.Model;

namespace Svg.Skia;

internal static partial class SvgTextBidiResolver
{

    private static bool TryGetSpanBoundaryControls(
        SvgTextBidiSpan span,
        SvgTextDirection baseDirection,
        SvgUnicodeBidiMode paragraphMode,
        out string openControls,
        out string closeControls)
    {
        openControls = string.Empty;
        closeControls = string.Empty;
        if (span.Mode == SvgUnicodeBidiMode.Normal)
        {
            return false;
        }

        var leftToRight = span.Direction == SvgTextDirection.LeftToRight;
        switch (span.Mode)
        {
            case SvgUnicodeBidiMode.Embed:
                openControls = leftToRight ? "\u202A" : "\u202B";
                closeControls = "\u202C";
                return true;

            case SvgUnicodeBidiMode.BidiOverride:
                openControls = leftToRight ? "\u202D" : "\u202E";
                closeControls = "\u202C";
                return true;

            case SvgUnicodeBidiMode.Isolate:
                openControls = leftToRight ? "\u2066" : "\u2067";
                closeControls = "\u2069";
                return true;

            case SvgUnicodeBidiMode.IsolateOverride:
                openControls = leftToRight ? "\u2066\u202D" : "\u2067\u202E";
                closeControls = "\u202C\u2069";
                return true;

            case SvgUnicodeBidiMode.PlainText:
                openControls = "\u2068";
                closeControls = "\u2069";
                return true;

            default:
                return false;
        }
    }

    private static bool HasParagraphSeparators(IReadOnlyList<BidiCodepoint> codepoints)
    {
        for (var i = 0; i < codepoints.Count; i++)
        {
            if (codepoints[i].BidiClass == BidiClass.B)
            {
                return true;
            }
        }

        return false;
    }

    private static List<SvgTextBidiRun> CreatePlainTextVisualRuns(IReadOnlyList<BidiCodepoint> codepoints, SvgTextDirection fallbackDirection)
    {
        var visualRuns = new List<SvgTextBidiRun>();
        var paragraphStart = 0;
        for (var i = 0; i <= codepoints.Count; i++)
        {
            if (i < codepoints.Count && codepoints[i].BidiClass != BidiClass.B)
            {
                continue;
            }

            if (i > paragraphStart)
            {
                var paragraphCodepoints = CloneRange(codepoints, paragraphStart, i);
                var paragraphDirection = ResolvePlainTextDirection(paragraphCodepoints, fallbackDirection);
                visualRuns.AddRange(CreateParagraphVisualRuns(paragraphCodepoints, paragraphDirection, SvgUnicodeBidiMode.Normal));
            }

            if (i < codepoints.Count)
            {
                var separator = codepoints[i];
                if (separator.CharLength > 0)
                {
                    visualRuns.Add(new SvgTextBidiRun(
                        separator.CharIndex,
                        separator.CharLength,
                        fallbackDirection,
                        fallbackDirection == SvgTextDirection.RightToLeft ? 1 : 0));
                }
            }

            paragraphStart = i + 1;
        }

        return visualRuns;
    }

    private static List<BidiCodepoint> CloneRange(IReadOnlyList<BidiCodepoint> codepoints, int startIndex, int endIndex)
    {
        var range = new List<BidiCodepoint>(endIndex - startIndex);
        for (var i = startIndex; i < endIndex; i++)
        {
            range.Add(codepoints[i].Clone());
        }

        return range;
    }

    private static List<SvgTextBidiRun> CreateParagraphVisualRuns(
        List<BidiCodepoint> codepoints,
        SvgTextDirection paragraphDirection,
        SvgUnicodeBidiMode mode)
    {
        ResolveExplicitLevels(codepoints, paragraphDirection, mode);
        ResolveWeakClasses(codepoints, paragraphDirection);
        ResolveNeutralClasses(codepoints, paragraphDirection);
        ResolveImplicitLevels(codepoints);

        var logicalRuns = CreateLogicalRuns(codepoints, mode);
        if (logicalRuns.Count <= 1)
        {
            return logicalRuns;
        }

        return ReorderRunsVisually(logicalRuns, paragraphDirection);
    }

    private static SvgTextDirection ResolvePlainTextDirection(IReadOnlyList<BidiCodepoint> codepoints, SvgTextDirection fallback)
    {
        for (var i = 0; i < codepoints.Count; i++)
        {
            var strongDirection = GetStrongDirection(codepoints[i].BidiClass);
            if (strongDirection.HasValue)
            {
                return strongDirection.Value;
            }
        }

        return fallback;
    }

    private static void ResolveExplicitLevels(IReadOnlyList<BidiCodepoint> codepoints, SvgTextDirection baseDirection, SvgUnicodeBidiMode mode)
    {
        var baseLevel = baseDirection == SvgTextDirection.RightToLeft ? 1 : 0;
        var current = new EmbeddingState(
            baseLevel,
            mode is SvgUnicodeBidiMode.BidiOverride or SvgUnicodeBidiMode.IsolateOverride
                ? ToStrongClass(baseDirection)
                : null,
            mode is SvgUnicodeBidiMode.Isolate or SvgUnicodeBidiMode.IsolateOverride,
            mode is SvgUnicodeBidiMode.Isolate or SvgUnicodeBidiMode.IsolateOverride ? 1 : 0);
        var stack = new Stack<EmbeddingState>();

        for (var i = 0; i < codepoints.Count; i++)
        {
            var codepoint = codepoints[i];
            codepoint.Level = current.Level;
            codepoint.IsolateDepth = current.IsolateDepth;
            codepoint.ResolvedClass = codepoint.BidiClass;

            switch (codepoint.BidiClass)
            {
                case BidiClass.LRE:
                case BidiClass.RLE:
                case BidiClass.LRO:
                case BidiClass.RLO:
                case BidiClass.LRI:
                case BidiClass.RLI:
                case BidiClass.FSI:
                    codepoint.ResolvedClass = BidiClass.BN;
                    if (stack.Count >= MaxExplicitDepth)
                    {
                        break;
                    }

                    var nextDirection = codepoint.BidiClass switch
                    {
                        BidiClass.LRE or BidiClass.LRO or BidiClass.LRI => SvgTextDirection.LeftToRight,
                        BidiClass.RLE or BidiClass.RLO or BidiClass.RLI => SvgTextDirection.RightToLeft,
                        BidiClass.FSI => ResolveFirstStrongIsolateDirection(codepoints, i + 1, baseDirection),
                        _ => baseDirection
                    };
                    var nextLevel = GetNextEmbeddingLevel(current.Level, nextDirection);
                    if (nextLevel <= MaxExplicitDepth)
                    {
                        var isIsolateInitiator = codepoint.BidiClass is BidiClass.LRI or BidiClass.RLI or BidiClass.FSI;
                        stack.Push(current);
                        current = new EmbeddingState(
                            nextLevel,
                            codepoint.BidiClass is BidiClass.LRO
                                ? BidiClass.L
                                : codepoint.BidiClass is BidiClass.RLO
                                    ? BidiClass.R
                                    : null,
                            isIsolateInitiator,
                            current.IsolateDepth + (isIsolateInitiator ? 1 : 0));
                    }

                    break;

                case BidiClass.PDF:
                    codepoint.ResolvedClass = BidiClass.BN;
                    if (stack.Count > 0 && !current.Isolate)
                    {
                        current = stack.Pop();
                    }

                    break;

                case BidiClass.PDI:
                    codepoint.ResolvedClass = BidiClass.BN;
                    while (stack.Count > 0)
                    {
                        var previous = stack.Pop();
                        if (current.Isolate)
                        {
                            current = previous;
                            break;
                        }

                        current = previous;
                    }

                    break;

                default:
                    if (current.OverrideClass.HasValue)
                    {
                        codepoint.ResolvedClass = current.OverrideClass.Value;
                        codepoint.ForcedOverride = true;
                    }

                    break;
            }
        }
    }

    private static void ResolveWeakClasses(IReadOnlyList<BidiCodepoint> codepoints, SvgTextDirection baseDirection)
    {
        var previousClassByIsolateDepth = new Dictionary<int, BidiClass>();
        for (var i = 0; i < codepoints.Count; i++)
        {
            var bidiClass = codepoints[i].ResolvedClass;
            if (bidiClass == BidiClass.NSM)
            {
                codepoints[i].ResolvedClass = previousClassByIsolateDepth.TryGetValue(codepoints[i].IsolateDepth, out var previousClass)
                    ? previousClass
                    : StrongClassFromLevel(codepoints[i].Level);
                bidiClass = codepoints[i].ResolvedClass;
            }

            if (bidiClass != BidiClass.BN)
            {
                previousClassByIsolateDepth[codepoints[i].IsolateDepth] = bidiClass;
            }
        }

        for (var i = 0; i < codepoints.Count; i++)
        {
            if (codepoints[i].ResolvedClass == BidiClass.EN &&
                FindPreviousStrongClass(codepoints, i - 1, codepoints[i].IsolateDepth) == BidiClass.AL)
            {
                codepoints[i].ResolvedClass = BidiClass.AN;
            }
        }

        for (var i = 0; i < codepoints.Count; i++)
        {
            if (codepoints[i].ResolvedClass == BidiClass.AL)
            {
                codepoints[i].ResolvedClass = BidiClass.R;
            }
        }

        for (var i = 1; i < codepoints.Count - 1; i++)
        {
            var bidiClass = codepoints[i].ResolvedClass;
            var previous = FindPreviousNonRemovedClass(codepoints, i - 1, codepoints[i].IsolateDepth);
            var next = FindNextNonRemovedClass(codepoints, i + 1, codepoints[i].IsolateDepth);
            if (bidiClass == BidiClass.ES && previous == BidiClass.EN && next == BidiClass.EN)
            {
                codepoints[i].ResolvedClass = BidiClass.EN;
            }
            else if (bidiClass == BidiClass.CS && previous == next && previous is BidiClass.EN or BidiClass.AN)
            {
                codepoints[i].ResolvedClass = previous.Value;
            }
        }

        for (var i = 0; i < codepoints.Count; i++)
        {
            if (codepoints[i].ResolvedClass == BidiClass.ET)
            {
                var start = i;
                while (i + 1 < codepoints.Count && codepoints[i + 1].ResolvedClass == BidiClass.ET)
                {
                    i++;
                }

                var previous = FindPreviousNonRemovedClass(codepoints, start - 1, codepoints[start].IsolateDepth);
                var next = FindNextNonRemovedClass(codepoints, i + 1, codepoints[start].IsolateDepth);
                if (previous == BidiClass.EN || next == BidiClass.EN)
                {
                    for (var j = start; j <= i; j++)
                    {
                        codepoints[j].ResolvedClass = BidiClass.EN;
                    }
                }
            }
        }

        for (var i = 0; i < codepoints.Count; i++)
        {
            if (codepoints[i].ResolvedClass is BidiClass.ES or BidiClass.ET or BidiClass.CS)
            {
                codepoints[i].ResolvedClass = BidiClass.ON;
            }
        }

        for (var i = 0; i < codepoints.Count; i++)
        {
            if (codepoints[i].ResolvedClass == BidiClass.EN &&
                FindPreviousStrongClass(codepoints, i - 1, codepoints[i].IsolateDepth) == BidiClass.L)
            {
                codepoints[i].ResolvedClass = BidiClass.L;
            }
        }
    }

    private static void ResolveNeutralClasses(IReadOnlyList<BidiCodepoint> codepoints, SvgTextDirection baseDirection)
    {
        _ = baseDirection;
        ResolvePairedBracketClasses(codepoints);
        for (var i = 0; i < codepoints.Count; i++)
        {
            if (!codepoints[i].IsBoundaryNeutral)
            {
                continue;
            }

            var start = i;
            var isolateDepth = codepoints[i].IsolateDepth;
            while (i + 1 < codepoints.Count &&
                   codepoints[i + 1].IsBoundaryNeutral &&
                   codepoints[i + 1].IsolateDepth == isolateDepth)
            {
                i++;
            }

            var previous = FindPreviousStrongOrNumberClass(codepoints, start - 1, isolateDepth);
            var next = FindNextStrongOrNumberClass(codepoints, i + 1, isolateDepth);
            var resolved = previous.HasValue && next.HasValue && previous.Value == next.Value
                ? previous.Value
                : StrongClassFromLevel(codepoints[start].Level);
            for (var j = start; j <= i; j++)
            {
                if (codepoints[j].ResolvedClass != BidiClass.BN)
                {
                    codepoints[j].ResolvedClass = resolved;
                }
            }
        }
    }

    private static void ResolvePairedBracketClasses(IReadOnlyList<BidiCodepoint> codepoints)
    {
        var stack = new List<int>();
        var pairs = new List<BracketPair>();
        for (var i = 0; i < codepoints.Count; i++)
        {
            if (!TryGetPairedBracket(codepoints[i].Scalar, out var pair, out var isOpening))
            {
                continue;
            }

            if (isOpening)
            {
                stack.Add(i);
                continue;
            }

            for (var stackIndex = stack.Count - 1; stackIndex >= 0; stackIndex--)
            {
                var openIndex = stack[stackIndex];
                if (codepoints[openIndex].Scalar != pair ||
                    codepoints[openIndex].IsolateDepth != codepoints[i].IsolateDepth)
                {
                    continue;
                }

                pairs.Add(new BracketPair(openIndex, i));
                stack.RemoveAt(stackIndex);
                break;
            }
        }

        for (var i = 0; i < pairs.Count; i++)
        {
            ResolvePairedBracketClass(codepoints, pairs[i]);
        }
    }

    private static void ResolvePairedBracketClass(IReadOnlyList<BidiCodepoint> codepoints, BracketPair pair)
    {
        var embeddingClass = StrongClassFromLevel(codepoints[pair.OpenIndex].Level);
        var oppositeClass = embeddingClass == BidiClass.L ? BidiClass.R : BidiClass.L;
        var hasEmbeddingStrong = false;
        var hasOppositeStrong = false;
        for (var i = pair.OpenIndex + 1; i < pair.CloseIndex; i++)
        {
            if (codepoints[i].IsolateDepth != codepoints[pair.OpenIndex].IsolateDepth)
            {
                continue;
            }

            var strongClass = StrongClass(codepoints[i].ResolvedClass);
            if (!strongClass.HasValue)
            {
                continue;
            }

            if (strongClass.Value == embeddingClass)
            {
                hasEmbeddingStrong = true;
                break;
            }

            if (strongClass.Value == oppositeClass)
            {
                hasOppositeStrong = true;
            }
        }

        BidiClass? resolvedClass = null;
        if (hasEmbeddingStrong)
        {
            resolvedClass = embeddingClass;
        }
        else if (hasOppositeStrong)
        {
            var previousStrong = FindPreviousStrongClass(codepoints, pair.OpenIndex - 1, codepoints[pair.OpenIndex].IsolateDepth);
            resolvedClass = previousStrong == oppositeClass ? oppositeClass : embeddingClass;
        }

        if (resolvedClass.HasValue)
        {
            codepoints[pair.OpenIndex].ResolvedClass = resolvedClass.Value;
            codepoints[pair.CloseIndex].ResolvedClass = resolvedClass.Value;
        }
    }

    private static void ResolveImplicitLevels(IReadOnlyList<BidiCodepoint> codepoints)
    {
        for (var i = 0; i < codepoints.Count; i++)
        {
            var codepoint = codepoints[i];
            if (codepoint.ResolvedClass == BidiClass.BN)
            {
                continue;
            }

            var oddLevel = (codepoint.Level & 1) == 1;
            if (oddLevel)
            {
                if (codepoint.ResolvedClass is BidiClass.L or BidiClass.EN or BidiClass.AN)
                {
                    codepoint.Level++;
                }
            }
            else
            {
                if (codepoint.ResolvedClass == BidiClass.R)
                {
                    codepoint.Level++;
                }
                else if (codepoint.ResolvedClass is BidiClass.EN or BidiClass.AN)
                {
                    codepoint.Level += 2;
                }
            }
        }
    }

    private static List<SvgTextBidiRun> CreateLogicalRuns(IReadOnlyList<BidiCodepoint> codepoints, SvgUnicodeBidiMode mode)
    {
        var runs = new List<SvgTextBidiRun>();
        var currentStart = 0;
        var currentLevel = codepoints[0].Level;
        var currentDirection = GetRunDirection(codepoints[0]);
        var splitEveryCodepoint = mode is SvgUnicodeBidiMode.BidiOverride or SvgUnicodeBidiMode.IsolateOverride;

        for (var i = 1; i < codepoints.Count; i++)
        {
            var direction = GetRunDirection(codepoints[i]);
            var mustSplit = splitEveryCodepoint ||
                            codepoints[i].ForcedOverride ||
                            codepoints[i - 1].ForcedOverride;
            if (!mustSplit && codepoints[i].Level == currentLevel && direction == currentDirection)
            {
                continue;
            }

            AddRunIfNotEmpty(runs, codepoints, currentStart, i - 1, currentDirection, currentLevel);
            currentStart = i;
            currentDirection = direction;
            currentLevel = codepoints[i].Level;
        }

        AddRunIfNotEmpty(runs, codepoints, currentStart, codepoints.Count - 1, currentDirection, currentLevel);
        return runs;
    }

    private static void AddRunIfNotEmpty(
        List<SvgTextBidiRun> runs,
        IReadOnlyList<BidiCodepoint> codepoints,
        int startCodepointIndex,
        int endCodepointIndex,
        SvgTextDirection direction,
        int level)
    {
        var run = CreateRun(codepoints, startCodepointIndex, endCodepointIndex, direction, level);
        if (run.Length > 0)
        {
            runs.Add(run);
        }
    }

    private static SvgTextBidiRun CreateRun(
        IReadOnlyList<BidiCodepoint> codepoints,
        int startCodepointIndex,
        int endCodepointIndex,
        SvgTextDirection direction,
        int level)
    {
        var startCharIndex = codepoints[startCodepointIndex].CharIndex;
        var endCodepoint = codepoints[endCodepointIndex];
        var endCharIndex = endCodepoint.CharIndex + endCodepoint.CharLength;
        return new SvgTextBidiRun(startCharIndex, endCharIndex - startCharIndex, direction, level);
    }

    private static List<SvgTextBidiRun> ReorderRunsVisually(IReadOnlyList<SvgTextBidiRun> logicalRuns, SvgTextDirection baseDirection)
    {
        _ = baseDirection;
        var visualRuns = logicalRuns.ToList();
        var maxLevel = visualRuns.Max(static run => run.Level);

        // UAX #9 rule L2: reverse from the highest level down to the lowest odd level on the line,
        // i.e. the lowest level rounded up to odd. Without odd levels nothing at level 0 is reversed.
        var minOddLevel = visualRuns.Min(static run => run.Level) | 1;

        for (var level = maxLevel; level >= minOddLevel; level--)
        {
            var start = -1;
            for (var i = 0; i <= visualRuns.Count; i++)
            {
                if (i < visualRuns.Count && visualRuns[i].Level >= level)
                {
                    if (start < 0)
                    {
                        start = i;
                    }

                    continue;
                }

                if (start >= 0 && i - start > 1)
                {
                    visualRuns.Reverse(start, i - start);
                }

                start = -1;
            }
        }

        return visualRuns;
    }
}

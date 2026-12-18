#nullable enable

using System;
using System.Collections.Generic;
using System.Globalization;

namespace Svg.Skia;

internal interface ISvgTextDictionaryBreakProvider
{
    bool TryResolveComplexContextBreak(
        IReadOnlyList<string> codepoints,
        int index,
        out bool allowsBreakAfter);
}

internal interface ISvgTextBoundaryResolver : ISvgTextLayoutBreakResolver
{
    bool TryGetBreakOpportunity(
        IReadOnlyList<string> codepoints,
        int index,
        SvgTextLineBreakOptions options,
        bool insideBidiFormatting,
        string? previousCodepoint,
        string? nextCodepoint,
        bool isClusterBoundaryAfter,
        out SvgTextBreakOpportunity opportunity);

    bool AllowsSoftWrapOpportunity(
        IReadOnlyList<string> codepoints,
        int index,
        SvgTextLineBreakOptions options);

    bool StartsNewGraphemeCluster(
        int previousScalar,
        int currentScalar,
        int regionalIndicatorRunLength);

    IReadOnlyList<int> GetGraphemeClusterStartCharIndexes(string text);

    bool IsGraphemeClusterBoundary(
        IReadOnlyList<string> codepoints,
        int beforeCodepointIndex,
        int afterCodepointIndex);

    bool IsGraphemeClusterExtender(int scalar);

    bool IsCombiningOrJoiningCodepoint(int scalar);

    bool IsNoBreakAdjacentFormatControl(string? codepoint);

    bool IsBreakOpportunityWhitespace(
        string codepoint,
        string? previousCodepoint = null,
        string? nextCodepoint = null,
        bool insideBidiFormatting = false);

    bool IsInvisibleBreakOpportunity(
        string codepoint,
        string? previousCodepoint = null,
        string? nextCodepoint = null,
        bool insideBidiFormatting = false);

    int UpdateBidiFormattingDepth(int depth, string codepoint);
}

internal sealed partial class SvgTextBoundaryResolver : ISvgTextBoundaryResolver
{
    private readonly ISvgTextDictionaryBreakProvider? _dictionaryBreakProvider;

    private enum LineBreakClass
    {
        Alphabetic,
        Numeric,
        Ideographic,
        ComplexContext,
        Combining,
        ZeroWidthJoiner,
        Glue,
        WordJoiner,
        Opening,
        Closing,
        ClosingParenthesis,
        BreakAfter,
        BreakBefore,
        BreakBoth,
        Hyphen,
        InfixNumeric,
        SymbolBreakAfter,
        Exclamation,
        Nonstarter,
        PrefixNumeric,
        PostfixNumeric,
        HangulL,
        HangulV,
        HangulT,
        HangulLv,
        HangulLvt,
        RegionalIndicator,
        Other
    }

    public SvgTextBoundaryResolver(ISvgTextDictionaryBreakProvider? dictionaryBreakProvider = null)
    {
        _dictionaryBreakProvider = dictionaryBreakProvider;
    }

    public static SvgTextBoundaryResolver Default { get; } = new();

    public bool TryGetBreakOpportunity(
        IReadOnlyList<string> codepoints,
        int index,
        SvgTextLineBreakOptions options,
        bool insideBidiFormatting,
        string? previousCodepoint,
        string? nextCodepoint,
        bool isClusterBoundaryAfter,
        out SvgTextBreakOpportunity opportunity)
    {
        opportunity = default;
        if (index < 0 || index >= codepoints.Count)
        {
            return false;
        }

        var codepoint = codepoints[index];
        previousCodepoint ??= index > 0 ? codepoints[index - 1] : null;
        nextCodepoint ??= index + 1 < codepoints.Count ? codepoints[index + 1] : null;

        if (codepoint == "\n")
        {
            opportunity = new SvgTextBreakOpportunity(
                index - 1,
                index + 1,
                index,
                SvgTextBreakOpportunityKind.ForcedLine,
                SvgTextBreakPriority.Forced,
                ConsumesCodepoint: true);
            return true;
        }

        if (IsInvisibleBreakOpportunity(codepoint, previousCodepoint, nextCodepoint, insideBidiFormatting) &&
            IsClusterBoundaryAroundInvisibleBreak(codepoints, index))
        {
            opportunity = new SvgTextBreakOpportunity(
                index - 1,
                index + 1,
                index,
                SvgTextBreakOpportunityKind.Invisible,
                SvgTextBreakPriority.Natural,
                ConsumesCodepoint: true);
            return true;
        }

        if (IsBreakOpportunityWhitespace(codepoint, previousCodepoint, nextCodepoint, insideBidiFormatting))
        {
            opportunity = new SvgTextBreakOpportunity(
                index,
                index + 1,
                index,
                SvgTextBreakOpportunityKind.Whitespace,
                SvgTextBreakPriority.Whitespace,
                ConsumesCodepoint: false);
            return true;
        }

        if (!isClusterBoundaryAfter ||
            insideBidiFormatting ||
            IsNoBreakAdjacentFormatControl(previousCodepoint) ||
            IsNoBreakAdjacentFormatControl(nextCodepoint))
        {
            return false;
        }

        if (!AllowsSoftWrapOpportunity(codepoints, index, options))
        {
            if (!AllowsClusterEmergencyBreak(codepoints, index, options, nextCodepoint))
            {
                return false;
            }

            opportunity = new SvgTextBreakOpportunity(
                index,
                index + 1,
                -1,
                SvgTextBreakOpportunityKind.Soft,
                options.LineBreakAnywhere ? SvgTextBreakPriority.Soft : SvgTextBreakPriority.Emergency,
                ConsumesCodepoint: false);
            return true;
        }

        var naturalOptions = options.WithoutEmergencyBreaks();
        var natural = AllowsSoftWrapOpportunity(codepoints, index, naturalOptions);
        opportunity = new SvgTextBreakOpportunity(
            index,
            index + 1,
            -1,
            SvgTextBreakOpportunityKind.Soft,
            natural || options.LineBreakAnywhere ? SvgTextBreakPriority.Soft : SvgTextBreakPriority.Emergency,
            ConsumesCodepoint: false);
        return true;
    }

    public bool AllowsSoftWrapOpportunity(
        SvgTextCodepointRun run,
        int codepointIndex,
        SvgTextLineBreakPolicy policy)
    {
        if (run is null)
        {
            throw new ArgumentNullException(nameof(run));
        }

        var codepoints = new string[run.Codepoints.Count];
        for (var i = 0; i < run.Codepoints.Count; i++)
        {
            codepoints[i] = run.Codepoints[i].Text;
        }

        return AllowsSoftWrapOpportunity(codepoints, codepointIndex, policy.ToLineBreakOptions());
    }

    public bool AllowsSoftWrapOpportunity(
        IReadOnlyList<string> codepoints,
        int index,
        SvgTextLineBreakOptions options)
    {
        if (index < 0 || index + 1 >= codepoints.Count)
        {
            return false;
        }

        var previousScalar = index > 0 ? GetCodepointScalar(codepoints[index - 1]) : -1;
        var currentScalar = GetCodepointScalar(codepoints[index]);
        var nextScalar = GetCodepointScalar(codepoints[index + 1]);
        if (currentScalar < 0 || nextScalar < 0)
        {
            return false;
        }

        var currentClass = GetLineBreakClass(currentScalar);
        var nextClass = GetLineBreakClass(nextScalar);
        if (!IsTypographicBreakBoundary(currentScalar, nextScalar) ||
            IsHardNoBreakBoundary(currentClass, nextClass))
        {
            return false;
        }

        if (options.LineBreakAnywhere)
        {
            return true;
        }

        if (options.OverflowWrapAnywhere)
        {
            return !IsEmergencyBreakSuppressed(currentClass, nextClass);
        }

        if (options.WordBreakBreakAll)
        {
            return !IsEmergencyBreakSuppressed(currentClass, nextClass) &&
                   !IsBreakProhibitedAfter(currentClass, currentScalar, options) &&
                   !IsBreakProhibitedBefore(nextClass, nextScalar, options);
        }

        if (options.WordBreakKeepAll &&
            (IsKeepAllBreakClass(currentClass) || IsKeepAllBreakClass(nextClass)))
        {
            return false;
        }

        if (IsComplexContextBreak(codepoints, index, currentClass, nextClass, out var allowsComplexContextBreak))
        {
            return allowsComplexContextBreak;
        }

        if (IsWordInitialHyphenBreak(previousScalar, currentClass, nextClass) ||
            IsNumericExpressionNoBreak(previousScalar, currentScalar, nextScalar, currentClass, nextClass) ||
            IsApostropheNoBreak(previousScalar, currentScalar, nextScalar, currentClass, nextClass) ||
            IsNonEastAsianClosingToAlnumNoBreak(currentClass, nextClass) ||
            IsAlnumToNonEastAsianOpeningNoBreak(currentClass, nextClass) ||
            IsHangulSyllableNoBreak(currentClass, nextClass) ||
            IsRegionalIndicatorPairNoBreak(codepoints, index, currentClass, nextClass) ||
            IsBreakProhibitedAfter(currentClass, currentScalar, options) ||
            IsBreakProhibitedBefore(nextClass, nextScalar, options) ||
            IsAlphabeticNoBreak(currentClass, nextClass))
        {
            return false;
        }

        return IsHangulClass(currentClass) ||
               IsHangulClass(nextClass) ||
               currentClass is LineBreakClass.Ideographic or
                              LineBreakClass.ComplexContext or
                              LineBreakClass.Closing or
                              LineBreakClass.ClosingParenthesis or
                              LineBreakClass.BreakAfter or
                              LineBreakClass.Hyphen or
                              LineBreakClass.InfixNumeric or
                              LineBreakClass.SymbolBreakAfter or
                              LineBreakClass.Exclamation or
                              LineBreakClass.Nonstarter or
                              LineBreakClass.PostfixNumeric ||
               nextClass is LineBreakClass.Ideographic or
                            LineBreakClass.ComplexContext or
                            LineBreakClass.BreakBefore or
                            LineBreakClass.PrefixNumeric;
    }

    // Hangul breaks like ideographs (UAX #14 LB31) except inside syllable sequences (LB26/LB27),
    // which IsHangulSyllableNoBreak has already excluded.
    private static bool IsHangulClass(LineBreakClass lineBreakClass)
    {
        return lineBreakClass is LineBreakClass.HangulL or
                                 LineBreakClass.HangulV or
                                 LineBreakClass.HangulT or
                                 LineBreakClass.HangulLv or
                                 LineBreakClass.HangulLvt;
    }

    public bool StartsNewGraphemeCluster(
        int previousScalar,
        int currentScalar,
        int regionalIndicatorRunLength)
    {
        if (previousScalar == '\n' || currentScalar == '\n')
        {
            return true;
        }

        if (currentScalar == 0x200D ||
            previousScalar == 0x200D ||
            IsPrependCodepoint(previousScalar) ||
            IsGraphemeClusterExtender(currentScalar) ||
            IsHangulGraphemeClusterContinuation(previousScalar, currentScalar))
        {
            return false;
        }

        if (IsRegionalIndicator(previousScalar) && IsRegionalIndicator(currentScalar))
        {
            return regionalIndicatorRunLength % 2 == 0;
        }

        return true;
    }

    public IReadOnlyList<int> GetGraphemeClusterStartCharIndexes(string text)
    {
        if (string.IsNullOrEmpty(text))
        {
            return Array.Empty<int>();
        }

        var starts = new List<int> { 0 };
        var charIndex = 0;
        var previousScalar = char.ConvertToUtf32(text, charIndex);
        charIndex += previousScalar > 0xFFFF ? 2 : 1;
        var regionalIndicatorRunLength = IsRegionalIndicator(previousScalar) ? 1 : 0;

        while (charIndex < text.Length)
        {
            var currentCharIndex = charIndex;
            var currentScalar = char.ConvertToUtf32(text, charIndex);
            charIndex += currentScalar > 0xFFFF ? 2 : 1;

            if (StartsNewGraphemeCluster(previousScalar, currentScalar, regionalIndicatorRunLength))
            {
                starts.Add(currentCharIndex);
            }

            regionalIndicatorRunLength = IsRegionalIndicator(currentScalar)
                ? starts[starts.Count - 1] == currentCharIndex ? 1 : regionalIndicatorRunLength + 1
                : 0;
            previousScalar = currentScalar;
        }

        return starts;
    }

    public bool IsGraphemeClusterBoundary(
        IReadOnlyList<string> codepoints,
        int beforeCodepointIndex,
        int afterCodepointIndex)
    {
        if (beforeCodepointIndex < 0 ||
            afterCodepointIndex != beforeCodepointIndex + 1 ||
            afterCodepointIndex >= codepoints.Count)
        {
            return false;
        }

        var previousScalar = GetCodepointScalar(codepoints[beforeCodepointIndex]);
        var currentScalar = GetCodepointScalar(codepoints[afterCodepointIndex]);
        if (previousScalar < 0 || currentScalar < 0)
        {
            return false;
        }

        var regionalIndicatorRunLength = 0;
        for (var i = beforeCodepointIndex; i >= 0; i--)
        {
            if (!IsRegionalIndicator(GetCodepointScalar(codepoints[i])))
            {
                break;
            }

            regionalIndicatorRunLength++;
        }

        return StartsNewGraphemeCluster(previousScalar, currentScalar, regionalIndicatorRunLength);
    }

    public bool IsGraphemeClusterExtender(int scalar)
    {
        if (scalar >= 0xFE00 && scalar <= 0xFE0F ||
            scalar >= 0xE0100 && scalar <= 0xE01EF ||
            scalar >= 0x1F3FB && scalar <= 0x1F3FF ||
            scalar >= 0xE0020 && scalar <= 0xE007F)
        {
            return true;
        }

        return IsCombiningOrJoiningCodepoint(scalar);
    }

    public bool IsCombiningOrJoiningCodepoint(int scalar)
    {
        if (scalar is 0x200C or 0x200D or 0x2060 or 0xFEFF ||
            scalar >= 0xFE00 && scalar <= 0xFE0F ||
            scalar >= 0xE0100 && scalar <= 0xE01EF ||
            scalar >= 0x1F3FB && scalar <= 0x1F3FF ||
            scalar >= 0xE0020 && scalar <= 0xE007F)
        {
            return true;
        }

        var category = CharUnicodeInfo.GetUnicodeCategory(char.ConvertFromUtf32(scalar), 0);
        return category is UnicodeCategory.NonSpacingMark or UnicodeCategory.SpacingCombiningMark or UnicodeCategory.EnclosingMark;
    }

    public bool IsBreakOpportunityWhitespace(
        string codepoint,
        string? previousCodepoint = null,
        string? nextCodepoint = null,
        bool insideBidiFormatting = false)
    {
        if (!IsWhitespaceCodepoint(codepoint) ||
            insideBidiFormatting ||
            IsNoBreakAdjacentFormatControl(previousCodepoint) ||
            IsNoBreakAdjacentFormatControl(nextCodepoint))
        {
            return false;
        }

        return codepoint is not "\u00A0" and not "\u2007" and not "\u202F" and not "\u2060" and not "\uFEFF";
    }

    public bool IsInvisibleBreakOpportunity(
        string codepoint,
        string? previousCodepoint = null,
        string? nextCodepoint = null,
        bool insideBidiFormatting = false)
    {
        if (string.IsNullOrEmpty(codepoint) ||
            insideBidiFormatting ||
            IsNoBreakAdjacentFormatControl(previousCodepoint) ||
            IsNoBreakAdjacentFormatControl(nextCodepoint))
        {
            return false;
        }

        var scalar = char.ConvertToUtf32(codepoint, 0);
        return scalar is 0x00AD or 0x200B;
    }

    public int UpdateBidiFormattingDepth(int depth, string codepoint)
    {
        return codepoint switch
        {
            "\u202A" or "\u202B" or "\u202D" or "\u202E" or "\u2066" or "\u2067" or "\u2068" => depth + 1,
            "\u202C" or "\u2069" => Math.Max(0, depth - 1),
            _ => depth
        };
    }

    public bool IsNoBreakAdjacentFormatControl(string? codepoint)
    {
        return codepoint is "\u034F" or "\u061C" or "\u200C" or "\u200D" or "\u200E" or "\u200F" or
            "\u202A" or "\u202B" or "\u202C" or "\u202D" or "\u202E" or "\u2060" or
            "\u2066" or "\u2067" or "\u2068" or "\u2069" or "\uFEFF";
    }

    private bool AllowsClusterEmergencyBreak(
        IReadOnlyList<string> codepoints,
        int index,
        SvgTextLineBreakOptions options,
        string? nextCodepoint)
    {
        if (!options.AllowsCharacterBreaks ||
            index < 0 ||
            index + 1 >= codepoints.Count ||
            string.IsNullOrEmpty(nextCodepoint) ||
            !IsCodepointClusterExtender(codepoints[index]))
        {
            return false;
        }

        var next = nextCodepoint!;
        if (IsHardNoBreakFormatCodepoint(codepoints[index]) ||
            IsHardNoBreakFormatCodepoint(next) ||
            IsCodepointClusterExtender(next))
        {
            return false;
        }

        var nextScalar = GetCodepointScalar(next);
        return nextScalar >= 0 && !IsCombiningOrJoiningCodepoint(nextScalar);
    }

    private static int GetCodepointScalar(string codepoint)
    {
        return string.IsNullOrEmpty(codepoint) ? -1 : char.ConvertToUtf32(codepoint, 0);
    }

    private bool IsTypographicBreakBoundary(int currentScalar, int nextScalar)
    {
        return !IsCombiningOrJoiningCodepoint(currentScalar) &&
               !IsCombiningOrJoiningCodepoint(nextScalar) &&
               currentScalar != 0x200D &&
               nextScalar != 0x200D;
    }

    private static bool IsEmergencyBreakSuppressed(LineBreakClass currentClass, LineBreakClass nextClass)
    {
        return currentClass is LineBreakClass.Combining or
                               LineBreakClass.ZeroWidthJoiner or
                               LineBreakClass.Glue or
                               LineBreakClass.WordJoiner ||
               nextClass is LineBreakClass.Combining or
                            LineBreakClass.ZeroWidthJoiner or
                            LineBreakClass.Glue or
                            LineBreakClass.WordJoiner;
    }

    private static bool IsHardNoBreakBoundary(LineBreakClass currentClass, LineBreakClass nextClass)
    {
        return currentClass is LineBreakClass.Glue or LineBreakClass.WordJoiner ||
               nextClass is LineBreakClass.Glue or LineBreakClass.WordJoiner;
    }

    private static bool IsHardNoBreakFormatCodepoint(string codepoint)
    {
        return !string.IsNullOrEmpty(codepoint) &&
               char.ConvertToUtf32(codepoint, 0) is 0x200C or 0x200D or 0x2060 or 0xFEFF;
    }
}

internal static class SvgDefaultTextBoundaryResolver
{
    public static SvgTextBoundaryResolver Instance => SvgTextBoundaryResolver.Default;
}

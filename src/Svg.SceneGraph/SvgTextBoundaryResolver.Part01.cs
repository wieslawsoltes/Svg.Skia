using System;
using System.Collections.Generic;
using System.Globalization;

namespace Svg.Skia;

internal sealed partial class SvgTextBoundaryResolver
{

    private LineBreakClass GetLineBreakClass(int scalar)
    {
        if (IsCombiningOrJoiningCodepoint(scalar))
        {
            return scalar == 0x200D
                ? LineBreakClass.ZeroWidthJoiner
                : LineBreakClass.Combining;
        }

        // Hangul (UAX #14 JL/JV/JT/H2/H3) is classified before the CJK ranges, which also span the
        // precomposed syllables U+AC00..U+D7A3.
        if (IsHangulJamoL(scalar))
        {
            return LineBreakClass.HangulL;
        }

        if (IsHangulJamoV(scalar))
        {
            return LineBreakClass.HangulV;
        }

        if (IsHangulJamoT(scalar))
        {
            return LineBreakClass.HangulT;
        }

        if (IsHangulLvSyllable(scalar))
        {
            return LineBreakClass.HangulLv;
        }

        if (IsHangulLvtSyllable(scalar))
        {
            return LineBreakClass.HangulLvt;
        }

        if (IsCjkBreakCodepoint(scalar) ||
            scalar is >= 0x3000 and <= 0x303F or >= 0xFF00 and <= 0xFFEF)
        {
            return ClassifyCjkLineBreakClass(scalar);
        }

        if (IsComplexContextCodepoint(scalar))
        {
            return LineBreakClass.ComplexContext;
        }

        if (IsRegionalIndicator(scalar))
        {
            return LineBreakClass.RegionalIndicator;
        }

        if (scalar is 0x00A0 or 0x2007 or 0x202F)
        {
            return LineBreakClass.Glue;
        }

        if (scalar is 0x2060 or 0xFEFF)
        {
            return LineBreakClass.WordJoiner;
        }

        if (IsDashBreakCodepoint(scalar))
        {
            return LineBreakClass.Hyphen;
        }

        if (scalar is 0x002F)
        {
            return LineBreakClass.SymbolBreakAfter;
        }

        if (scalar is 0x002C or 0x002E or 0x003A or 0x003B)
        {
            return LineBreakClass.InfixNumeric;
        }

        if (scalar is 0x0021 or 0x003F or 0x203C or 0x2047 or 0x2048 or 0x2049)
        {
            return LineBreakClass.Exclamation;
        }

        if (scalar is 0x0028 or 0x005B or 0x007B)
        {
            return LineBreakClass.Opening;
        }

        if (scalar is 0x0029 or 0x005D or 0x007D)
        {
            return LineBreakClass.ClosingParenthesis;
        }

        if (scalar is 0x0025 or 0x00A2 or 0x00B0 or 0x2030 or 0x2031)
        {
            return LineBreakClass.PostfixNumeric;
        }

        if (scalar is 0x0024 or 0x00A3 or 0x00A5 or 0x20AC)
        {
            return LineBreakClass.PrefixNumeric;
        }

        if (scalar is 0x0026 or 0x002B)
        {
            return LineBreakClass.BreakBefore;
        }

        if (scalar is 0x007C)
        {
            return LineBreakClass.BreakBoth;
        }

        var category = CharUnicodeInfo.GetUnicodeCategory(char.ConvertFromUtf32(scalar), 0);
        return category switch
        {
            UnicodeCategory.DecimalDigitNumber => LineBreakClass.Numeric,
            UnicodeCategory.OpenPunctuation or UnicodeCategory.InitialQuotePunctuation => LineBreakClass.Opening,
            UnicodeCategory.ClosePunctuation or UnicodeCategory.FinalQuotePunctuation => LineBreakClass.Closing,
            UnicodeCategory.DashPunctuation => LineBreakClass.Hyphen,
            UnicodeCategory.OtherPunctuation => LineBreakClass.BreakAfter,
            UnicodeCategory.CurrencySymbol => LineBreakClass.PrefixNumeric,
            UnicodeCategory.LowercaseLetter or
            UnicodeCategory.UppercaseLetter or
            UnicodeCategory.TitlecaseLetter or
            UnicodeCategory.ModifierLetter or
            UnicodeCategory.OtherLetter or
            UnicodeCategory.LetterNumber => LineBreakClass.Alphabetic,
            _ => LineBreakClass.Other
        };
    }

    private static LineBreakClass ClassifyCjkLineBreakClass(int scalar)
    {
        if (scalar is 0x3008 or 0x300A or 0x300C or 0x300E or 0x3010 or 0x3014 or 0x3016 or 0x3018 or 0x301A or
            0xFF08 or 0xFF3B or 0xFF5B)
        {
            return LineBreakClass.Opening;
        }

        if (scalar is 0x3009 or 0x300B or 0x300D or 0x300F or 0x3011 or 0x3015 or 0x3017 or 0x3019 or 0x301B or
            0x301E or 0x301F or 0xFF09 or 0xFF3D or 0xFF5D)
        {
            return LineBreakClass.Closing;
        }

        if (scalar is 0x3001 or 0x3002 or 0xFF0C or 0xFF0E)
        {
            return LineBreakClass.InfixNumeric;
        }

        if (scalar is 0xFF01 or 0xFF1F or 0xFF1A or 0xFF1B)
        {
            return LineBreakClass.Exclamation;
        }

        if (scalar is 0x30FB or 0xFF65)
        {
            return LineBreakClass.BreakAfter;
        }

        if (IsStrictLineBreakProhibitedBefore(scalar))
        {
            return LineBreakClass.Nonstarter;
        }

        return LineBreakClass.Ideographic;
    }

    private static bool IsBreakProhibitedBefore(
        LineBreakClass lineBreakClass,
        int scalar,
        SvgTextLineBreakOptions options)
    {
        if (lineBreakClass is LineBreakClass.Combining or
            LineBreakClass.ZeroWidthJoiner or
            LineBreakClass.Glue or
            LineBreakClass.WordJoiner or
            LineBreakClass.Closing or
            LineBreakClass.ClosingParenthesis or
            LineBreakClass.Exclamation or
            LineBreakClass.InfixNumeric or
            LineBreakClass.SymbolBreakAfter or
            LineBreakClass.PostfixNumeric)
        {
            return true;
        }

        if (options.LineBreakLoose)
        {
            return false;
        }

        return options.StrictLineBreak &&
               (lineBreakClass == LineBreakClass.Nonstarter ||
                IsStrictLineBreakProhibitedBefore(scalar));
    }

    private static bool IsBreakProhibitedAfter(
        LineBreakClass lineBreakClass,
        int scalar,
        SvgTextLineBreakOptions options)
    {
        _ = scalar;
        _ = options;
        return lineBreakClass is LineBreakClass.Combining or
                                  LineBreakClass.ZeroWidthJoiner or
                                  LineBreakClass.Glue or
                                  LineBreakClass.WordJoiner or
                                  LineBreakClass.Opening or
                                  LineBreakClass.PrefixNumeric or
                                  LineBreakClass.BreakBefore;
    }

    private bool IsComplexContextBreak(
        IReadOnlyList<string> codepoints,
        int index,
        LineBreakClass currentClass,
        LineBreakClass nextClass,
        out bool allowsBreakAfter)
    {
        allowsBreakAfter = false;
        if (currentClass != LineBreakClass.ComplexContext && nextClass != LineBreakClass.ComplexContext)
        {
            return false;
        }

        if (_dictionaryBreakProvider is not null &&
            _dictionaryBreakProvider.TryResolveComplexContextBreak(codepoints, index, out allowsBreakAfter))
        {
            return true;
        }

        allowsBreakAfter = false;
        return true;
    }

    private static bool IsAlphabeticNoBreak(LineBreakClass currentClass, LineBreakClass nextClass)
    {
        return IsAlphabeticLike(currentClass) &&
               IsAlphabeticLike(nextClass);
    }

    private static bool IsAlphabeticLike(LineBreakClass lineBreakClass)
    {
        return lineBreakClass is LineBreakClass.Alphabetic or
                                 LineBreakClass.Numeric or
                                 LineBreakClass.PrefixNumeric or
                                 LineBreakClass.PostfixNumeric;
    }

    private static bool IsCjkBreakClass(LineBreakClass lineBreakClass)
    {
        return lineBreakClass is LineBreakClass.Ideographic or LineBreakClass.Nonstarter;
    }

    private static bool IsKeepAllBreakClass(LineBreakClass lineBreakClass)
    {
        return IsCjkBreakClass(lineBreakClass) ||
               lineBreakClass is LineBreakClass.HangulL or
                                 LineBreakClass.HangulV or
                                 LineBreakClass.HangulT or
                                 LineBreakClass.HangulLv or
                                 LineBreakClass.HangulLvt;
    }

    private static bool IsWordInitialHyphenBreak(
        int previousScalar,
        LineBreakClass currentClass,
        LineBreakClass nextClass)
    {
        if (currentClass != LineBreakClass.Hyphen ||
            !IsAlphabeticLike(nextClass))
        {
            return false;
        }

        return previousScalar < 0 || IsWhitespaceScalar(previousScalar) || IsOpeningPunctuation(previousScalar);
    }

    private static bool IsNumericExpressionNoBreak(
        int previousScalar,
        int currentScalar,
        int nextScalar,
        LineBreakClass currentClass,
        LineBreakClass nextClass)
    {
        if (previousScalar >= 0 &&
            IsNumericScalar(previousScalar) &&
            IsNumericJoinerClass(currentClass) &&
            IsNumericScalar(nextScalar))
        {
            return true;
        }

        if (currentClass == LineBreakClass.Numeric &&
            IsNumericJoinerClass(nextClass))
        {
            return true;
        }

        return currentScalar == 0x002F &&
               previousScalar >= 0 &&
               IsNumericScalar(previousScalar) &&
               IsNumericScalar(nextScalar);
    }

    private static bool IsApostropheNoBreak(
        int previousScalar,
        int currentScalar,
        int nextScalar,
        LineBreakClass currentClass,
        LineBreakClass nextClass)
    {
        _ = nextScalar;
        if (!IsApostropheScalar(currentScalar) ||
            !IsAlphabeticLike(nextClass) ||
            previousScalar < 0 ||
            !IsAlphabeticScalar(previousScalar))
        {
            return false;
        }

        return currentClass is LineBreakClass.BreakAfter or LineBreakClass.Other;
    }

    private static bool IsNumericJoinerClass(LineBreakClass lineBreakClass)
    {
        return lineBreakClass is LineBreakClass.InfixNumeric or
                                 LineBreakClass.SymbolBreakAfter or
                                 LineBreakClass.Hyphen;
    }

    private static bool IsNumericScalar(int scalar)
    {
        return scalar >= 0 &&
               CharUnicodeInfo.GetUnicodeCategory(char.ConvertFromUtf32(scalar), 0) == UnicodeCategory.DecimalDigitNumber;
    }

    private static bool IsAlphabeticScalar(int scalar)
    {
        if (scalar < 0)
        {
            return false;
        }

        var category = CharUnicodeInfo.GetUnicodeCategory(char.ConvertFromUtf32(scalar), 0);
        return category is UnicodeCategory.LowercaseLetter or
                           UnicodeCategory.UppercaseLetter or
                           UnicodeCategory.TitlecaseLetter or
                           UnicodeCategory.ModifierLetter or
                           UnicodeCategory.OtherLetter or
                           UnicodeCategory.LetterNumber;
    }

    private static bool IsApostropheScalar(int scalar)
    {
        return scalar is 0x0027 or 0x2019;
    }

    private static bool IsWhitespaceScalar(int scalar)
    {
        return scalar >= 0 && char.IsWhiteSpace(char.ConvertFromUtf32(scalar), 0);
    }

    private static bool IsWhitespaceCodepoint(string codepoint)
    {
        return !string.IsNullOrEmpty(codepoint) && char.IsWhiteSpace(codepoint, 0);
    }

    private static bool IsOpeningPunctuation(int scalar)
    {
        return scalar is 0x0028 or 0x005B or 0x007B or
            0x2018 or 0x201C or
            0x3008 or 0x300A or 0x300C or 0x300E or 0x3010 or 0x3014 or 0x3016 or 0x3018 or 0x301A or
            0xFF08 or 0xFF3B or 0xFF5B;
    }

    private static bool IsNonEastAsianClosingToAlnumNoBreak(LineBreakClass currentClass, LineBreakClass nextClass)
    {
        return currentClass == LineBreakClass.ClosingParenthesis &&
               IsAlphabeticLike(nextClass);
    }

    private static bool IsAlnumToNonEastAsianOpeningNoBreak(LineBreakClass currentClass, LineBreakClass nextClass)
    {
        return IsAlphabeticLike(currentClass) &&
               nextClass == LineBreakClass.Opening;
    }

    private static bool IsHangulSyllableNoBreak(LineBreakClass currentClass, LineBreakClass nextClass)
    {
        return currentClass == LineBreakClass.HangulL &&
               nextClass is LineBreakClass.HangulL or LineBreakClass.HangulV or LineBreakClass.HangulLv or LineBreakClass.HangulLvt ||
               currentClass is LineBreakClass.HangulV or LineBreakClass.HangulLv &&
               nextClass is LineBreakClass.HangulV or LineBreakClass.HangulT ||
               currentClass is LineBreakClass.HangulT or LineBreakClass.HangulLvt &&
               nextClass == LineBreakClass.HangulT;
    }

    private static bool IsRegionalIndicatorPairNoBreak(
        IReadOnlyList<string> codepoints,
        int index,
        LineBreakClass currentClass,
        LineBreakClass nextClass)
    {
        if (currentClass != LineBreakClass.RegionalIndicator ||
            nextClass != LineBreakClass.RegionalIndicator)
        {
            return false;
        }

        var runLength = 0;
        for (var i = index; i >= 0; i--)
        {
            var scalar = GetCodepointScalar(codepoints[i]);
            if (!IsRegionalIndicator(scalar))
            {
                break;
            }

            runLength++;
        }

        return runLength % 2 == 1;
    }

    private static bool IsComplexContextCodepoint(int scalar)
    {
        return scalar is >= 0x0E00 and <= 0x0E7F or
                         >= 0x0E80 and <= 0x0EFF or
                         >= 0x1000 and <= 0x109F or
                         >= 0x1780 and <= 0x17FF;
    }

    private static bool IsPrependCodepoint(int scalar)
    {
        return scalar is 0x0600 or 0x0601 or 0x0602 or 0x0603 or 0x0604 or 0x0605 or
                         0x06DD or 0x070F or 0x0890 or 0x0891 or
                         >= 0x110BD and <= 0x110CD;
    }

    private static bool IsHangulGraphemeClusterContinuation(int previousScalar, int currentScalar)
    {
        return IsHangulJamoL(previousScalar) &&
               (IsHangulJamoL(currentScalar) || IsHangulJamoV(currentScalar) || IsHangulLvSyllable(currentScalar) || IsHangulLvtSyllable(currentScalar)) ||
               (IsHangulJamoV(previousScalar) || IsHangulLvSyllable(previousScalar)) &&
               (IsHangulJamoV(currentScalar) || IsHangulJamoT(currentScalar)) ||
               (IsHangulJamoT(previousScalar) || IsHangulLvtSyllable(previousScalar)) &&
               IsHangulJamoT(currentScalar);
    }

    private static bool IsHangulJamoL(int scalar)
    {
        return scalar is >= 0x1100 and <= 0x115F or >= 0xA960 and <= 0xA97C;
    }

    private static bool IsHangulJamoV(int scalar)
    {
        return scalar is >= 0x1160 and <= 0x11A7 or >= 0xD7B0 and <= 0xD7C6;
    }

    private static bool IsHangulJamoT(int scalar)
    {
        return scalar is >= 0x11A8 and <= 0x11FF or >= 0xD7CB and <= 0xD7FB;
    }

    private static bool IsHangulLvSyllable(int scalar)
    {
        return scalar is >= 0xAC00 and <= 0xD7A3 &&
               (scalar - 0xAC00) % 28 == 0;
    }

    private static bool IsHangulLvtSyllable(int scalar)
    {
        return scalar is >= 0xAC00 and <= 0xD7A3 &&
               (scalar - 0xAC00) % 28 != 0;
    }

    private static bool IsCjkBreakCodepoint(int scalar)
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

    private static bool IsDashBreakCodepoint(int scalar)
    {
        return scalar is 0x002D or 0x058A or 0x05BE or 0x1400 or 0x1806 or 0x2010 or 0x2012 or 0x2013 or 0x2014 or 0x2E17 or 0x30A0 or 0xFE31 or 0xFE32 or 0xFE58 or 0xFE63 or 0xFF0D or 0x10EAD;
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

    private static bool IsRegionalIndicator(int scalar)
    {
        return scalar is >= 0x1F1E6 and <= 0x1F1FF;
    }

    private bool IsClusterBoundaryAroundInvisibleBreak(IReadOnlyList<string> codepoints, int index)
    {
        if (index > 0 && IsCodepointClusterExtender(codepoints[index - 1]))
        {
            return false;
        }

        return index + 1 >= codepoints.Count || !IsCodepointClusterExtender(codepoints[index + 1]);
    }

    private bool IsCodepointClusterExtender(string codepoint)
    {
        if (string.IsNullOrEmpty(codepoint))
        {
            return false;
        }

        return IsGraphemeClusterExtender(char.ConvertToUtf32(codepoint, 0));
    }
}

using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using Svg.Model;

namespace Svg.Skia;

internal static partial class SvgTextBidiResolver
{

    private static SvgTextDirection GetRunDirection(BidiCodepoint codepoint)
    {
        if ((codepoint.Level & 1) == 1)
        {
            return SvgTextDirection.RightToLeft;
        }

        return codepoint.ResolvedClass == BidiClass.R
            ? SvgTextDirection.RightToLeft
            : SvgTextDirection.LeftToRight;
    }

    private static BidiClass? FindPreviousStrongOrNumberClass(IReadOnlyList<BidiCodepoint> codepoints, int index, int isolateDepth)
    {
        for (var i = index; i >= 0; i--)
        {
            if (codepoints[i].IsolateDepth != isolateDepth)
            {
                continue;
            }

            var bidiClass = StrongOrNumberClass(codepoints[i].ResolvedClass);
            if (bidiClass.HasValue)
            {
                return bidiClass;
            }
        }

        return null;
    }

    private static BidiClass? FindNextStrongOrNumberClass(IReadOnlyList<BidiCodepoint> codepoints, int index, int isolateDepth)
    {
        for (var i = index; i < codepoints.Count; i++)
        {
            if (codepoints[i].IsolateDepth != isolateDepth)
            {
                continue;
            }

            var bidiClass = StrongOrNumberClass(codepoints[i].ResolvedClass);
            if (bidiClass.HasValue)
            {
                return bidiClass;
            }
        }

        return null;
    }

    private static BidiClass? StrongOrNumberClass(BidiClass bidiClass)
    {
        return bidiClass switch
        {
            BidiClass.L => BidiClass.L,
            BidiClass.R or BidiClass.AL => BidiClass.R,
            BidiClass.EN or BidiClass.AN => BidiClass.R,
            _ => null
        };
    }

    private static BidiClass? FindPreviousStrongClass(IReadOnlyList<BidiCodepoint> codepoints, int index, int isolateDepth)
    {
        for (var i = index; i >= 0; i--)
        {
            if (codepoints[i].IsolateDepth != isolateDepth)
            {
                continue;
            }

            var strongClass = StrongClass(codepoints[i].ResolvedClass);
            if (strongClass.HasValue)
            {
                return strongClass.Value;
            }
        }

        return null;
    }

    private static BidiClass? FindPreviousNonRemovedClass(IReadOnlyList<BidiCodepoint> codepoints, int index, int isolateDepth)
    {
        for (var i = index; i >= 0; i--)
        {
            if (codepoints[i].IsolateDepth != isolateDepth ||
                codepoints[i].ResolvedClass == BidiClass.BN)
            {
                continue;
            }

            return codepoints[i].ResolvedClass;
        }

        return null;
    }

    private static BidiClass? FindNextNonRemovedClass(IReadOnlyList<BidiCodepoint> codepoints, int index, int isolateDepth)
    {
        for (var i = index; i < codepoints.Count; i++)
        {
            if (codepoints[i].IsolateDepth != isolateDepth ||
                codepoints[i].ResolvedClass == BidiClass.BN)
            {
                continue;
            }

            return codepoints[i].ResolvedClass;
        }

        return null;
    }

    private static BidiClass? StrongClass(BidiClass bidiClass)
    {
        return bidiClass switch
        {
            BidiClass.L => BidiClass.L,
            BidiClass.R or BidiClass.AL => BidiClass.R,
            _ => null
        };
    }

    private static SvgTextDirection ResolveFirstStrongIsolateDirection(IReadOnlyList<BidiCodepoint> codepoints, int startIndex, SvgTextDirection fallback)
    {
        var depth = 0;
        for (var i = startIndex; i < codepoints.Count; i++)
        {
            var bidiClass = codepoints[i].BidiClass;
            if (bidiClass is BidiClass.LRI or BidiClass.RLI or BidiClass.FSI)
            {
                depth++;
                continue;
            }

            if (bidiClass == BidiClass.PDI)
            {
                if (depth == 0)
                {
                    break;
                }

                depth--;
                continue;
            }

            if (depth > 0)
            {
                continue;
            }

            var strongDirection = GetStrongDirection(bidiClass);
            if (strongDirection.HasValue)
            {
                return strongDirection.Value;
            }
        }

        return fallback;
    }

    private static int GetNextEmbeddingLevel(int currentLevel, SvgTextDirection direction)
    {
        var nextLevel = currentLevel + 1;
        if (direction == SvgTextDirection.LeftToRight && (nextLevel & 1) == 1)
        {
            nextLevel++;
        }
        else if (direction == SvgTextDirection.RightToLeft && (nextLevel & 1) == 0)
        {
            nextLevel++;
        }

        return nextLevel;
    }

    private static BidiClass ToStrongClass(SvgTextDirection direction)
    {
        return direction == SvgTextDirection.RightToLeft ? BidiClass.R : BidiClass.L;
    }

    private static BidiClass StrongClassFromLevel(int level)
    {
        return (level & 1) == 1 ? BidiClass.R : BidiClass.L;
    }

    private static SvgTextDirection? GetStrongDirection(BidiClass bidiClass)
    {
        return bidiClass switch
        {
            BidiClass.L or BidiClass.LRE or BidiClass.LRO or BidiClass.LRI => SvgTextDirection.LeftToRight,
            BidiClass.R or BidiClass.AL or BidiClass.RLE or BidiClass.RLO or BidiClass.RLI => SvgTextDirection.RightToLeft,
            _ => null
        };
    }

    private static bool IsExplicitBidiClass(BidiClass bidiClass)
    {
        return bidiClass is BidiClass.LRE or BidiClass.RLE or BidiClass.LRO or BidiClass.RLO or BidiClass.PDF or
            BidiClass.LRI or BidiClass.RLI or BidiClass.FSI or BidiClass.PDI;
    }

    private static string ReverseByCodepoint(string text)
    {
        var codepoints = CreateCodepoints(text);
        codepoints.Reverse();
        var builder = new StringBuilder(text.Length);
        for (var i = 0; i < codepoints.Count; i++)
        {
            builder.Append(codepoints[i].Text);
        }

        return builder.ToString();
    }

    private static bool TryGetPairedBracket(int scalar, out int pair, out bool isOpening)
    {
        isOpening = true;
        pair = scalar switch
        {
            0x0028 => 0x0029,
            0x005B => 0x005D,
            0x007B => 0x007D,
            0x0F3A => 0x0F3B,
            0x0F3C => 0x0F3D,
            0x169B => 0x169C,
            0x2045 => 0x2046,
            0x207D => 0x207E,
            0x208D => 0x208E,
            0x2308 => 0x2309,
            0x230A => 0x230B,
            0x2329 => 0x232A,
            0x2768 => 0x2769,
            0x276A => 0x276B,
            0x276C => 0x276D,
            0x276E => 0x276F,
            0x2770 => 0x2771,
            0x2772 => 0x2773,
            0x2774 => 0x2775,
            0x27C5 => 0x27C6,
            0x27E6 => 0x27E7,
            0x27E8 => 0x27E9,
            0x27EA => 0x27EB,
            0x27EC => 0x27ED,
            0x27EE => 0x27EF,
            0x2983 => 0x2984,
            0x2985 => 0x2986,
            0x2987 => 0x2988,
            0x2989 => 0x298A,
            0x298B => 0x298C,
            0x298D => 0x2990,
            0x298F => 0x298E,
            0x2991 => 0x2992,
            0x2993 => 0x2994,
            0x2995 => 0x2996,
            0x2997 => 0x2998,
            0x29D8 => 0x29D9,
            0x29DA => 0x29DB,
            0x29FC => 0x29FD,
            0x2E22 => 0x2E23,
            0x2E24 => 0x2E25,
            0x2E26 => 0x2E27,
            0x2E28 => 0x2E29,
            0x3008 => 0x3009,
            0x300A => 0x300B,
            0x300C => 0x300D,
            0x300E => 0x300F,
            0x3010 => 0x3011,
            0x3014 => 0x3015,
            0x3016 => 0x3017,
            0x3018 => 0x3019,
            0x301A => 0x301B,
            0xFE59 => 0xFE5A,
            0xFE5B => 0xFE5C,
            0xFE5D => 0xFE5E,
            0xFF08 => 0xFF09,
            0xFF3B => 0xFF3D,
            0xFF5B => 0xFF5D,
            0xFF5F => 0xFF60,
            0xFF62 => 0xFF63,
            _ => -1
        };

        if (pair >= 0)
        {
            return true;
        }

        isOpening = false;
        pair = scalar switch
        {
            0x0029 => 0x0028,
            0x005D => 0x005B,
            0x007D => 0x007B,
            0x0F3B => 0x0F3A,
            0x0F3D => 0x0F3C,
            0x169C => 0x169B,
            0x2046 => 0x2045,
            0x207E => 0x207D,
            0x208E => 0x208D,
            0x2309 => 0x2308,
            0x230B => 0x230A,
            0x232A => 0x2329,
            0x2769 => 0x2768,
            0x276B => 0x276A,
            0x276D => 0x276C,
            0x276F => 0x276E,
            0x2771 => 0x2770,
            0x2773 => 0x2772,
            0x2775 => 0x2774,
            0x27C6 => 0x27C5,
            0x27E7 => 0x27E6,
            0x27E9 => 0x27E8,
            0x27EB => 0x27EA,
            0x27ED => 0x27EC,
            0x27EF => 0x27EE,
            0x2984 => 0x2983,
            0x2986 => 0x2985,
            0x2988 => 0x2987,
            0x298A => 0x2989,
            0x298C => 0x298B,
            0x298E => 0x298F,
            0x2990 => 0x298D,
            0x2992 => 0x2991,
            0x2994 => 0x2993,
            0x2996 => 0x2995,
            0x2998 => 0x2997,
            0x29D9 => 0x29D8,
            0x29DB => 0x29DA,
            0x29FD => 0x29FC,
            0x2E23 => 0x2E22,
            0x2E25 => 0x2E24,
            0x2E27 => 0x2E26,
            0x2E29 => 0x2E28,
            0x3009 => 0x3008,
            0x300B => 0x300A,
            0x300D => 0x300C,
            0x300F => 0x300E,
            0x3011 => 0x3010,
            0x3015 => 0x3014,
            0x3017 => 0x3016,
            0x3019 => 0x3018,
            0x301B => 0x301A,
            0xFE5A => 0xFE59,
            0xFE5C => 0xFE5B,
            0xFE5E => 0xFE5D,
            0xFF09 => 0xFF08,
            0xFF3D => 0xFF3B,
            0xFF5D => 0xFF5B,
            0xFF60 => 0xFF5F,
            0xFF63 => 0xFF62,
            _ => -1
        };

        return pair >= 0;
    }

    private static BidiClass GetBidiClass(int scalar)
    {
        return scalar switch
        {
            0x000A or 0x000D or 0x0085 or 0x2029 => BidiClass.B,
            0x0009 or 0x000B or 0x001F => BidiClass.S,
            0x0020 or 0x00A0 or 0x1680 or 0x202F or 0x205F or 0x3000 => BidiClass.WS,
            >= 0x2000 and <= 0x200A => BidiClass.WS,
            0x061C => BidiClass.AL,
            0x200E => BidiClass.L,
            0x200F => BidiClass.R,
            0x202A => BidiClass.LRE,
            0x202B => BidiClass.RLE,
            0x202C => BidiClass.PDF,
            0x202D => BidiClass.LRO,
            0x202E => BidiClass.RLO,
            0x2066 => BidiClass.LRI,
            0x2067 => BidiClass.RLI,
            0x2068 => BidiClass.FSI,
            0x2069 => BidiClass.PDI,
            >= '0' and <= '9' => BidiClass.EN,
            >= 0x0660 and <= 0x0669 => BidiClass.AN,
            >= 0x06F0 and <= 0x06F9 => BidiClass.AN,
            '+' or '-' => BidiClass.ES,
            ',' or '.' or '/' or ':' => BidiClass.CS,
            '$' or '%' or '#' or 0x00A2 or 0x00A3 or 0x00A4 or 0x00A5 => BidiClass.ET,
            >= 0x0590 and <= 0x05FF => BidiClass.R,
            >= 0x0600 and <= 0x08FF => BidiClass.AL,
            >= 0xFB1D and <= 0xFDFF => BidiClass.AL,
            >= 0xFE70 and <= 0xFEFF => BidiClass.AL,
            >= 0x10800 and <= 0x10FFF => BidiClass.R,
            >= 0x1E800 and <= 0x1EEFF => BidiClass.AL,
            _ => GetBidiClassFromUnicodeCategory(scalar)
        };
    }

    private static int Clamp(int value, int min, int max)
    {
        if (value < min)
        {
            return min;
        }

        return value > max ? max : value;
    }

    private static BidiClass GetBidiClassFromUnicodeCategory(int scalar)
    {
        var text = char.ConvertFromUtf32(scalar);
        var category = CharUnicodeInfo.GetUnicodeCategory(text, 0);
        return category switch
        {
            UnicodeCategory.NonSpacingMark or UnicodeCategory.SpacingCombiningMark or UnicodeCategory.EnclosingMark => BidiClass.NSM,
            UnicodeCategory.Format or UnicodeCategory.Control => BidiClass.BN,
            UnicodeCategory.DecimalDigitNumber => BidiClass.EN,
            UnicodeCategory.UppercaseLetter or
            UnicodeCategory.LowercaseLetter or
            UnicodeCategory.TitlecaseLetter or
            UnicodeCategory.ModifierLetter or
            UnicodeCategory.OtherLetter or
            UnicodeCategory.LetterNumber => BidiClass.L,
            _ => BidiClass.ON
        };
    }
}

using System.Collections.Generic;

namespace Svg.Skia;

internal static partial class SvgSceneTextCompiler
{
    // Soft wrap opportunities come from SvgTextLineBreakPlanner. The unused UAX #14 classifier that lived here, whose
    // Hangul syllable rules were unreachable behind the CJK range check, was removed (#660).
    private static bool AllowsInlineSizeSoftWrapOpportunity(
        IReadOnlyList<string> codepoints,
        int index,
        InlineSizeLineBreakOptions options)
    {
        return SvgTextLineBreakPlanner.AllowsSoftWrapOpportunity(
            codepoints,
            index,
            new SvgTextLineBreakOptions(
                options.OverflowWrapAnywhere,
                options.WordBreakBreakAll,
                options.WordBreakKeepAll,
                options.LineBreakAnywhere,
                options.LineBreakLoose,
                options.StrictLineBreak));
    }

    private static bool IsWhitespaceScalar(int scalar)
    {
        return scalar >= 0 && char.IsWhiteSpace(char.ConvertFromUtf32(scalar), 0);
    }
}

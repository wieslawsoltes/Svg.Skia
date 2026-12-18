using System;
using System.Collections.Generic;
using System.Reflection;
using Svg.Skia;
using Xunit;

namespace Svg.Skia.UnitTests;

public class HangulLineBreakTests
{
    private static readonly Type s_plannerType =
        typeof(SvgSceneNode).Assembly.GetType("Svg.Skia.SvgTextLineBreakPlanner", throwOnError: true)!;

    private static readonly Type s_optionsType =
        typeof(SvgSceneNode).Assembly.GetType("Svg.Skia.SvgTextLineBreakOptions", throwOnError: true)!;

    private static bool AllowsBreak(params string[] codepoints)
    {
        var method = s_plannerType.GetMethod(
            "AllowsSoftWrapOpportunity",
            BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static)!;
        return (bool)method.Invoke(null, new object?[] { (IReadOnlyList<string>)codepoints, 0, Activator.CreateInstance(s_optionsType) })!;
    }

    [Theory]
    [InlineData("\uAC00", "\u11A8")] // LV syllable + trailing jamo (LB26)
    [InlineData("\uAC01", "\u11A8")] // LVT syllable + trailing jamo (LB26)
    [InlineData("\u1100", "\u1161")] // leading + vowel jamo (LB26)
    [InlineData("\u1100", "\uAC00")] // leading jamo + syllable (LB26)
    public void HangulSyllableSequences_DoNotBreak(string current, string next)
    {
        Assert.False(AllowsBreak(current, next));
    }

    [Theory]
    [InlineData("\uAC00", "\uB098")] // syllable + syllable
    [InlineData("\uAC01", "\uB098")] // LVT + LV
    [InlineData("\uAC00", "\u4E00")] // syllable + ideograph
    public void BetweenHangulSyllables_BreaksAreAllowed(string current, string next)
    {
        Assert.True(AllowsBreak(current, next));
    }
}

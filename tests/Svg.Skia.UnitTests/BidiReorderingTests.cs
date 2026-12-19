using System;
using System.Reflection;
using Svg.Skia;
using Xunit;

namespace Svg.Skia.UnitTests;

public class BidiReorderingTests
{
    private static readonly Type s_resolverType =
        typeof(SvgSceneNode).Assembly.GetType("Svg.Skia.SvgTextBidiResolver", throwOnError: true)!;

    private static readonly Type s_directionType =
        typeof(SvgSceneNode).Assembly.GetType("Svg.Skia.SvgTextDirection", throwOnError: true)!;

    private static readonly Type s_modeType =
        typeof(SvgSceneNode).Assembly.GetType("Svg.Skia.SvgUnicodeBidiMode", throwOnError: true)!;

    private static string GetVisualText(string text)
    {
        var method = s_resolverType.GetMethod(
            "TryGetVisualText",
            BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static,
            binder: null,
            new[] { typeof(string), s_directionType, s_modeType, typeof(string).MakeByRefType() },
            modifiers: null)!;
        var args = new object?[] { text, Enum.Parse(s_directionType, "LeftToRight"), Enum.Parse(s_modeType, "Normal"), null };
        method.Invoke(null, args);
        return (string)args[3]!;
    }

    [Theory]
    [InlineData("abc\u2066def\u2069")]
    [InlineData("x\u202A123\u202C")]
    [InlineData("abc\u202Adef\u202C ghi")]
    public void LeftToRightText_WithoutOddLevels_KeepsLogicalOrder(string text)
    {
        var visual = GetVisualText(text);

        Assert.Equal(StripControls(text), StripControls(visual));
    }

    [Fact]
    public void HebrewInsideLatin_KeepsRunOrder()
    {
        // Runs are reordered; characters inside an RTL run stay logical (the shaper reverses them).
        var visual = GetVisualText("ab \u05D0\u05D1\u05D2 cd");

        Assert.Equal("ab \u05D0\u05D1\u05D2 cd", StripControls(visual));
    }

    private static string StripControls(string value)
    {
        var builder = new System.Text.StringBuilder();
        foreach (var ch in value)
        {
            if (ch is not ('\u202A' or '\u202B' or '\u202C' or '\u202D' or '\u202E' or '\u2066' or '\u2067' or '\u2068' or '\u2069'))
            {
                builder.Append(ch);
            }
        }

        return builder.ToString();
    }
}

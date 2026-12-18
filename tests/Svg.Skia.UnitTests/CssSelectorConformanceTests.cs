using System.Linq;
using Xunit;

namespace Svg.Skia.UnitTests;

// CSS Selectors 3 :nth-child / :nth-last-child (issue 599) and selector specificity (issue 598),
// required by SVG 1.1 6.1 (styling.SVGUseOfCSS#1) for CSS-styled content.
public class CssSelectorConformanceTests
{
    [Theory]
    [InlineData(":nth-child(2n)", "2,4")]
    [InlineData(":nth-child(2n+1)", "1,3,5")]
    [InlineData(":nth-child(odd)", "1,3,5")]
    [InlineData(":nth-child(-n+2)", "1,2")]
    [InlineData(":nth-child(3)", "3")]
    [InlineData(":nth-child(n+4)", "4,5")]
    [InlineData(":nth-child(0n+0)", "")]
    [InlineData(":nth-last-child(2)", "4")]
    [InlineData(":nth-last-child(2n)", "2,4")]
    [InlineData(":nth-last-child(-n+2)", "4,5")]
    public void NthChildSelectors_MatchCssSemantics(string selector, string expected)
    {
        var document = SvgDocument.FromSvg<SvgDocument>(
            "<svg xmlns=\"http://www.w3.org/2000/svg\"><style>rect" + selector + "{fill:red}</style>" +
            "<g><rect id=\"r1\"/><rect id=\"r2\"/><rect id=\"r3\"/><rect id=\"r4\"/><rect id=\"r5\"/></g></svg>");

        var red = Enumerable.Range(1, 5)
            .Where(i => document.GetElementById<SvgRectangle>($"r{i}").Fill is SvgColourServer { Colour.R: 255 })
            .Select(i => i.ToString());

        Assert.Equal(expected, string.Join(",", red));
    }

    // Selectors Level 3 §6.6.7 negation (and the Level 4 selector-list form); expected sets match Chrome.
    [Theory]
    [InlineData("rect:not(.a)", "r3,r4")]
    [InlineData("rect:not([class])", "r3,r4")]
    [InlineData("rect:not(g rect)", "r3,r4")]
    [InlineData("rect:not(.a):not(#r4)", "r3")]
    [InlineData("rect:not(.a, #r3)", "r4")]
    [InlineData("g > :not(.b)", "r1")]
    public void NotSelectors_MatchCssSemantics(string selector, string expected)
    {
        var document = SvgDocument.FromSvg<SvgDocument>(
            "<svg xmlns=\"http://www.w3.org/2000/svg\"><style>" + selector + "{fill:red}</style>" +
            "<g><rect id=\"r1\" class=\"a\"/><rect id=\"r2\" class=\"a b\"/></g><rect id=\"r3\"/><rect id=\"r4\"/></svg>");

        var red = Enumerable.Range(1, 4)
            .Where(i => document.GetElementById<SvgRectangle>($"r{i}").Fill is SvgColourServer { Colour.R: 255 })
            .Select(i => $"r{i}");

        Assert.Equal(expected, string.Join(",", red));
    }

    [Fact]
    public void IdSelector_OutranksSixteenClasses()
    {
        var classes = string.Join("", Enumerable.Range(0, 16).Select(i => $".c{i}"));
        var classList = string.Join(" ", Enumerable.Range(0, 16).Select(i => $"c{i}"));
        var document = SvgDocument.FromSvg<SvgDocument>(
            "<svg xmlns=\"http://www.w3.org/2000/svg\"><style>#target{fill:green} rect" + classes + "{fill:red}</style>" +
            $"<rect id=\"target\" class=\"{classList}\"/></svg>");

        var fill = Assert.IsType<SvgColourServer>(document.GetElementById<SvgRectangle>("target").Fill);
        Assert.Equal(0, fill.Colour.R);
        Assert.Equal(128, fill.Colour.G);
    }
}

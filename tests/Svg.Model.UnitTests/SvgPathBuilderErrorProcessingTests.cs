using System;
using Svg;
using Svg.Pathing;
using Xunit;

namespace Svg.Model.UnitTests;

// SVG 1.1 F.6 (implnote.PathElementImplementationNotes#2, #7) and 8.3.9: a path is rendered up to,
// but not including, the command that contains the first error in its path data.
public class SvgPathBuilderErrorProcessingTests
{
    [Theory]
    [InlineData("M 10 10 L 20 20 L 50 50", 3)]
    [InlineData("M 10 10 L 20 20 X L 50 50", 2)]
    [InlineData("M 10 10 L 20 20 30", 2)]
    [InlineData("M 10 10 20 20 30 30", 3)]
    [InlineData("M 10 10 L", 1)]
    [InlineData("L 10 10 L 20 20", 0)]
    [InlineData("10 10 L 20 20", 0)]
    [InlineData("M 10 10 Z 5 L 20 20", 2)]
    [InlineData("M 10 10 Z L 20 20", 3)]
    [InlineData("M 10 10 L 20 20 # L 50 50", 2)]
    [InlineData("M 10 10 L 1e L 50 50", 1)]
    [InlineData("M 10 10 L 1e2,-.5e-1 L .5.5", 3)]
    [InlineData("M100,100 h-25 a25,25 0 6 0 -25,25 z", 2)]
    [InlineData("M100,100 h-25 a25,25 0 1,0 -25,25 z", 4)]
    [InlineData("M100,100 a25,25 0 1025,25", 2)]
    [InlineData("", 0)]
    public void Parse_StopsBeforeTheCommandContainingTheFirstError(string data, int expectedSegments)
    {
        var segments = SvgPathBuilder.Parse(data.AsSpan());

        Assert.Equal(expectedSegments, segments.Count);
    }

    [Fact]
    public void Parse_KeepsTheSegmentsBeforeAnUnknownCommand()
    {
        var segments = SvgPathBuilder.Parse("M 10 10 L 20 20 X L 50 50".AsSpan());

        Assert.IsType<SvgMoveToSegment>(segments[0]);
        var line = Assert.IsType<SvgLineSegment>(segments[1]);
        Assert.Equal(20f, line.End.X);
        Assert.Equal(20f, line.End.Y);
    }
}

public class SvgPathBuilderCssPathFunctionTests
{
    [Theory]
    [InlineData("path('M 20 20 H 40 V 42 H 20 Z')", 5)]
    [InlineData("path(\"M 0 0 L 10 10\")", 2)]
    [InlineData("M 0 0 L 10 10", 2)]
    public void ConvertFrom_UnwrapsTheCssPathFunction(string value, int expectedSegments)
    {
        var segments = Assert.IsType<SvgPathSegmentList>(new SvgPathBuilder().ConvertFrom(null, System.Globalization.CultureInfo.InvariantCulture, value));

        Assert.Equal(expectedSegments, segments.Count);
    }
}

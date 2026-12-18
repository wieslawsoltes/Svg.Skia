using System;
using System.Globalization;
using System.Threading;
using Svg.DataTypes;
using Xunit;

namespace Svg.Model.UnitTests;

// SVG 1.1 4.2 <angle> (types.BasicDataTypes#3, #4) for marker orient.
public class SvgOrientConverterTests
{
    [Theory]
    [InlineData("45", 45f)]
    [InlineData("45deg", 45f)]
    [InlineData("22.5", 22.5f)]
    [InlineData("100grad", 90f)]
    [InlineData("0.5turn", 180f)]
    [InlineData("-1e1deg", -10f)]
    [InlineData(" 30 ", 30f)]
    public void ConvertFrom_ParsesAnglesInDegrees(string text, float expected)
    {
        var orient = Assert.IsType<SvgOrient>(new SvgOrientConverter().ConvertFrom(null, CultureInfo.InvariantCulture, text));

        Assert.False(orient.IsAuto);
        Assert.Equal(expected, orient.Angle, 4);
    }

    [Fact]
    public void ConvertFrom_RadiansAreConverted()
    {
        var orient = Assert.IsType<SvgOrient>(new SvgOrientConverter().ConvertFrom(null, CultureInfo.InvariantCulture, "3.14159265rad"));

        Assert.Equal(180f, orient.Angle, 3);
    }

    [Theory]
    [InlineData("45DEG")]
    [InlineData("45 deg")]
    [InlineData("deg")]
    [InlineData("forty")]
    public void ConvertFrom_RejectsMalformedAngles(string text)
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => new SvgOrientConverter().ConvertFrom(null, CultureInfo.InvariantCulture, text));
    }

    [Fact]
    public void ConvertFrom_IsCultureInvariant()
    {
        var previous = Thread.CurrentThread.CurrentCulture;
        try
        {
            Thread.CurrentThread.CurrentCulture = new CultureInfo("de-DE");
            var orient = Assert.IsType<SvgOrient>(new SvgOrientConverter().ConvertFrom(null, CultureInfo.CurrentCulture, "22.5"));
            Assert.Equal(22.5f, orient.Angle, 4);
        }
        finally
        {
            Thread.CurrentThread.CurrentCulture = previous;
        }
    }

    [Theory]
    [InlineData("auto", false)]
    [InlineData("auto-start-reverse", true)]
    public void ConvertFrom_AutoKeywords(string text, bool reverse)
    {
        var orient = Assert.IsType<SvgOrient>(new SvgOrientConverter().ConvertFrom(null, CultureInfo.InvariantCulture, text));

        Assert.True(orient.IsAuto);
        Assert.Equal(reverse, orient.IsAutoStartReverse);
    }
}

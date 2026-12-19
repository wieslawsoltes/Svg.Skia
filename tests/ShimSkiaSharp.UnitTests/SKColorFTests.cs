using ShimSkiaSharp;
using Xunit;

namespace ShimSkiaSharp.UnitTests;

public class SKColorFTests
{
    [Fact]
    public void Implicit_To_SKColor_Works()
    {
        var colorF = new SKColorF(0.5f, 0.25f, 0.75f, 0.4f);
        SKColor color = colorF;
        // Rounded to the nearest byte like Skia (#594).
        Assert.Equal((byte)128, color.Red);
        Assert.Equal((byte)64, color.Green);
        Assert.Equal((byte)191, color.Blue);
        Assert.Equal((byte)102, color.Alpha);
    }

    [Fact]
    public void ToString_Returns_CommaSeparatedValues()
    {
        var colorF = new SKColorF(1f, 0.5f, 0.25f, 0f);
        Assert.Equal("1, 0.5, 0.25, 0", colorF.ToString());
    }
}

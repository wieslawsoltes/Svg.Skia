using ShimSkiaSharp;
using Svg.Model.Services;
using Xunit;

namespace Svg.Model.UnitTests;

public class MaskingServiceTests
{
    [Fact]
    public void GetClipRect_ParsesWhitespaceSyntaxUnitsAndAuto()
    {
        // Whitespace and commas share the SVG 1.1 meaning: offsets inward from each side; auto keeps the edge (#597).
        var rect = MaskingService.GetClipRect("rect(10px auto 30px 5px)", SKRect.Create(2f, 3f, 100f, 80f));

        Assert.NotNull(rect);
        Assert.Equal(7f, rect!.Value.Left);
        Assert.Equal(13f, rect.Value.Top);
        Assert.Equal(102f, rect.Value.Right);
        Assert.Equal(53f, rect.Value.Bottom);
    }

    [Theory]
    [InlineData("rect(10, 90, 90, 10)", "rect(10 90 90 10)")]
    [InlineData("rect(10,10,10,10)", "rect(10 10 10 10)")]
    [InlineData("rect(5px, auto, 7px, auto)", "rect(5px auto 7px auto)")]
    public void GetClipRect_SeparatorDoesNotChangeTheMeaning(string commas, string spaces)
    {
        var bounds = SKRect.Create(0f, 0f, 100f, 100f);

        Assert.Equal(MaskingService.GetClipRect(commas, bounds), MaskingService.GetClipRect(spaces, bounds));
    }

    [Fact]
    public void GetClipRect_PreservesLegacyCommaSyntaxAsOffsets()
    {
        var rect = MaskingService.GetClipRect("rect(10, 40, 30, 5)", SKRect.Create(2f, 3f, 100f, 80f));

        Assert.NotNull(rect);
        Assert.Equal(7f, rect!.Value.Left);
        Assert.Equal(13f, rect.Value.Top);
        Assert.Equal(62f, rect.Value.Right);
        Assert.Equal(53f, rect.Value.Bottom);
    }
}

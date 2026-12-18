using Svg.Skia;
using Xunit;

namespace Svg.Skia.UnitTests;

public class CssBasicShapeClipPathTests
{
    private static SkiaSharp.SKBitmap Render(string clipPath)
    {
        var svgText = $"""
            <svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 20 20">
              <rect width="20" height="20" fill="#00ff00" clip-path="{clipPath}" />
            </svg>
            """;
        using var svg = new SKSvg();
        svg.FromSvg(svgText);
        var bitmap = new SkiaSharp.SKBitmap(20, 20);
        using var canvas = new SkiaSharp.SKCanvas(bitmap);
        canvas.Clear(SkiaSharp.SKColors.Transparent);
        canvas.DrawPicture(svg.Picture);
        canvas.Flush();
        return bitmap;
    }

    [Fact]
    public void InsetRound_RoundsAllCorners()
    {
        using var bitmap = Render("inset(0 round 10px)");

        Assert.True(bitmap.GetPixel(1, 1).Alpha < 20, $"top-left corner should be clipped but was {bitmap.GetPixel(1, 1)}");
        Assert.True(bitmap.GetPixel(18, 18).Alpha < 20, $"bottom-right corner should be clipped but was {bitmap.GetPixel(18, 18)}");
        Assert.True(bitmap.GetPixel(10, 10).Alpha > 200, $"centre should be visible but was {bitmap.GetPixel(10, 10)}");
        Assert.True(bitmap.GetPixel(10, 1).Alpha > 200, $"top edge middle should be visible but was {bitmap.GetPixel(10, 1)}");
    }

    [Fact]
    public void InsetRound_PerCornerRadii()
    {
        using var bitmap = Render("inset(0 round 10px 0 0 0)");

        Assert.True(bitmap.GetPixel(1, 1).Alpha < 20, $"top-left corner should be clipped but was {bitmap.GetPixel(1, 1)}");
        Assert.True(bitmap.GetPixel(18, 1).Alpha > 200, $"top-right corner should be visible but was {bitmap.GetPixel(18, 1)}");
        Assert.True(bitmap.GetPixel(1, 18).Alpha > 200, $"bottom-left corner should be visible but was {bitmap.GetPixel(1, 18)}");
    }

    [Fact]
    public void Inset_WithoutRound_KeepsSquareCorners()
    {
        using var bitmap = Render("inset(2px)");

        Assert.True(bitmap.GetPixel(0, 0).Alpha < 20);
        Assert.True(bitmap.GetPixel(3, 3).Alpha > 200);
    }

    [Theory]
    [InlineData("circle(5px at center)")]
    [InlineData("circle(5px at 50% 50%)")]
    public void CirclePosition_KeywordCenter(string clipPath)
    {
        using var bitmap = Render(clipPath);

        Assert.True(bitmap.GetPixel(10, 10).Alpha > 200, $"centre should be visible but was {bitmap.GetPixel(10, 10)}");
        Assert.True(bitmap.GetPixel(1, 1).Alpha < 20, $"corner should be clipped but was {bitmap.GetPixel(1, 1)}");
    }

    [Theory]
    [InlineData("circle(4px at right 5px top 5px)")]
    [InlineData("circle(4px at top 5px right 5px)")]
    public void CirclePosition_EdgeOffsets(string clipPath)
    {
        using var bitmap = Render(clipPath);

        Assert.True(bitmap.GetPixel(15, 5).Alpha > 200, $"centre at (15, 5) should be visible but was {bitmap.GetPixel(15, 5)}");
        Assert.True(bitmap.GetPixel(5, 15).Alpha < 20, $"opposite corner should be clipped but was {bitmap.GetPixel(5, 15)}");
    }

    [Fact]
    public void CirclePosition_KeywordsInEitherOrder()
    {
        using var topRight = Render("circle(6px at top right)");
        using var rightTop = Render("circle(6px at right top)");

        Assert.True(topRight.GetPixel(18, 1).Alpha > 200, $"top-right corner should be visible but was {topRight.GetPixel(18, 1)}");
        Assert.Equal(rightTop.GetPixel(18, 1), topRight.GetPixel(18, 1));
        Assert.Equal(rightTop.GetPixel(1, 18), topRight.GetPixel(1, 18));
    }

    private static SkiaSharp.SKBitmap RenderDocument(string svgText)
    {
        using var svg = new SKSvg();
        svg.FromSvg(svgText);
        var bitmap = new SkiaSharp.SKBitmap(20, 20);
        using var canvas = new SkiaSharp.SKCanvas(bitmap);
        canvas.Clear(SkiaSharp.SKColors.Transparent);
        canvas.DrawPicture(svg.Picture);
        canvas.Flush();
        return bitmap;
    }

    [Theory]
    [InlineData("evenodd", "nonzero", true)]
    [InlineData("nonzero", "evenodd", false)]
    [InlineData(null, "evenodd", false)]
    [InlineData("evenodd", null, false)]
    public void ClipRule_ChildValueWinsOverClipPathValue(string? clipPathRule, string? childRule, bool innerVisible)
    {
        var clipPathAttribute = clipPathRule is null ? string.Empty : $" clip-rule=\"{clipPathRule}\"";
        var childAttribute = childRule is null ? string.Empty : $" clip-rule=\"{childRule}\"";
        var svgText = $"""
            <svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 20 20">
              <clipPath id="c"{clipPathAttribute}>
                <path d="M0 0H20V20H0Z M5 5H15V15H5Z"{childAttribute} />
              </clipPath>
              <rect width="20" height="20" fill="#00ff00" clip-path="url(#c)" />
            </svg>
            """;

        using var bitmap = RenderDocument(svgText);

        Assert.True(bitmap.GetPixel(1, 1).Alpha > 200);
        Assert.Equal(innerVisible, bitmap.GetPixel(10, 10).Alpha > 200);
    }
}

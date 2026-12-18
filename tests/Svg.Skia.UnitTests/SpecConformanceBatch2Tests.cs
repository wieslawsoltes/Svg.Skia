using Xunit;
using SkiaBitmap = SkiaSharp.SKBitmap;
using SkiaCanvas = SkiaSharp.SKCanvas;
using SkiaColor = SkiaSharp.SKColor;
using SkiaColors = SkiaSharp.SKColors;

namespace Svg.Skia.UnitTests;

// SVG 1.1 coords.ViewBoxAttribute#1/#2, coords.PreserveAspectRatioAttribute#4,
// pservers.GradientStops#1, shapes.RectElement#1 and shapes.EllipseElement#1. Mirrored by the Lean
// modules under formal/SvgSkiaLean/Src/SvgCustom/DataTypes and formal/SvgSkiaLean/Src/SvgModel.
public class SpecConformanceBatch2Tests
{
    [Fact]
    public void ViewBox_AcceptsTabsAndNewlinesAsSeparators()
    {
        var document = SvgDocument.FromSvg<SvgDocument>("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0\t0\n100\r\n50\"/>");

        Assert.Equal(100f, document.ViewBox.Width);
        Assert.Equal(50f, document.ViewBox.Height);
    }

    [Fact]
    public void ViewBox_NegativeSizeIsRejected()
    {
        var document = SvgDocument.FromSvg<SvgDocument>("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 -100 50\"/>");

        Assert.Equal(SvgViewBox.Empty, document.ViewBox);
    }

    [Theory]
    [InlineData("3")]
    [InlineData("xMinYMin,xMaxYMax")]
    [InlineData("xminymin")]
    public void PreserveAspectRatio_RejectsNonKeywordAlign(string value)
    {
        var document = SvgDocument.FromSvg<SvgDocument>($"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 10 10\" preserveAspectRatio=\"{value}\"/>");

        Assert.Equal(SvgPreserveAspectRatio.xMidYMid, document.AspectRatio.Align);
    }

    [Fact]
    public void PreserveAspectRatio_AcceptsKeywords()
    {
        var document = SvgDocument.FromSvg<SvgDocument>("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 10 10\" preserveAspectRatio=\"xMinYMax slice\"/>");

        Assert.Equal(SvgPreserveAspectRatio.xMinYMax, document.AspectRatio.Align);
        Assert.True(document.AspectRatio.Slice);
    }

    [Fact]
    public void GradientWithoutStops_PaintsNoneEvenWithAFallbackColour()
    {
        var center = RenderCenter(
            "<linearGradient id=\"g\"/><rect width=\"40\" height=\"40\" fill=\"url(#g) red\"/>");

        Assert.Equal(0, center.Alpha);
    }

    [Fact]
    public void GradientInheritingStops_IsPainted()
    {
        var center = RenderCenter(
            "<linearGradient id=\"a\"><stop offset=\"0\" stop-color=\"blue\"/><stop offset=\"1\" stop-color=\"blue\"/></linearGradient>" +
            "<linearGradient id=\"g\" xlink:href=\"#a\"/><rect width=\"40\" height=\"40\" fill=\"url(#g) red\"/>");

        Assert.Equal(255, center.Blue);
        Assert.Equal(0, center.Red);
    }

    [Fact]
    public void NegativeRectRadius_BehavesAsAuto()
    {
        Assert.Equal(RenderRect("rx=\"10\" ry=\"10\""), RenderRect("rx=\"-5\" ry=\"10\""));
        Assert.NotEqual(RenderRect("rx=\"5\" ry=\"10\""), RenderRect("rx=\"-5\" ry=\"10\""));
    }

    [Fact]
    public void NegativeEllipseRadius_BehavesAsAuto()
    {
        Assert.Equal(RenderEllipse("rx=\"15\" ry=\"15\""), RenderEllipse("rx=\"-5\" ry=\"15\""));
        Assert.Equal(RenderEllipse("rx=\"0\" ry=\"0\""), RenderEllipse("rx=\"-5\" ry=\"-15\""));
    }

    [Theory]
    [InlineData("rx=\"0\" ry=\"5\"")]
    [InlineData("rx=\"5\" ry=\"0\"")]
    public void ExplicitZeroRectRadius_GivesSquareCorners(string radii)
    {
        // SVG 1.1 9.2: a zero rx or ry disables rounding (#596).
        Assert.Equal(RenderRect(""), RenderRect(radii));
    }

    [Fact]
    public void ClipPathRect_ResolvesRadiiLikeTheRenderedRect()
    {
        // Clip paths share the rendered outline: explicit zero, negative and auto radii agree (#596).
        static byte[] Clipped(string radii) => Render(
            $"<clipPath id=\"c\"><rect x=\"2\" y=\"2\" width=\"36\" height=\"36\" {radii}/></clipPath>" +
            "<rect width=\"40\" height=\"40\" fill=\"black\" clip-path=\"url(#c)\"/>").Bytes;

        Assert.Equal(RenderRect("rx=\"0\" ry=\"5\""), Clipped("rx=\"0\" ry=\"5\""));
        Assert.Equal(RenderRect("rx=\"-5\" ry=\"10\""), Clipped("rx=\"-5\" ry=\"10\""));
        Assert.Equal(RenderRect("ry=\"8\""), Clipped("ry=\"8\""));
    }

    private static byte[] RenderRect(string radii)
        => Render($"<rect x=\"2\" y=\"2\" width=\"36\" height=\"36\" {radii} fill=\"black\"/>").Bytes;

    private static byte[] RenderEllipse(string radii)
        => Render($"<ellipse cx=\"20\" cy=\"20\" {radii} fill=\"black\"/>").Bytes;

    private static SkiaColor RenderCenter(string content)
    {
        using var bitmap = Render(content);
        return bitmap.GetPixel(20, 20);
    }

    private static SkiaBitmap Render(string content)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"40\" height=\"40\">{content}</svg>");
        var bitmap = new SkiaBitmap(40, 40);
        using var canvas = new SkiaCanvas(bitmap);
        canvas.Clear(SkiaColors.Transparent);
        canvas.DrawPicture(svg.Picture!);
        return bitmap;
    }
}

// SVG 1.1 14.4 (masking.Masking#3): a mask region with zero or negative size masks the element out.
public class MaskRegionSizeTests
{
    [Theory]
    [InlineData("0", "1", 0)]
    [InlineData("-1", "1", 0)]
    [InlineData("1", "1", 255)]
    public void MaskWithEmptyRegion_HidesTheElement(string width, string height, int expectedAlpha)
    {
        using var svg = new SKSvg();
        svg.FromSvg(
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"40\">" +
            $"<mask id=\"m\" x=\"0\" y=\"0\" width=\"{width}\" height=\"{height}\"><rect width=\"40\" height=\"40\" fill=\"white\"/></mask>" +
            "<rect width=\"40\" height=\"40\" fill=\"red\" mask=\"url(#m)\"/></svg>");

        using var bitmap = new SkiaSharp.SKBitmap(40, 40);
        using (var canvas = new SkiaSharp.SKCanvas(bitmap))
        {
            canvas.Clear(SkiaSharp.SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        Assert.Equal(expectedAlpha, bitmap.GetPixel(20, 20).Alpha);
    }
}

// SVG 1.1 10.11 (text.SpacingProperties#1): kerning="auto" keeps auto-kerning, a <length> disables it.
public class SvgKerningPropertyTests
{
    [Theory]
    [InlineData("kerning=\"0\"", "none")]
    [InlineData("kerning=\"10%\"", "none")]
    [InlineData("kerning=\"2px\"", "none")]
    [InlineData("kerning=\"auto\"", null)]
    [InlineData("", null)]
    [InlineData("kerning=\"bogus\"", null)]
    [InlineData("kerning=\"0\" style=\"font-kerning:normal\"", "normal")]
    public void KerningProperty_ControlsTheKernFeature(string attributes, string? expected)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"40\"><text id=\"t\" x=\"5\" y=\"30\" {attributes}>AVA</text></svg>");

        var text = System.Linq.Enumerable.First(ShimSkiaSharp.Editing.SKPictureEditingExtensions.FindCommands<ShimSkiaSharp.DrawTextCanvasCommand>(svg.Model!));

        Assert.Equal(expected, text.Paint!.FontKerning);
    }

    [Fact]
    public void KerningProperty_IsInherited()
    {
        using var svg = new SKSvg();
        svg.FromSvg("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"40\" kerning=\"0\"><g><text x=\"5\" y=\"30\">AVA</text></g></svg>");

        var text = System.Linq.Enumerable.First(ShimSkiaSharp.Editing.SKPictureEditingExtensions.FindCommands<ShimSkiaSharp.DrawTextCanvasCommand>(svg.Model!));

        Assert.Equal("none", text.Paint!.FontKerning);
    }
}

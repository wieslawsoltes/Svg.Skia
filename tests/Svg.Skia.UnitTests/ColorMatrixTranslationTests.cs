using Xunit;
using SkiaBitmap = SkiaSharp.SKBitmap;
using SkiaCanvas = SkiaSharp.SKCanvas;
using SkiaColor = SkiaSharp.SKColor;
using SkiaColors = SkiaSharp.SKColors;

namespace Svg.Skia.UnitTests;

// SVG 1.1 coords.ViewBoxAttribute#1/#2, coords.PreserveAspectRatioAttribute#4,
// pservers.GradientStops#1, shapes.RectElement#1 and shapes.EllipseElement#1. Mirrored by the Lean
// modules under formal/SvgSkiaLean/Src/SvgCustom/DataTypes and formal/SvgSkiaLean/Src/SvgModel.
// SVG 1.1 §15.10 feColorMatrix: the matrix applies to colour values in [0, 1], so the translation
// column is a normalised offset (0.5 adds half the channel range, not 0.5 * 255).
public class ColorMatrixTranslationTests
{
    [Fact]
    public void FractionalOffset_AddsHalfChannelRange()
    {
        var color = Center("<filter id=\"f\" x=\"0\" y=\"0\" width=\"1\" height=\"1\" color-interpolation-filters=\"sRGB\"><feColorMatrix type=\"matrix\" values=\"1 0 0 0 0.5  0 1 0 0 0  0 0 1 0 0  0 0 0 1 0\"/></filter><rect width=\"40\" height=\"40\" fill=\"black\" filter=\"url(#f)\"/>");
        Assert.InRange(color.Red, (byte)126, (byte)130);
        Assert.Equal(0, color.Green);
    }

    [Fact]
    public void FeColorMatrixOffset_MatchesCssContrastIntercept()
    {
        var fe = Center("<filter id=\"f\" x=\"0\" y=\"0\" width=\"1\" height=\"1\" color-interpolation-filters=\"sRGB\"><feColorMatrix type=\"matrix\" values=\"0 0 0 0 0.5  0 0 0 0 0.5  0 0 0 0 0.5  0 0 0 1 0\"/></filter><rect width=\"40\" height=\"40\" fill=\"black\" filter=\"url(#f)\"/>");
        var css = Center("<rect width=\"40\" height=\"40\" fill=\"black\" style=\"filter: contrast(0)\"/>");
        Assert.Equal(css, fe);
    }

    private static SkiaColor Center(string content)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"40\">{content}</svg>");
        using var bitmap = new SkiaBitmap(40, 40);
        using var canvas = new SkiaCanvas(bitmap);
        canvas.Clear(SkiaColors.Transparent);
        canvas.DrawPicture(svg.Picture!);
        return bitmap.GetPixel(20, 20);
    }
}

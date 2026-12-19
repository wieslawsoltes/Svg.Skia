using Xunit;
using SkiaBitmap = SkiaSharp.SKBitmap;
using SkiaCanvas = SkiaSharp.SKCanvas;
using SkiaColor = SkiaSharp.SKColor;
using SkiaColors = SkiaSharp.SKColors;

namespace Svg.Skia.UnitTests;

// SVG 1.1 coords.ViewBoxAttribute#1/#2, coords.PreserveAspectRatioAttribute#4,
// pservers.GradientStops#1, shapes.RectElement#1 and shapes.EllipseElement#1. Mirrored by the Lean
// modules under formal/SvgSkiaLean/Src/SvgCustom/DataTypes and formal/SvgSkiaLean/Src/SvgModel.
// SVG 1.1 §15.7.2: an omitted `in` on the first filter primitive means SourceGraphic; this also
// applies to the feMergeNode children of a first-primitive feMerge (Chrome renders the source).
public class FeMergeDefaultInputTests
{
    [Fact]
    public void FirstPrimitiveMergeNodeWithoutIn_UsesSourceGraphic()
    {
        var color = Center("<filter id=\"f\" x=\"0\" y=\"0\" width=\"1\" height=\"1\"><feMerge><feMergeNode/></feMerge></filter><rect width=\"40\" height=\"40\" fill=\"blue\" filter=\"url(#f)\"/>");
        Assert.Equal(new SkiaColor(0, 0, 255, 255), color);
    }

    [Fact]
    public void LaterMergeNodeWithoutIn_UsesPreviousResult()
    {
        var color = Center("<filter id=\"f\" x=\"0\" y=\"0\" width=\"1\" height=\"1\"><feFlood flood-color=\"lime\"/><feMerge><feMergeNode/></feMerge></filter><rect width=\"40\" height=\"40\" fill=\"blue\" filter=\"url(#f)\"/>");
        Assert.Equal(new SkiaColor(0, 255, 0, 255), color);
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

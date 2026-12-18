using Xunit;
using SkiaBitmap = SkiaSharp.SKBitmap;
using SkiaCanvas = SkiaSharp.SKCanvas;
using SkiaColor = SkiaSharp.SKColor;
using SkiaColors = SkiaSharp.SKColors;

namespace Svg.Skia.UnitTests;

// SVG 1.1 coords.ViewBoxAttribute#1/#2, coords.PreserveAspectRatioAttribute#4,
// pservers.GradientStops#1, shapes.RectElement#1 and shapes.EllipseElement#1. Mirrored by the Lean
// modules under formal/SvgSkiaLean/Src/SvgCustom/DataTypes and formal/SvgSkiaLean/Src/SvgModel.
// CSS Values 3 <angle>: grad, rad, deg and turn are all valid. The computed-style validator used
// to test "rad" before "grad", so "200grad" was read as "200g" and the declaration was dropped.
public class CssAngleUnitTests
{
    [Theory]
    [InlineData("200grad")]
    [InlineData("3.14159265rad")]
    [InlineData("0.5turn")]
    public void HueRotateAngleUnits_MatchDegrees(string angle)
    {
        var expected = Center("180deg");
        var actual = Center(angle);
        Assert.InRange(System.Math.Abs(actual.Red - expected.Red), 0, 2);
        Assert.InRange(System.Math.Abs(actual.Green - expected.Green), 0, 2);
        Assert.InRange(System.Math.Abs(actual.Blue - expected.Blue), 0, 2);
        Assert.NotEqual(Center("0deg"), actual);
    }

    private static SkiaColor Center(string angle)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"40\"><rect width=\"40\" height=\"40\" fill=\"#c03020\" style=\"filter: hue-rotate({angle})\"/></svg>");
        using var bitmap = new SkiaBitmap(40, 40);
        using var canvas = new SkiaCanvas(bitmap);
        canvas.Clear(SkiaColors.Transparent);
        canvas.DrawPicture(svg.Picture!);
        return bitmap.GetPixel(20, 20);
    }
}

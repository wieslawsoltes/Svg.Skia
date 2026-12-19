using Xunit;
using SkiaBitmap = SkiaSharp.SKBitmap;
using SkiaCanvas = SkiaSharp.SKCanvas;
using SkiaColor = SkiaSharp.SKColor;
using SkiaColors = SkiaSharp.SKColors;

namespace Svg.Skia.UnitTests;

// SVG 1.1 coords.ViewBoxAttribute#1/#2, coords.PreserveAspectRatioAttribute#4,
// pservers.GradientStops#1, shapes.RectElement#1 and shapes.EllipseElement#1. Mirrored by the Lean
// modules under formal/SvgSkiaLean/Src/SvgCustom/DataTypes and formal/SvgSkiaLean/Src/SvgModel.
// SVG 1.1 §10.5: glyphs whose fill and stroke are both none still take part in layout, so a later
// visible run starts after them (as Chrome renders it). The fallback text paths used to skip the
// invisible run without advancing the current text position.
public class InvisibleTextAdvanceTests
{
    private const string Font = "font-family=\"DejaVu Sans\" font-size=\"30\"";

    [Theory]
    [InlineData("")]
    [InlineData(" rotate=\"0\"")]
    [InlineData(" letter-spacing=\"1\"")]
    public void InvisibleLeadingRun_AdvancesFollowingVisibleRun(string extraAttributes)
    {
        var visibleOnly = LeftmostInk($"<text x=\"10\" y=\"40\" {Font}{extraAttributes} fill=\"black\">ab<tspan fill=\"black\">cd</tspan></text>");
        var invisibleLead = LeftmostInk($"<text x=\"10\" y=\"40\" {Font}{extraAttributes} fill=\"none\">ab<tspan fill=\"black\">cd</tspan></text>");

        Assert.True(invisibleLead > visibleOnly + 20, $"visible run starts at {invisibleLead}, expected after the invisible 'ab' (text starts at {visibleOnly})");
    }

    [Fact]
    public void InvisibleLeadingRun_WithSpacingAndDecoration_AdvancesFollowingVisibleRun()
    {
        var invisibleLead = LeftmostInk($"<text x=\"10\" y=\"40\" {Font} fill=\"none\" letter-spacing=\"1\">ab<tspan fill=\"black\" text-decoration=\"underline\">cd</tspan></text>");

        Assert.True(invisibleLead > 40, $"visible run starts at {invisibleLead}");
    }

    private static int LeftmostInk(string content)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"60\">{content}</svg>");
        using var bitmap = new SkiaBitmap(200, 60);
        using var canvas = new SkiaCanvas(bitmap);
        canvas.Clear(SkiaColors.White);
        canvas.DrawPicture(svg.Picture!);
        for (var x = 0; x < 200; x++)
        {
            for (var y = 0; y < 60; y++)
            {
                if (bitmap.GetPixel(x, y).Red < 128)
                {
                    return x;
                }
            }
        }

        return -1;
    }
}

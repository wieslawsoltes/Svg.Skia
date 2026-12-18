using System;
using System.IO;
using Xunit;
using SkiaBitmap = SkiaSharp.SKBitmap;
using SkiaCanvas = SkiaSharp.SKCanvas;
using SkiaColor = SkiaSharp.SKColor;
using SkiaColors = SkiaSharp.SKColors;

namespace Svg.Skia.UnitTests;

// Chrome-verified SVG 1.1 behaviours (fixtures served over HTTP):
// painting.StrokeProperties#1 (#650) and coords.PreserveAspectRatioAttribute#2 (#628).
// Mirrored by formal/SvgSkiaLean/Src/SvgSkia/SkiaModelRoundRectStart.lean and
// formal/SvgSkiaLean/Src/SvgSceneGraph/SvgSceneImageAspectDefer.lean.
public class SpecBatch3Tests
{
    private static SkiaBitmap Render(SKSvg svg, int width, int height)
    {
        var bitmap = new SkiaBitmap(width, height);
        using var canvas = new SkiaCanvas(bitmap);
        canvas.Clear(SkiaColors.Transparent);
        canvas.DrawPicture(svg.Picture!);
        return bitmap;
    }

    private static bool Inked(SkiaColor c) => c.Alpha > 128;

    // SVG 1.1 §9.2: a rounded rect's outline starts at (x + rx, y) and runs clockwise, so a single
    // short dash lies on the top edge right of the top-left corner (Chrome: x 50-69, y 17-22).
    [Fact]
    public void RoundedRectDash_StartsAtTopEdgeAfterCorner()
    {
        using var svg = new SKSvg();
        svg.FromSvg("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"120\"><rect x=\"20\" y=\"20\" width=\"160\" height=\"80\" rx=\"30\" fill=\"none\" stroke=\"black\" stroke-width=\"6\" stroke-dasharray=\"20 1000\"/></svg>");
        using var bitmap = Render(svg, 200, 120);

        Assert.True(Inked(bitmap.GetPixel(55, 20)), "dash should start on the top edge at x + rx");
        Assert.True(Inked(bitmap.GetPixel(66, 20)));
        Assert.False(Inked(bitmap.GetPixel(75, 20)), "the dash is 20 units long");
        Assert.False(Inked(bitmap.GetPixel(20, 60)), "the left edge carries no dash");
    }

    [Theory]
    // image PAR, referenced root PAR, expected ink at the left edge (Chrome)
    [InlineData("defer none", "xMidYMid meet", false)]
    [InlineData("none", "xMidYMid meet", true)]
    [InlineData("defer xMidYMid meet", "none", true)]
    [InlineData("xMidYMid meet", "none", true)]
    public void ImageDefer_UsesReferencedSvgAspectRatio(string imageAspectRatio, string innerAspectRatio, bool leftEdgeInked)
    {
        var directory = Directory.CreateTempSubdirectory("svgskia-defer-").FullName;
        try
        {
            File.WriteAllText(Path.Combine(directory, "inner.svg"),
                $"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 10 20\" preserveAspectRatio=\"{innerAspectRatio}\"><rect width=\"10\" height=\"20\" fill=\"blue\"/></svg>");
            var outer = Path.Combine(directory, "outer.svg");
            File.WriteAllText(outer,
                $"<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"200\" height=\"100\"><image xlink:href=\"inner.svg\" width=\"200\" height=\"100\" preserveAspectRatio=\"{imageAspectRatio}\"/></svg>");

            using var svg = new SKSvg();
            svg.Load(outer);
            using var bitmap = Render(svg, 200, 100);

            Assert.Equal(leftEdgeInked, Inked(bitmap.GetPixel(10, 50)));
            Assert.True(Inked(bitmap.GetPixel(100, 50)));
        }
        finally
        {
            Directory.Delete(directory, recursive: true);
        }
    }
}

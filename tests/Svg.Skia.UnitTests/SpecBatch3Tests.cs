using System;
using System.IO;
using Xunit;
using SkiaBitmap = SkiaSharp.SKBitmap;
using SkiaCanvas = SkiaSharp.SKCanvas;
using SkiaColor = SkiaSharp.SKColor;
using SkiaColors = SkiaSharp.SKColors;

namespace Svg.Skia.UnitTests;

// Chrome-verified SVG 1.1 behaviours (fixtures served over HTTP):
// painting.StrokeProperties#1 (#650) and coords.PreserveAspectRatioAttribute#2 (#628); and
// text.WhiteSpace#2 for SVG fonts (#654; Chrome has no SVG fonts to compare with); image-rendering
// pixelated/crisp-edges.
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

    // SVG 1.1 §10.15: a whitespace glyph is displayed as blank space even when the font's glyph has
    // an outline, and it keeps its advance.
    [Fact]
    public void SvgFontWhitespaceGlyph_IsBlankButAdvances()
    {
        using var svg = new SKSvg();
        svg.FromSvg("""
            <svg xmlns="http://www.w3.org/2000/svg" width="200" height="100">
              <defs>
                <font horiz-adv-x="40">
                  <font-face font-family="Boxy" units-per-em="40" ascent="40" descent="0"/>
                  <missing-glyph horiz-adv-x="40" d="M0 0h40v40h-40z"/>
                  <glyph unicode="a" horiz-adv-x="40" d="M5 0h30v30h-30z"/>
                  <glyph unicode=" " horiz-adv-x="40" d="M0 0h40v40h-40z"/>
                </font>
              </defs>
              <text x="10" y="60" font-family="Boxy" font-size="40" fill="black">a a</text>
            </svg>
            """);
        using var bitmap = Render(svg, 200, 100);

        Assert.True(Inked(bitmap.GetPixel(30, 45)), "first 'a'");
        Assert.False(Inked(bitmap.GetPixel(70, 45)), "the space glyph's outline is not drawn");
        Assert.True(Inked(bitmap.GetPixel(110, 45)), "second 'a' keeps the space's advance");
    }

    // CSS Images 3 / SVG 2 image-rendering (Chrome-verified): pixelated and crisp-edges scale raster
    // images with nearest-neighbour sampling, whether set as an attribute, as CSS or inherited;
    // auto and the SVG 1.1 optimizeSpeed keyword stay smooth (Chrome renders them identically).
    private const string CheckerPng = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFUlEQVR4nAXBAQEAAACAEP9PF4JQDBvyA/3bepXKAAAAAElFTkSuQmCC";

    [Theory]
    [InlineData("image-rendering=\"pixelated\"", "", true)]
    [InlineData("image-rendering=\"crisp-edges\"", "", true)]
    [InlineData("style=\"image-rendering:pixelated\"", "", true)]
    [InlineData("", "image-rendering=\"pixelated\"", true)]
    [InlineData("image-rendering=\"optimizeSpeed\"", "", false)]
    [InlineData("", "", false)]
    public void ImageRendering_PixelatedUsesNearestNeighbour(string imageAttribute, string groupAttribute, bool nearest)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"200\" height=\"200\"><g {groupAttribute}><image xlink:href=\"{CheckerPng}\" width=\"200\" height=\"200\" preserveAspectRatio=\"none\" {imageAttribute}/></g></svg>");
        using var bitmap = Render(svg, 200, 200);

        // Just left of the cell boundary at x = 100: pure red with nearest-neighbour, a red/blue mix when smoothed.
        var pixel = bitmap.GetPixel(98, 50);
        Assert.Equal(nearest, pixel.Red == 255 && pixel.Blue == 0);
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

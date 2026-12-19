using System.Linq;
using ShimSkiaSharp;
using ShimSkiaSharp.Editing;
using Xunit;
using SkiaBitmap = SkiaSharp.SKBitmap;
using SkiaCanvas = SkiaSharp.SKCanvas;
using SkiaColors = SkiaSharp.SKColors;

namespace Svg.Skia.UnitTests;

// SVG 1.1 error processing for property and filter-primitive values that the specification
// declares to be errors. Mirrored by the Lean models in
// formal/SvgSkiaLean/Src/SvgSceneGraph/SvgSceneStrokeMiterLimit.lean and
// formal/SvgSkiaLean/Src/SvgSceneGraph/SvgSceneConvolveMatrixValidation.lean.
public class SpecErrorProcessingTests
{
    [Theory]
    [InlineData("<g stroke-miterlimit=\"2\"><path id=\"target\" stroke-miterlimit=\"0.5\" d=\"M10 10 L50 50 L90 10\"/></g>", 2f)]
    [InlineData("<path id=\"target\" stroke-miterlimit=\"0.5\" d=\"M10 10 L50 50 L90 10\"/>", 4f)]
    [InlineData("<path id=\"target\" stroke-miterlimit=\"1\" d=\"M10 10 L50 50 L90 10\"/>", 1f)]
    [InlineData("<g stroke-miterlimit=\"7\"><path id=\"target\" d=\"M10 10 L50 50 L90 10\"/></g>", 7f)]
    public void StrokeMiterLimitBelowOne_IsIgnoredInFavourOfTheInheritedValue(string content, float expected)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\" fill=\"none\" stroke=\"black\" stroke-width=\"4\">{content}</svg>");

        var stroke = svg.Model!
            .FindCommandsBySourceElementId<DrawPathCanvasCommand>("target")
            .Single(static command => command.Paint?.Style == SKPaintStyle.Stroke);

        Assert.Equal(expected, stroke.Paint!.StrokeMiter);
    }

    [Theory]
    [InlineData("3", true)]
    [InlineData("-1", true)]
    [InlineData("2", false)]
    [InlineData("0", false)]
    public void ConvolveMatrixTargetOutsideTheKernel_PutsThePrimitiveInError(string targetX, bool inError)
    {
        using var svg = new SKSvg();
        svg.FromSvg(
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\">" +
            "<filter id=\"f\"><feConvolveMatrix order=\"3\" kernelMatrix=\"0 0 0 0 1 0 0 0 0\" targetX=\"" + targetX + "\"/></filter>" +
            "<rect x=\"20\" y=\"20\" width=\"60\" height=\"60\" fill=\"red\" filter=\"url(#f)\"/></svg>");

        using var bitmap = new SkiaBitmap(100, 100);
        using (var canvas = new SkiaCanvas(bitmap))
        {
            canvas.Clear(SkiaColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        var center = bitmap.GetPixel(50, 50);
        if (inError)
        {
            Assert.Equal(0, center.Alpha);
        }
        else
        {
            Assert.True(center.Alpha > 0, $"Expected the filtered rect to render for targetX={targetX}.");
        }
    }
}

// SVG 1.1 10.7.3 (text.GlyphOrientation#4): glyph-orientation-vertical angles are rounded to the
// closest of 0, 90, 180 and 270 degrees.
public class GlyphOrientationRoundingTests
{
    [Theory]
    [InlineData("80", "90")]
    [InlineData("100deg", "90")]
    [InlineData("10", "0")]
    [InlineData("350", "0")]
    [InlineData("200grad", "180")]
    public void GlyphOrientationVertical_RoundsToThePermittedAngle(string specified, string permitted)
    {
        Assert.Equal(RenderVerticalText(permitted), RenderVerticalText(specified));
    }

    [Fact]
    public void GlyphOrientationVertical_DistinctPermittedAnglesDiffer()
    {
        Assert.NotEqual(RenderVerticalText("0"), RenderVerticalText("90"));
    }

    private static byte[] RenderVerticalText(string orientation)
    {
        using var svg = new SKSvg();
        svg.FromSvg(
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"60\" height=\"120\">" +
            "<text x=\"30\" y=\"10\" writing-mode=\"tb\" font-size=\"20\" glyph-orientation-vertical=\"" + orientation + "\">AB</text></svg>");

        using var bitmap = new SkiaBitmap(60, 120);
        using (var canvas = new SkiaCanvas(bitmap))
        {
            canvas.Clear(SkiaColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        return bitmap.Bytes;
    }
}

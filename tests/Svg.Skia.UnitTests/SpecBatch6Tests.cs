using System;
using SkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests;

// animate.ValueAttributes#10-#12, animate.SetElement#1, animate.AnimateMotionElement#4 (#621):
// an animation with an illegal value is in error. Chrome (checked over HTTP) ignores such an
// animation entirely, so the base value shows; Svg.Skia now does the same.
// Mirrored by formal/SvgSkiaLean/Src/SvgAnimation/SvgAnimationValueLegality.lean.
public class SpecBatch6Tests
{
    private static int WidthAt(string animation, double seconds, string baseAttributes = "width=\"5\"")
    {
        using var svg = new SKSvg();
        svg.FromSvg($"""
            <svg xmlns="http://www.w3.org/2000/svg" width="200" height="20">
              <defs><linearGradient id="g"><stop offset="0" stop-color="black"/></linearGradient></defs>
              <rect id="r" height="20" fill="black" {baseAttributes}>{animation}</rect>
            </svg>
            """);
        svg.SetAnimationTime(TimeSpan.FromSeconds(seconds));
        using var bitmap = new SKBitmap(200, 20);
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        var first = -1;
        var last = -1;
        for (var x = 0; x < bitmap.Width; x++)
        {
            if (bitmap.GetPixel(x, 10).Alpha > 128)
            {
                first = first < 0 ? x : first;
                last = x;
            }
        }

        return first < 0 ? 0 : last + 1;
    }

    [Theory]
    [InlineData("<animate attributeName=\"width\" values=\"10;foo;100\" dur=\"10s\" fill=\"freeze\"/>")]
    [InlineData("<animate attributeName=\"width\" to=\"foo\" dur=\"10s\" fill=\"freeze\"/>")]
    [InlineData("<animate attributeName=\"width\" from=\"foo\" to=\"100\" dur=\"10s\" fill=\"freeze\"/>")]
    [InlineData("<animate attributeName=\"width\" by=\"foo\" dur=\"10s\" fill=\"freeze\"/>")]
    [InlineData("<set attributeName=\"width\" to=\"foo\" dur=\"10s\" fill=\"freeze\"/>")]
    public void IllegalValue_DisablesAnimation(string animation)
    {
        Assert.InRange(WidthAt(animation, 5), 4, 6);
        Assert.InRange(WidthAt(animation, 9), 4, 6);
    }

    [Theory]
    [InlineData("<animate attributeName=\"width\" values=\"10;55;100\" dur=\"10s\" fill=\"freeze\"/>", 55)]
    [InlineData("<animate attributeName=\"width\" values=\"10;50%;100\" dur=\"10s\" fill=\"freeze\"/>", 100)]
    [InlineData("<set attributeName=\"width\" to=\"80\" dur=\"10s\" fill=\"freeze\"/>", 80)]
    [InlineData("<animate attributeName=\"width\" by=\"50\" dur=\"10s\" fill=\"freeze\"/>", 30)]
    public void LegalValues_StillAnimate(string animation, int expectedWidth)
    {
        Assert.InRange(WidthAt(animation, 5), expectedWidth - 1, expectedWidth + 1);
    }

    [Theory]
    [InlineData("values=\"0,0;foo;100,0\"")]
    [InlineData("values=\"0,0;50,0;100\"")]
    [InlineData("from=\"foo\" to=\"100,0\"")]
    [InlineData("to=\"100\"")]
    public void MalformedMotionValues_DisableAnimateMotion(string values)
    {
        var animation = $"<animateMotion {values} dur=\"10s\" fill=\"freeze\"/>";
        Assert.Equal(WidthAt("", 5, "width=\"5\""), WidthAt(animation, 5));
    }

    [Fact]
    public void WellFormedMotionValues_Animate()
    {
        // translated 50 to the right at the halfway point: inked up to x = 55
        Assert.InRange(WidthAt("<animateMotion values=\"0,0;50,0;100,0\" dur=\"10s\" fill=\"freeze\"/>", 5), 54, 56);
    }

    private static SKColor FillAt(string animation, double seconds)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"""
            <svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" color="lime">
              <defs><linearGradient id="g"><stop offset="0" stop-color="yellow"/></linearGradient></defs>
              <rect width="20" height="20" fill="red" visibility="visible">{animation}</rect>
            </svg>
            """);
        svg.SetAnimationTime(TimeSpan.FromSeconds(seconds));
        using var bitmap = new SKBitmap(20, 20);
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        return bitmap.GetPixel(10, 10);
    }

    [Fact]
    public void IllegalPaintValue_DisablesColourAnimation()
    {
        Assert.Equal(SKColors.Red, FillAt("<animate attributeName=\"fill\" values=\"blue;foo;green\" dur=\"10s\" fill=\"freeze\"/>", 5));
        Assert.Equal(SKColors.Red, FillAt("<set attributeName=\"fill\" to=\"foo\" dur=\"10s\"/>", 5));
    }

    [Theory]
    [InlineData("<set attributeName=\"fill\" to=\"blue\" dur=\"10s\"/>", "ff0000ff")]
    [InlineData("<set attributeName=\"fill\" to=\"url(#g)\" dur=\"10s\"/>", "ffffff00")]
    [InlineData("<set attributeName=\"fill\" to=\"currentColor\" dur=\"10s\"/>", "ff00ff00")]
    [InlineData("<set attributeName=\"fill\" to=\"none\" dur=\"10s\"/>", "00000000")]
    [InlineData("<set attributeName=\"visibility\" to=\"hidden\" dur=\"10s\"/>", "00000000")]
    public void LegalPaintAndKeywordValues_StillApply(string animation, string expected)
    {
        Assert.Equal(expected, FillAt(animation, 5).ToString().TrimStart('#'));
    }

    private static float PathWidthAt(string values)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"""
            <svg xmlns="http://www.w3.org/2000/svg" width="200" height="20">
              <path id="p" d="M0 0 L10 0 L10 20 Z"><animate attributeName="d" values="{values}" dur="10s" fill="freeze"/></path>
            </svg>
            """);
        svg.SetAnimationTime(TimeSpan.FromSeconds(5));
        using var bitmap = new SKBitmap(200, 20);
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        var last = 0;
        for (var x = 0; x < bitmap.Width; x++)
        {
            if (bitmap.GetPixel(x, 18).Alpha > 128)
            {
                last = x + 1;
            }
        }

        return last;
    }

    // Chrome: invalid path data, or data not starting with a moveto, disables the animation; the
    // legal pair interpolates (width 55 at the halfway point).
    [Theory]
    [InlineData("M0 0 L10 0 L10 20 Z;foo;M0 0 L100 0 L100 20 Z", false)]
    [InlineData("M0 0 L10 0 L10 20 Z;L0 0 L100 0 L100 20 Z", false)]
    [InlineData("M0 0 L10 0 L10 20 Z;M0 0 L100 0 L100 20 Z", true)]
    public void PathDataValues_MustBeLegal(string values, bool animates)
    {
        var width = PathWidthAt(values);
        if (animates)
        {
            Assert.InRange(width, 50, 60);
        }
        else
        {
            Assert.InRange(width, 9, 11);
        }
    }

    [Fact]
    public void IllegalKeywordValue_DisablesSet()
    {
        Assert.Equal(SKColors.Red, FillAt("<set attributeName=\"visibility\" to=\"sideways\" dur=\"10s\"/>", 5));
    }
}

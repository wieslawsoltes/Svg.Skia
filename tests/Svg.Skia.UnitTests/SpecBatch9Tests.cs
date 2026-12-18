using System;
using SkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests;

// animate.AnimateColorElement#1 / implnote.RangeClamping#1 (#624) and animate.TargetAttributes#2
// (#636), compared with Chrome over HTTP (computed fill at t = 9.99 s).
// Mirrored by formal/SvgSkiaLean/Src/SvgAnimation/Animation/SvgAnimationColourClamping.lean.
public class SpecBatch9Tests
{
    private static SKColor FillAt(string body, double seconds)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"""<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">{body}</svg>""");
        svg.SetAnimationTime(TimeSpan.FromSeconds(seconds));
        using var bitmap = new SKBitmap(100, 100);
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        return bitmap.GetPixel(25, 25);
    }

    // Chrome: a negative colour component in by contributes nothing (rgb(200,100,0) stays).
    [Fact]
    public void NegativeColourContribution_IsClampedAtParse()
    {
        Assert.Equal(new SKColor(200, 100, 0), FillAt("""<rect width="50" height="50" fill="rgb(200,100,0)"><animate attributeName="fill" by="rgb(-150,0,0)" dur="10s" fill="freeze"/></rect>""", 9.99));
    }

    // Chrome: accumulation beyond 255 is clamped once, at presentation: rgb(255,160,0).
    [Fact]
    public void AccumulatedColour_IsClampedAtPresentation()
    {
        Assert.Equal(new SKColor(255, 160, 0), FillAt("""<rect width="50" height="50" fill="black"><animate attributeName="fill" from="rgb(0,0,0)" to="rgb(100,40,0)" dur="1s" repeatCount="4" accumulate="sum" fill="freeze"/></rect>""", 9.99));
    }

    // animate.TargetAttributes#2: Chrome ignores animations of attributes that are not animatable
    // (id, systemLanguage); the rect stays red. (Svg.Skia deliberately keeps animating the style
    // attribute, which Chrome ignores.)
    [Theory]
    [InlineData("""<style>#zz{fill:lime}</style><rect id="r" width="50" height="50" fill="red"><set attributeName="id" to="zz" dur="100s"/></rect>""")]
    [InlineData("""<rect width="50" height="50" fill="red"/><rect width="50" height="50" fill="lime" systemLanguage="xx"><set attributeName="systemLanguage" to="en" dur="100s"/></rect>""")]
    public void NonAnimatableAttributes_AreNotAnimated(string body)
    {
        Assert.Equal(SKColors.Red, FillAt(body, 1));
    }

    // class is animatable: Chrome applies <set attributeName="class">; Svg.Skia keeps doing so.
    [Fact]
    public void ClassAttribute_RemainsAnimatable()
    {
        Assert.Equal(SKColors.Lime, FillAt("""<style>.on{fill:lime}</style><rect width="50" height="50" fill="red"><set attributeName="class" to="on" dur="100s"/></rect>""", 1));
    }

    // SMIL accumulate="sum" (Chrome-verified): each iteration builds on the value at the end of the
    // previous ones, f(t) + i * f(end): from 10 to 50 over three iterations ends at 150, and is
    // 30 + 2 * 50 = 130 half-way through the third iteration, for colours and numbers alike.
    [Theory]
    [InlineData(9.0, 150)]
    [InlineData(2.5, 130)]
    public void ColourAccumulation_BuildsOnEndValue(double seconds, int expectedRed)
    {
        var color = FillAt("""<rect width="50" height="50" fill="black"><animate attributeName="fill" from="rgb(10,0,0)" to="rgb(50,0,0)" dur="1s" repeatCount="3" accumulate="sum" fill="freeze"/></rect>""", seconds);
        Assert.InRange(color.Red, expectedRed - 1, expectedRed + 1);
    }

    private static float RectBoundsAt(string body, double seconds, bool x)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"""<svg xmlns="http://www.w3.org/2000/svg" width="400" height="100">{body}</svg>""");
        svg.SetAnimationTime(TimeSpan.FromSeconds(seconds));
        using var bitmap = new SKBitmap(400, 100);
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        int min = int.MaxValue, max = -1;
        for (var i = 0; i < 400; i++)
        {
            if (bitmap.GetPixel(i, 5).Alpha > 128)
            {
                min = Math.Min(min, i);
                max = Math.Max(max, i);
            }
        }

        return x ? min : max - min + 1;
    }

    // Chrome: translate from 10 to 50 x3 ends at 150; width values 10;30;50 x3 ends at 150;
    // from 10 by 40 x3 ends at 150; by 40 (base 10) x3 ends at 130.
    [Theory]
    [InlineData("""<rect width="10" height="10"><animateTransform attributeName="transform" type="translate" from="10" to="50" dur="1s" repeatCount="3" accumulate="sum" fill="freeze"/></rect>""", true, 150)]
    [InlineData("""<rect width="10" height="10"><animate attributeName="width" values="10;30;50" dur="1s" repeatCount="3" accumulate="sum" fill="freeze"/></rect>""", false, 150)]
    [InlineData("""<rect width="10" height="10"><animate attributeName="width" from="10" by="40" dur="1s" repeatCount="3" accumulate="sum" fill="freeze"/></rect>""", false, 150)]
    [InlineData("""<rect width="10" height="10"><animate attributeName="width" by="40" dur="1s" repeatCount="3" accumulate="sum" fill="freeze"/></rect>""", false, 130)]
    public void Accumulation_MatchesChrome(string body, bool measureX, int expected)
    {
        Assert.InRange(RectBoundsAt(body, 9, measureX), expected - 1, expected + 1);
    }

    // masking.Masking#2 (#648): an image's transfer curve is applied. Chrome shows a grey PNG of
    // 128 tagged gAMA 1.0 (linear) as 188 both as an image and as a mask luminance; an untagged
    // PNG stays 128.
    private const string LinearGrayPng = "iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAAAAACMmsGiAAAABGdBTUEAAYagMeiWXwAAAA5JREFUeJxjaAACBlQCAFAUCAFwJa4/AAAAAElFTkSuQmCC";
    private const string UntaggedGrayPng = "iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAAAAACMmsGiAAAADklEQVR4nGNoAAIGVAIAUBQIAXAlrj8AAAAASUVORK5CYII=";

    [Theory]
    [InlineData(LinearGrayPng, 188)]
    [InlineData(UntaggedGrayPng, 128)]
    public void ImageTransferCurve_IsApplied(string png, int expected)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <image width="100" height="50" preserveAspectRatio="none" href="data:image/png;base64,{png}"/>
              <mask id="m" maskUnits="userSpaceOnUse" x="0" y="50" width="100" height="50">
                <image y="50" width="100" height="50" preserveAspectRatio="none" href="data:image/png;base64,{png}"/>
              </mask>
              <rect y="50" width="100" height="50" fill="lime" mask="url(#m)"/>
            </svg>
            """);
        using var bitmap = new SKBitmap(new SKImageInfo(100, 100, SKColorType.Rgba8888, SKAlphaType.Unpremul));
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        Assert.InRange(bitmap.GetPixel(50, 25).Red, expected - 2, expected + 2);
        Assert.InRange(bitmap.GetPixel(50, 75).Alpha, expected - 2, expected + 2);
    }

    private static (int Min, int Max) InkSpan(string body)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"""<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="300" height="100">{body}</svg>""");
        using var bitmap = new SKBitmap(300, 100);
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        int min = int.MaxValue, max = -1;
        for (var y = 0; y < 100; y++)
        {
            for (var x = 0; x < 300; x++)
            {
                if (bitmap.GetPixel(x, y).Alpha > 128)
                {
                    min = Math.Min(min, x);
                    max = Math.Max(max, x);
                }
            }
        }

        return (min, max);
    }

    private const string BoxFont = """
        <defs><font id="f" horiz-adv-x="40">
          <font-face font-family="Boxy" units-per-em="40" ascent="40" descent="0"/>
          <missing-glyph horiz-adv-x="40" d="M0 0h40v40h-40z"/>
          <glyph id="ga" unicode="a" glyph-name="a" horiz-adv-x="40" d="M0 0h30v30h-30z"/>
          <glyph id="gb" unicode="b" glyph-name="b" horiz-adv-x="40" d="M0 0h30v30h-30z"/>
          <glyph id="gw" unicode="w" glyph-name="w" horiz-adv-x="80" d="M0 0h70v30h-70z"/>
          {0}
        </font></defs>
        """;

    // fonts.KernElements#1: k is required; a kern element without it contributes no rule, so a
    // later matching rule still applies.
    [Fact]
    public void KernWithoutK_IsIgnored()
    {
        var withBadFirst = InkSpan(string.Format(BoxFont, "<hkern u1=\"a\" u2=\"b\"/><hkern u1=\"a\" u2=\"b\" k=\"20\"/>") + "<text x=\"10\" y=\"60\" font-family=\"Boxy\" font-size=\"40\">ab</text>");
        var onlyGood = InkSpan(string.Format(BoxFont, "<hkern u1=\"a\" u2=\"b\" k=\"20\"/>") + "<text x=\"10\" y=\"60\" font-family=\"Boxy\" font-size=\"40\">ab</text>");
        var noKern = InkSpan(string.Format(BoxFont, "") + "<text x=\"10\" y=\"60\" font-family=\"Boxy\" font-size=\"40\">ab</text>");
        Assert.Equal(onlyGood, withBadFirst);
        Assert.True(noKern.Max > onlyGood.Max, "the k=20 rule must still tighten the pair");
    }

    // linking.processingIRI#3: altGlyph must reference a glyph or altGlyphDef; a reference to a
    // glyphRef is invalid and the altGlyph renders its own text instead.
    [Fact]
    public void AltGlyphReferencingGlyphRef_RendersOwnText()
    {
        var defs = string.Format(BoxFont, "") + "<defs><glyphRef id=\"gr\" xlink:href=\"#gw\"/></defs>";
        var toGlyph = InkSpan(defs + "<text x=\"10\" y=\"60\" font-family=\"Boxy\" font-size=\"40\"><altGlyph xlink:href=\"#gw\">a</altGlyph></text>");
        var toGlyphRef = InkSpan(defs + "<text x=\"10\" y=\"60\" font-family=\"Boxy\" font-size=\"40\"><altGlyph xlink:href=\"#gr\">a</altGlyph></text>");
        var plain = InkSpan(defs + "<text x=\"10\" y=\"60\" font-family=\"Boxy\" font-size=\"40\">a</text>");
        Assert.True(toGlyph.Max > plain.Max, "a glyph target is used (wide glyph)");
        Assert.Equal(plain, toGlyphRef);
    }

    private static System.Collections.Generic.List<int> GlyphLeftEdges(string body)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"""<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="100">{body}</svg>""");
        using var bitmap = new SKBitmap(1200, 100);
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        var edges = new System.Collections.Generic.List<int>();
        var inside = false;
        for (var x = 0; x < 1200; x++)
        {
            var ink = false;
            for (var y = 20; y < 80 && !ink; y++)
            {
                ink = bitmap.GetPixel(x, y).Alpha > 128;
            }

            if (ink && !inside)
            {
                edges.Add(x);
            }

            inside = ink;
        }

        return edges;
    }

    // text.TSpanElement#3 (#653): a tspan with its own textLength keeps that advance when its
    // ancestor also has textLength; the ancestor's textLength covers the whole text, and its
    // adjustment goes to the other content only.
    [Theory]
    [InlineData("spacing")]
    [InlineData("spacingAndGlyphs")]
    public void NestedTextLength_DescendantAdvanceIsFixed(string lengthAdjust)
    {
        const string Font = "font-family=\"DejaVu Sans Mono, monospace\" font-size=\"40\"";
        var alone = GlyphLeftEdges($"""<text x="10" y="60" {Font}>II<tspan textLength="300" lengthAdjust="spacing">II</tspan>II</text>""");
        var nested = GlyphLeftEdges($"""<text x="10" y="60" {Font} textLength="900" lengthAdjust="{lengthAdjust}">II<tspan textLength="300" lengthAdjust="spacing">II</tspan>II</text>""");
        var info = $"alone=[{string.Join(",", alone)}] nested=[{string.Join(",", nested)}]";
        Assert.True(alone.Count == 6 && nested.Count == 6, info);
        // the tspan's two glyphs keep the spacing its own textLength gave them
        Assert.True(Math.Abs((nested[3] - nested[2]) - (alone[3] - alone[2])) <= 2, info);
        // the whole text ends within its textLength (x = 10 .. 910)
        Assert.True(nested[5] < 910 && nested[5] > 700, info);
    }
}

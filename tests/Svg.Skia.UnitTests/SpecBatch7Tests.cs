using System;
using SkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests;

// SVG 1.1 sentences where Svg.Skia deliberately follows Chrome (verified over HTTP) instead of the
// SVG 1.1 text; recorded as chrome-aligned in formal/spec_statement_dispositions.json and modelled
// by formal/SvgSkiaLean/Src/ChromeAligned/*.lean.
public class SpecBatch7Tests
{
    private static SKBitmap Render(string svgText, double? seconds = null, int width = 100, int height = 100)
    {
        using var svg = new SKSvg();
        svg.FromSvg(svgText);
        if (seconds is { } s)
        {
            svg.SetAnimationTime(TimeSpan.FromSeconds(s));
        }

        var bitmap = new SKBitmap(width, height);
        using var canvas = new SKCanvas(bitmap);
        canvas.Clear(SKColors.Transparent);
        canvas.DrawPicture(svg.Picture!);
        return bitmap;
    }

    private static string Hash(SKBitmap bitmap)
    {
        var bytes = bitmap.Bytes;
        return Convert.ToBase64String(System.Security.Cryptography.SHA256.HashData(bytes));
    }

    // animate.TargetAttributes#4 (#644): Chrome ignores attributeType; a set of fill with
    // attributeType="XML" still overrides a style="fill:red" declaration.
    [Theory]
    [InlineData("XML")]
    [InlineData("CSS")]
    [InlineData("auto")]
    public void AttributeType_IsIgnored_AnimationOverridesStyle(string attributeType)
    {
        using var bitmap = Render($"""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <rect width="100" height="100" style="fill:red"><set attributeName="fill" attributeType="{attributeType}" to="lime" dur="10s"/></rect>
            </svg>
            """, seconds: 1);
        Assert.Equal(SKColors.Lime, bitmap.GetPixel(50, 50));
    }

    // paths.PathElement#1 (#621): Chrome switches discretely between path data with different
    // command lists (SVG 2) at the half-way point instead of treating it as an error.
    [Theory]
    [InlineData(4, 10)]
    [InlineData(6, 100)]
    public void PathDataWithDifferentCommands_SwitchesDiscretely(double seconds, int expectedRight)
    {
        using var bitmap = Render("""
            <svg xmlns="http://www.w3.org/2000/svg" width="200" height="20">
              <path d="M0 0 L10 0 L10 20 L0 20 Z"><animate attributeName="d" values="M0 0 L10 0 L10 20 L0 20 Z;M0 0 L100 0 Q100 20 100 20 L0 20 Z" dur="10s" fill="freeze"/></path>
            </svg>
            """, seconds, 200, 20);
        var right = 0;
        for (var x = 0; x < bitmap.Width; x++)
        {
            if (bitmap.GetPixel(x, 10).Alpha > 128)
            {
                right = x + 1;
            }
        }

        Assert.InRange(right, expectedRight - 1, expectedRight + 1);
    }

    // styling.StyleElement#1, styling.DefaultStyleSheetLanguage#1 (#638): Chrome ignores
    // contentStyleType; untyped style elements and style attributes are CSS.
    [Fact]
    public void ContentStyleType_IsIgnored_StylesStayCss()
    {
        using var bitmap = Render("""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" contentStyleType="text/foo">
              <style>rect { fill: lime }</style>
              <rect x="10" y="10" width="80" height="80" fill="red" style="stroke:blue;stroke-width:10"/>
            </svg>
            """);
        Assert.Equal(SKColors.Lime, bitmap.GetPixel(50, 50));
        Assert.Equal(SKColors.Blue, bitmap.GetPixel(10, 50));
    }

    // struct.ExternalResourcesRequired#3-#8 (#626): Chrome ignores externalResourcesRequired (no
    // DOM property, load fires); the document renders even when a "required" resource is missing.
    [Fact]
    public void ExternalResourcesRequired_IsIgnored_ContentStillRenders()
    {
        using var bitmap = Render("""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" externalResourcesRequired="true">
              <image href="missing-resource-does-not-exist.png" width="10" height="10" externalResourcesRequired="true"/>
              <rect x="20" width="50" height="50" fill="lime" externalResourcesRequired="true"/>
            </svg>
            """);
        Assert.Equal(SKColors.Lime, bitmap.GetPixel(40, 20));
    }

    // painting.ColorRenderingProperty#1-#4 (#630): Chrome renders identical pixels for every
    // color-rendering value (linearRGB gradient and filter).
    [Fact]
    public void ColorRendering_DoesNotChangePixels()
    {
        static string Doc(string value) => $"""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <defs>
                <linearGradient id="g" color-interpolation="linearRGB"><stop offset="0" stop-color="#103050"/><stop offset="1" stop-color="#f0c020"/></linearGradient>
                <filter id="b" color-interpolation-filters="linearRGB"><feGaussianBlur stdDeviation="3"/></filter>
              </defs>
              <g color-rendering="{value}"><rect width="100" height="50" fill="url(#g)"/><rect y="50" width="100" height="50" fill="#3080c0" filter="url(#b)"/></g>
            </svg>
            """;
        using var auto = Render(Doc("auto"));
        using var speed = Render(Doc("optimizeSpeed"));
        using var quality = Render(Doc("optimizeQuality"));
        Assert.Equal(Hash(auto), Hash(speed));
        Assert.Equal(Hash(auto), Hash(quality));
    }

    // filters.feOffsetElement#2 (#630): image-rendering does not affect filter primitives in Chrome.
    [Fact]
    public void ImageRendering_DoesNotAffectFeOffset()
    {
        static string Doc(string value) => $"""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <filter id="o" x="0" y="0" width="1" height="1"><feOffset dx="10.5" dy="0.5" image-rendering="{value}"/></filter>
              <rect x="10" y="10" width="40" height="40" fill="#08f" filter="url(#o)"/>
            </svg>
            """;
        using var auto = Render(Doc("auto"));
        using var speed = Render(Doc("optimizeSpeed"));
        using var pixelated = Render(Doc("pixelated"));
        Assert.Equal(Hash(auto), Hash(speed));
        Assert.Equal(Hash(auto), Hash(pixelated));
    }

    private static int InkHeight(SKBitmap bitmap)
    {
        int top = -1, bottom = -1;
        for (var y = 0; y < bitmap.Height; y++)
        {
            for (var x = 0; x < bitmap.Width; x++)
            {
                if (bitmap.GetPixel(x, y).Alpha > 128)
                {
                    top = top < 0 ? y : top;
                    bottom = y;
                    break;
                }
            }
        }

        return top < 0 ? 0 : bottom - top + 1;
    }

    private static int TextInkHeight(string styleSheet, string textAttributes) =>
        InkHeight(Render($"""
            <svg xmlns="http://www.w3.org/2000/svg" width="200" height="100">
              <style>{styleSheet}</style>
              <text x="10" y="80" font-size="10" {textAttributes}>H</text>
            </svg>
            """, width: 200, height: 100));

    // types.BasicDataTypes#5, #6: in a style sheet a CSS2 length needs a unit (Chrome drops
    // font-size: 40); zero and SVG-specific properties are fine.
    [Fact]
    public void StyleSheet_UnitlessCss2Length_IsDropped()
    {
        var baseline = TextInkHeight("", "");
        Assert.Equal(baseline, TextInkHeight("text { font-size: 40 }", ""));
        Assert.True(TextInkHeight("text { font-size: 40px }", "") > baseline * 2);
    }

    [Fact]
    public void StyleSheet_UnitlessSvgPropertyLength_IsKept()
    {
        using var bitmap = Render("""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <style>line { stroke-width: 20 }</style>
              <line x1="0" y1="50" x2="100" y2="50" stroke="lime"/>
            </svg>
            """);
        Assert.Equal(SKColors.Lime, bitmap.GetPixel(50, 42));
    }

    // styling.StyleAttribute#2 (#637): Chrome accepts a unitless font-size inside a style
    // attribute of an SVG element; Svg.Skia does too.
    [Fact]
    public void StyleAttribute_UnitlessFontSize_IsAccepted()
    {
        Assert.Equal(TextInkHeight("", "style=\"font-size:40px\""), TextInkHeight("", "style=\"font-size:40\""));
    }

    // styling.CaseSensitivity#3, #4 (#637): Chrome matches keyword values case-insensitively
    // (fill-rule="EVENODD", color-interpolation-filters="SRGB").
    [Fact]
    public void KeywordValues_AreCaseInsensitive()
    {
        static string Ring(string rule) => $"""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <path fill="lime" fill-rule="{rule}" d="M0 0h100v100h-100z M25 25h50v50h-50z"/>
            </svg>
            """;
        using var upper = Render(Ring("EVENODD"));
        Assert.Equal(0, upper.GetPixel(50, 50).Alpha);
        Assert.Equal(SKColors.Lime, upper.GetPixel(10, 10));

        static string Filter(string space) => $"""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <filter id="f" color-interpolation-filters="{space}"><feGaussianBlur stdDeviation="4"/></filter>
              <rect x="20" y="20" width="60" height="60" fill="#3080c0" filter="url(#f)"/>
            </svg>
            """;
        using var exact = Render(Filter("sRGB"));
        using var shouty = Render(Filter("SRGB"));
        using var linear = Render(Filter("linearRGB"));
        using var lower = Render(Filter("linearrgb"));
        Assert.Equal(Hash(exact), Hash(shouty));
        Assert.Equal(Hash(linear), Hash(lower));
        Assert.NotEqual(Hash(exact), Hash(linear));
    }

    private static string TextHash(string attributes) => Hash(Render($"""
        <svg xmlns="http://www.w3.org/2000/svg" width="300" height="80">
          <text x="5" y="50" font-family="DejaVu Sans, sans-serif" font-size="23.7" {attributes}>AVAWAY fi ffl Typography 1/7</text>
        </svg>
        """, width: 300, height: 80));

    // painting.TextRenderingProperty#2: Chrome renders text-rendering="optimizeSpeed" exactly like
    // font-variant-ligatures:none (kerning kept); Svg.Skia does the same.
    [Fact]
    public void TextRenderingOptimizeSpeed_DisablesLigatures()
    {
        Assert.Equal(TextHash("style=\"font-variant-ligatures:none\""), TextHash("text-rendering=\"optimizeSpeed\""));
    }

    // painting.TextRenderingProperty#4 (#630): geometricPrecision and optimizeLegibility render like
    // auto in Chrome; Svg.Skia also renders them identically.
    [Fact]
    public void TextRenderingQualityHints_RenderLikeAuto()
    {
        var auto = TextHash("");
        Assert.Equal(auto, TextHash("text-rendering=\"geometricPrecision\""));
        Assert.Equal(auto, TextHash("text-rendering=\"optimizeLegibility\""));
    }

    // painting.ImageRenderingProperty#6, #7 (#630): Chrome scales images smoothly for optimizeSpeed
    // and optimizeQuality, the same as auto; so does Svg.Skia.
    [Fact]
    public void ImageRenderingSpeedHints_RenderLikeAuto()
    {
        static string Doc(string value) => $"""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <image width="80" height="80" image-rendering="{value}" href="data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFklEQVR4nGP4z8DwnwEIGP4z/GdgAAAkKwP9y6cWtwAAAABJRU5ErkJggg=="/>
            </svg>
            """;
        using var auto = Render(Doc("auto"));
        using var speed = Render(Doc("optimizeSpeed"));
        using var quality = Render(Doc("optimizeQuality"));
        Assert.Equal(Hash(auto), Hash(speed));
        Assert.Equal(Hash(auto), Hash(quality));
    }

    // masking.EstablishingANewClippingPath#1: a use inside clipPath must reference a shape
    // directly; Chrome treats a use of a use as contributing nothing, so the clip is empty.
    [Fact]
    public void ClipPathUseOfUse_ContributesNothing()
    {
        static string Doc(string clipChild) => $"""
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="100" height="100">
              <defs><rect id="r" width="30" height="30"/><use id="u" xlink:href="#r"/>
                <clipPath id="cp">{clipChild}</clipPath></defs>
              <rect width="60" height="60" fill="lime" clip-path="url(#cp)"/>
            </svg>
            """;
        using var indirect = Render(Doc("<use xlink:href=\"#u\"/>"));
        using var direct = Render(Doc("<use xlink:href=\"#r\"/>"));
        Assert.Equal(0, indirect.GetPixel(10, 10).Alpha);
        Assert.Equal(SKColors.Lime, direct.GetPixel(10, 10));
        Assert.Equal(0, direct.GetPixel(45, 45).Alpha);
    }

    private static string DocHash(string body, int width = 100, int height = 100) => Hash(Render($"""
        <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{width}" height="{height}">{body}</svg>
        """, width: width, height: height));

    // filters.feConvolveMatrixElement#2/#8, feDiffuseLightingElement#2/#4,
    // feSpecularLightingElement#2 (#629): Chrome ignores kernelUnitLength (positive, zero or
    // negative) — identical screenshots — and so does Svg.Skia.
    [Theory]
    [InlineData("<feConvolveMatrix order=\"3\" kernelMatrix=\"1 1 1 1 1 1 1 1 1\" {0}/>")]
    [InlineData("<feDiffuseLighting lighting-color=\"lime\" surfaceScale=\"5\" {0}><feDistantLight azimuth=\"45\" elevation=\"30\"/></feDiffuseLighting>")]
    [InlineData("<feSpecularLighting lighting-color=\"lime\" surfaceScale=\"5\" specularExponent=\"2\" {0}><feDistantLight azimuth=\"45\" elevation=\"30\"/></feSpecularLighting>")]
    public void KernelUnitLength_IsIgnored(string primitive)
    {
        string Doc(string kul) => $"<filter id=\"f\" x=\"0\" y=\"0\" width=\"1\" height=\"1\">{string.Format(primitive, kul)}</filter><circle cx=\"30\" cy=\"30\" r=\"25\" fill=\"black\" filter=\"url(#f)\"/>";
        var none = DocHash(Doc(""));
        Assert.Equal(none, DocHash(Doc("kernelUnitLength=\"3\"")));
        Assert.Equal(none, DocHash(Doc("kernelUnitLength=\"-2\"")));
        Assert.Equal(none, DocHash(Doc("kernelUnitLength=\"0\"")));
    }

    // color.ColorProfileElement#1-#3, ColorProfileAlternatives#1, linking.processingIRI#5-#7
    // (#625): Chrome does not apply ICC profiles: a color-profile element, the color-profile
    // property and an @color-profile rule leave the rendering unchanged; so does Svg.Skia.
    [Fact]
    public void ColorProfiles_DoNotChangeRendering()
    {
        var plain = DocHash("<rect width=\"50\" height=\"50\" fill=\"lime\"/>");
        Assert.Equal(plain, DocHash("<color-profile name=\"p\" xlink:href=\"missing.icc\" local=\"x\" rendering-intent=\"perceptual\"/><rect width=\"50\" height=\"50\" fill=\"lime\" color-profile=\"p\"/>"));
        Assert.Equal(plain, DocHash("<rect width=\"50\" height=\"50\" fill=\"lime\" color-profile=\"sRGB\"/>"));
        Assert.Equal(plain, DocHash("<style>@color-profile --p { src: url(missing.icc) }</style><rect width=\"50\" height=\"50\" fill=\"lime\" color-profile=\"--p\"/>"));
    }

    // text.TextPathElement#3, #5 (#632): Chrome lays text on a path identically for spacing="auto"
    // and spacing="exact"; Svg.Skia does too.
    [Fact]
    public void TextPathSpacing_AutoRendersLikeExact()
    {
        static string Doc(string spacing) => $"<path id=\"c\" d=\"M5 40 H95\" fill=\"none\"/><text font-family=\"DejaVu Sans, sans-serif\" font-size=\"12\" fill=\"lime\"><textPath xlink:href=\"#c\" spacing=\"{spacing}\">Hello world</textPath></text>";
        Assert.Equal(DocHash(Doc("exact")), DocHash(Doc("auto")));
    }

    // text.TextLayoutIntroduction#5 (#632): Chrome turns ligatures off for a non-default
    // letter-spacing (same output as letter-spacing plus font-variant-ligatures:none) but ignores
    // the SVG kerning property; Svg.Skia behaves the same.
    [Fact]
    public void LetterSpacingDisablesLigatures_KerningPropertyDoesNot()
    {
        static string Doc(string attrs) => $"<text x=\"2\" y=\"40\" font-family=\"DejaVu Sans, sans-serif\" font-size=\"30\" fill=\"lime\" {attrs}>ffi</text>";
        static int InkWidth(string attrs)
        {
            using var bitmap = Render($"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"100\">{Doc(attrs)}</svg>", width: 200, height: 100);
            int min = int.MaxValue, max = -1;
            for (var y = 0; y < 100; y++)
            {
                for (var x = 0; x < 200; x++)
                {
                    if (bitmap.GetPixel(x, y).Alpha > 128)
                    {
                        min = Math.Min(min, x);
                        max = Math.Max(max, x);
                    }
                }
            }

            return max - min;
        }

        // With wide letter-spacing, three separate glyphs spread out exactly like the
        // no-ligature rendering; a single ffi ligature would stay narrow.
        Assert.InRange(InkWidth("letter-spacing=\"15\""),
            InkWidth("letter-spacing=\"15\" style=\"font-variant-ligatures:none\"") - 2,
            InkWidth("letter-spacing=\"15\" style=\"font-variant-ligatures:none\"") + 2);
        // The kerning property may turn auto-kerning off (fonts with kerning pairs), but it never
        // turns ligatures off: where the font has an ffi ligature, kerning="3" still renders
        // differently from the no-ligature text.
        var withLigatures = DocHash(Doc(""));
        var withoutLigatures = DocHash(Doc("style=\"font-variant-ligatures:none\""));
        if (withLigatures != withoutLigatures)
        {
            Assert.NotEqual(withoutLigatures, DocHash(Doc("kerning=\"3\"")));
        }
    }
}

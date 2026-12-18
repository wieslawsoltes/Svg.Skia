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
}

using SkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests;

// conform.ConformingSVGViewers#16 and filters.feDisplacementMapElement#1 (#611).
// Mirrored by formal/SvgSkiaLean/Src/SvgModel/Services/FilterEffectsGammaPrecision.lean.
public class SpecBatch10Tests
{
    private static SKBitmap Render(string body)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"""<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">{body}</svg>""");
        var bitmap = new SKBitmap(new SKImageInfo(100, 100, SKColorType.Rgba8888, SKAlphaType.Unpremul));
        using var canvas = new SKCanvas(bitmap);
        canvas.Clear(SKColors.Transparent);
        canvas.DrawPicture(svg.Picture!);
        return bitmap;
    }

    private static void AssertNear(SKColor expected, SKColor actual, int tolerance = 1)
    {
        Assert.InRange(actual.Red, expected.Red - tolerance, expected.Red + tolerance);
        Assert.InRange(actual.Green, expected.Green - tolerance, expected.Green + tolerance);
        Assert.InRange(actual.Blue, expected.Blue - tolerance, expected.Blue + tolerance);
        Assert.InRange(actual.Alpha, expected.Alpha - tolerance, expected.Alpha + tolerance);
    }

    // linearRGB conversions use Skia's floating-point transfer functions (as Chrome does), so a
    // linearRGB blur and colour matrix reproduce Chrome's pixels (values captured over HTTP).
    [Fact]
    public void LinearRgbFilters_MatchChromePixels()
    {
        using var blur = Render("""<filter id="f" color-interpolation-filters="linearRGB"><feGaussianBlur stdDeviation="6"/></filter><rect x="20" y="20" width="60" height="60" fill="#3080c0" filter="url(#f)"/>""");
        AssertNear(new SKColor(52, 128, 192, 178), blur.GetPixel(25, 25));
        AssertNear(new SKColor(51, 129, 191, 119), blur.GetPixel(80, 50));
        AssertNear(new SKColor(48, 129, 192, 170), blur.GetPixel(22, 50));

        using var matrix = Render("""<filter id="f" color-interpolation-filters="linearRGB"><feColorMatrix type="saturate" values="0.3"/></filter><rect width="100" height="100" fill="#d04020" filter="url(#f)"/>""");
        AssertNear(new SKColor(151, 103, 99, 255), matrix.GetPixel(50, 50));
    }

    // feDisplacementMap: the 'in' image stays in its own colour space; with a neutral map the
    // input comes out unchanged, even dark colours that an 8-bit linearRGB round trip would
    // alter (Chrome turns #0a0503 into #0d0000 here).
    [Fact]
    public void DisplacementMap_KeepsInputColourSpace()
    {
        using var bitmap = Render("""<defs><filter id="f" x="0" y="0" width="1" height="1"><feFlood flood-color="rgb(128,128,128)" result="map"/><feDisplacementMap in="SourceGraphic" in2="map" scale="0" xChannelSelector="R" yChannelSelector="G"/></filter></defs><g filter="url(#f)"><rect width="100" height="100" fill="#204060"/><rect x="30" y="30" width="40" height="40" fill="#0a0503"/></g>""");
        Assert.Equal(new SKColor(0x20, 0x40, 0x60), bitmap.GetPixel(10, 10));
        Assert.Equal(new SKColor(0x0a, 0x05, 0x03), bitmap.GetPixel(50, 50));
    }
}

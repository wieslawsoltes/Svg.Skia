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

    private static (int MinX, int MinY, int MaxX, int MaxY) Bounds(SKBitmap bitmap, System.Func<SKColor, bool> match)
    {
        int minX = int.MaxValue, minY = int.MaxValue, maxX = -1, maxY = -1;
        for (var y = 0; y < bitmap.Height; y++)
        {
            for (var x = 0; x < bitmap.Width; x++)
            {
                var c = bitmap.GetPixel(x, y);
                if (c.Alpha > 128 && match(c))
                {
                    minX = System.Math.Min(minX, x);
                    minY = System.Math.Min(minY, y);
                    maxX = System.Math.Max(maxX, x);
                    maxY = System.Math.Max(maxY, y);
                }
            }
        }

        return (minX, minY, maxX, maxY);
    }

    // types.Precision#1, conform.ConformingSVGViewers#15 (#640): Chrome, like Svg.Skia, composes
    // transforms in single precision (Skia matrices). Large translations that cancel out and
    // scales of 1e-6 * 1e6 still land within one device pixel of the exact result, with the
    // same pixel bounds as Chrome (green 11,10-40,40; blue 50,50-89,89).
    [Fact]
    public void LargeCoordinateTransforms_StayWithinOneDevicePixel()
    {
        using var bitmap = Render("""<g transform="translate(-1000000 -1000000)"><rect x="1000010.5" y="1000010.25" width="30.3" height="30.7" fill="#00ff00"/></g><g transform="translate(1000000 0) scale(0.000001)"><g transform="scale(1000000) translate(-999950 0)"><rect x="0" y="50" width="40" height="40" fill="#0000ff"/></g></g>""");
        Assert.Equal((11, 10, 40, 40), Bounds(bitmap, c => c.Green > 200));
        Assert.Equal((50, 50, 89, 89), Bounds(bitmap, c => c.Blue > 200));
    }

    // text.WhiteSpace#2 (#654): with a web font whose space glyph has ink, Chrome draws the space
    // glyph (ink runs at x = 7, 17, 27 for "A A"); Svg.Skia does too. SVG fonts blank whitespace
    // glyphs as the spec suggests (SpecBatch3Tests.SvgFontWhitespaceGlyph_IsBlankButAdvances).
    private const string InkSpaceFont = "AAEAAAAKAIAAAwAgT1MvMkT/RJkAAAEoAAAAYGNtYXAAdABcAAABkAAAADxnbHlmEGMcFgAAAdQAAABMaGVhZC+gSiQAAACsAAAANmhoZWEFFgEuAAAA5AAAACRobXR4AlgAZAAAAYgAAAAIbG9jYQAZADIAAAHMAAAACG1heHAABQAGAAABCAAAACBuYW1laqWe4AAAAiAAAABjcG9zdAAIACQAAAKEAAAAKAABAAAAAQAAtjgEGF8PPPUAAwPoAAAAAOdLA0QAAAAA50sDRAAAAAAB9AK8AAAAAwACAAAAAAAAAAEAAAMg/zgAAAH0AAAAAAH0AAEAAAAAAAAAAAAAAAAAAAABAAEAAAADAAQAAQAAAAAAAgAAAAAAAAAAAAAAAAAAAAAAAwH0AZAABQAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAPz8/PwAAACAAQQMgAAAAAAMgAMgAAAAAAAAAAAAAAAAAAAAgAAAB9AAAAGQAZAAAAAIAAAADAAAAFAADAAEAAAAUAAQAKAAAAAYABAABAAIAIABB//8AAAAgAEH////h/8EAAQAAAAAAAAAAAAwAGQAmAAEAAAAAAfQCvAADAAAxESERAfQCvP1EAAEAZAAAAZACvAADAAAzESERZAEsArz9RAAAAQBkAAABkAK8AAMAADMRIRFkASwCvP1EAAAAAAQANgABAAAAAAABAAgAAAABAAAAAAACAAcACAADAAEECQABABAADwADAAEECQACAA4AH0lua1NwYWNlUmVndWxhcgBJAG4AawBTAHAAYQBjAGUAUgBlAGcAdQBsAGEAcgAAAgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAADAAAAAwAk";

    [Fact]
    public void WebFontInkedSpaceGlyph_IsDrawnLikeChrome()
    {
        using var bitmap = Render($$"""<style>@font-face { font-family: InkSpace; src: url(data:font/ttf;base64,{{InkSpaceFont}}); }</style><text x="5" y="60" font-family="InkSpace" font-size="20" fill="#00ff00">A A</text>""");
        var runs = new System.Collections.Generic.List<int>();
        var inside = false;
        for (var x = 0; x < 100; x++)
        {
            var ink = false;
            for (var y = 30; y < 70 && !ink; y++)
            {
                ink = bitmap.GetPixel(x, y).Alpha > 128;
            }

            if (ink && !inside)
            {
                runs.Add(x);
            }

            inside = ink;
        }

        Assert.Equal(new[] { 7, 17, 27 }, runs);
    }
}

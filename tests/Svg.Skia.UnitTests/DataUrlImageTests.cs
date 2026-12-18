using Xunit;
using SkiaBitmap = SkiaSharp.SKBitmap;
using SkiaCanvas = SkiaSharp.SKCanvas;
using SkiaColors = SkiaSharp.SKColors;

namespace Svg.Skia.UnitTests;

// RFC 2397 data: URLs without ;base64 carry percent-encoded octets (formerly rendered as a
// broken image, issue 641).
public class DataUrlImageTests
{
    [Theory]
    [InlineData("data:image/svg+xml,%3Csvg%20xmlns=%22http://www.w3.org/2000/svg%22%20width=%2210%22%20height=%2210%22%3E%3Crect%20width=%2210%22%20height=%2210%22%20fill=%22red%22/%3E%3C/svg%3E")]
    [InlineData("data:image/svg+xml;utf8,%3Csvg xmlns='http://www.w3.org/2000/svg' width='10' height='10'%3E%3Crect width='10' height='10' fill='%23ff0000'/%3E%3C/svg%3E")]
    public void PercentEncodedSvgDataUrl_RendersTheEmbeddedDocument(string href)
    {
        using var svg = new SKSvg();
        svg.FromSvg(
            "<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"40\" height=\"40\">" +
            "<image width=\"40\" height=\"40\" xlink:href=\"" + href.Replace("\"", "&quot;") + "\"/></svg>");

        using var bitmap = new SkiaBitmap(40, 40);
        using (var canvas = new SkiaCanvas(bitmap))
        {
            canvas.Clear(SkiaColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        var center = bitmap.GetPixel(20, 20);
        Assert.Equal(255, center.Alpha);
        Assert.Equal(255, center.Red);
        Assert.Equal(0, center.Green);
    }
}

using System.IO;
using SkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests;

public class RasterBudgetTests
{
    private static SKPicture CreatePicture(float size)
    {
        using var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(SKRect.Create(0, 0, size, size));
        using var paint = new SKPaint { Color = SKColors.Red };
        canvas.DrawRect(SKRect.Create(0, 0, size, size), paint);
        return recorder.EndRecording();
    }

    [Fact]
    public void ToBitmap_UpscaleAboveBudgetIsRejected()
    {
        using var picture = CreatePicture(1000);

        var bitmap = picture.ToBitmap(SKColors.Transparent, 64f, 64f, SKColorType.Rgba8888, SKAlphaType.Premul, SKColorSpace.CreateSrgb());

        Assert.Null(bitmap);
    }

    [Fact]
    public void ToImage_UpscaleAboveBudgetIsRejected()
    {
        using var picture = CreatePicture(1000);
        using var stream = new MemoryStream();

        var written = picture.ToImage(stream, SKColors.Transparent, SKEncodedImageFormat.Png, 100, 64f, 64f, SKColorType.Rgba8888, SKAlphaType.Premul, SKColorSpace.CreateSrgb());

        Assert.False(written);
        Assert.Equal(0, stream.Length);
    }

    [Fact]
    public void ToBitmap_UpscaleWithinBudgetStillRenders()
    {
        using var picture = CreatePicture(100);

        using var bitmap = picture.ToBitmap(SKColors.Transparent, 4f, 4f, SKColorType.Rgba8888, SKAlphaType.Premul, SKColorSpace.CreateSrgb());

        Assert.NotNull(bitmap);
        Assert.Equal(400, bitmap!.Width);
        Assert.Equal(400, bitmap.Height);
    }

    [Fact]
    public void MaxRasterPixelsIsOneGibibyteOfRgba()
    {
        Assert.Equal(1024L * 1024 * 1024, SKPictureExtensions.MaxRasterPixels * 4);
    }
}

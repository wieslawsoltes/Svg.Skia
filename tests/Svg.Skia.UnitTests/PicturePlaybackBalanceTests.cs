using System.Collections.Generic;
using SkiaSharp;
using Xunit;
using Shim = ShimSkiaSharp;

namespace Svg.Skia.UnitTests;

public class PicturePlaybackBalanceTests
{
    private static Shim.SKPicture CreatePicture(params Shim.CanvasCommand[] commands)
        => new(Shim.SKRect.Create(0, 0, 10, 10), new List<Shim.CanvasCommand>(commands));

    [Fact]
    public void Draw_ExtraRestoreDoesNotPopHostState()
    {
        var model = new SkiaModel(new SKSvgSettings());
        using var bitmap = new SKBitmap(10, 10);
        using var host = new SKCanvas(bitmap);
        host.Save();
        host.Translate(5, 5);
        var saveCount = host.SaveCount;

        model.Draw(CreatePicture(new Shim.RestoreCanvasCommand(0), new Shim.RestoreCanvasCommand(0)), host);

        Assert.Equal(saveCount, host.SaveCount);
        Assert.Equal(5f, host.TotalMatrix.TransX);
    }

    [Fact]
    public void Draw_UnrestoredMatrixDoesNotLeakIntoHost()
    {
        var model = new SkiaModel(new SKSvgSettings());
        using var bitmap = new SKBitmap(10, 10);
        using var host = new SKCanvas(bitmap);
        var saveCount = host.SaveCount;
        var scale = Shim.SKMatrix.CreateScale(2, 2);

        model.Draw(CreatePicture(new Shim.SaveCanvasCommand(0), new Shim.SetMatrixCanvasCommand(scale, scale)), host);

        Assert.Equal(saveCount, host.SaveCount);
        Assert.Equal(1f, host.TotalMatrix.ScaleX);
    }

    [Fact]
    public void ToSKBlendMode_OutOfRangeValueIsSourceOver()
    {
        var model = new SkiaModel(new SKSvgSettings());

        Assert.Equal(SKBlendMode.SrcOver, model.ToSKBlendMode((Shim.SKBlendMode)999));
    }
}

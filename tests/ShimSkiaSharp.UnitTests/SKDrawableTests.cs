using ShimSkiaSharp;
using Xunit;

namespace ShimSkiaSharp.UnitTests;

public class SKDrawableTests
{
    private class TestDrawable : SKDrawable
    {
        public int DrawCalls { get; private set; }
        protected override void OnDraw(SKCanvas canvas)
        {
            DrawCalls++;
            canvas.Save();
        }
        protected override SKRect OnGetBounds() => SKRect.Create(1, 2, 3, 4);

        public override SKDrawable Clone()
            => new TestDrawable();
    }

    [Fact]
    public void Snapshot_Uses_OnGetBounds()
    {
        var drawable = new TestDrawable();
        var picture = drawable.Snapshot();
        Assert.Equal(SKRect.Create(1, 2, 3, 4), picture.CullRect);
        Assert.Equal(1, drawable.DrawCalls);
        // The snapshot recording closes the drawable's open save (#589).
        Assert.Equal(2, picture.Commands!.Count);
        Assert.IsType<SaveCanvasCommand>(picture.Commands![0]);
        Assert.IsType<RestoreCanvasCommand>(picture.Commands![1]);
    }

    [Fact]
    public void Snapshot_WithBounds_UsesProvidedBounds()
    {
        var drawable = new TestDrawable();
        var bounds = SKRect.Create(10, 10, 5, 5);
        var picture = drawable.Snapshot(bounds);
        Assert.Equal(bounds, picture.CullRect);
        Assert.Equal(1, drawable.DrawCalls);
    }
}

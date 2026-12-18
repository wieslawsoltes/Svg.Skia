using System;
using SkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests;

// animate.DOMAnimationExample#1 (#643): animations use the current base value, so a base value a
// script changes while an animation runs feeds the next frame of a to/by/additive animation.
// Mirrored by formal/SvgSkiaLean/Src/SvgSkia/SKSvgScriptBaseValueRefresh.lean.
public class SpecBatch5Tests
{
    private const string ToAnimationSvg = """
        <svg xmlns="http://www.w3.org/2000/svg" width="200" height="40">
          <rect id="r" x="0" y="0" width="0" height="20" fill="black">
            <animate attributeName="width" to="200" dur="10s" fill="freeze"/>
          </rect>
          <rect id="button" x="0" y="20" width="200" height="20" fill="gray"
                onclick="document.getElementById('r').setAttribute('width', '100')"/>
        </svg>
        """;

    private static int InkedWidth(SKSvg svg)
    {
        using var bitmap = new SKBitmap(200, 40);
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        var width = 0;
        for (var x = 0; x < bitmap.Width; x++)
        {
            if (bitmap.GetPixel(x, 10).Alpha > 128)
            {
                width = x + 1;
            }
        }

        return width;
    }

    private static void Click(SKSvg svg, ShimSkiaSharp.SKPoint point)
    {
        var dispatcher = new SvgInteractionDispatcher();
        var input = new SvgPointerInput(point, SvgPointerDeviceType.Mouse, SvgMouseButton.Left, 1, 0, altKey: false, shiftKey: false, ctrlKey: false, sessionId: "test");
        dispatcher.DispatchPointerPressed(svg, input);
        dispatcher.DispatchPointerReleased(svg, input);
    }

    [Fact]
    public void ScriptBaseValueChange_FeedsRunningToAnimation()
    {
        using var svg = new SKSvg();
        svg.Settings.EnableJavaScript = true;
        svg.Settings.ThrowOnJavaScriptError = true;
        svg.FromSvg(ToAnimationSvg);
        svg.SetAnimationTime(TimeSpan.FromSeconds(5));
        Assert.InRange(InkedWidth(svg), 99, 101);

        Click(svg, new ShimSkiaSharp.SKPoint(10, 30));

        // halfway from the new base value 100 to 200
        Assert.InRange(InkedWidth(svg), 149, 151);
        svg.SetAnimationTime(TimeSpan.FromSeconds(8));
        Assert.InRange(InkedWidth(svg), 179, 181);
    }

    [Fact]
    public void DomBaseValueChange_FeedsToAnimationAfterSourceRefresh()
    {
        using var svg = new SKSvg();
        svg.FromSvg(ToAnimationSvg);
        svg.SetAnimationTime(TimeSpan.FromSeconds(5));
        Assert.InRange(InkedWidth(svg), 99, 101);

        ((SvgRectangle)svg.SourceDocument!.GetElementById("r")!).Width = new SvgUnit(100);
        _ = svg.RefreshFromSourceDocument();

        Assert.InRange(InkedWidth(svg), 149, 151);
    }
}

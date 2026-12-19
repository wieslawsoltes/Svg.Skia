using System.Reflection;
using ShimSkiaSharp;
using Svg.Model;
using Svg.Model.Services;
using Xunit;

namespace Svg.Skia.UnitTests;

public class StrokeBoundsOutsetTests
{
    private static SKRect GetPaintBounds(string svg)
    {
        var document = SvgService.FromSvg(svg);
        var assetLoader = new SkiaSvgAssetLoader(new SkiaModel(new SKSvgSettings()));
        Assert.True(SvgSceneCompiler.TryCompile(document, SKRect.Create(0f, 0f, 100f, 100f), assetLoader, DrawAttributes.None, out var scene));
        Assert.True(scene!.TryGetNodeById("shape", out var node));
        // The bounds service is internal; reach it the way the renderer does.
        var service = typeof(SvgSceneCompiler).Assembly.GetType("Svg.Skia.SvgSceneNodeBoundsService", throwOnError: true)!;
        var method = service.GetMethod("GetRenderablePaintBounds", BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static)!;
        return (SKRect)method.Invoke(null, new object?[] { node })!;
    }

    [Fact]
    public void PaintBounds_ContainMiterTip()
    {
        // Witness of #587: sin(α/2) = 3/5, so the miter ratio is 5/3 < 4 and the tip reaches x = 10 + (5/6)·w = 15.
        var bounds = GetPaintBounds("""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <polyline id="shape" points="0,7.5 10,0 0,-7.5" fill="none" stroke="black" stroke-width="6" />
            </svg>
            """);

        Assert.True(bounds.Right >= 15f, $"right edge {bounds.Right} misses the miter tip at 15");
    }

    [Fact]
    public void PaintBounds_ContainSquareCapCorner()
    {
        // A diagonal square cap reaches 10 + 5·√2 ≈ 17.07 along x.
        var bounds = GetPaintBounds("""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <line id="shape" x1="0" y1="0" x2="10" y2="10" stroke="black" stroke-width="10" stroke-linecap="square" stroke-linejoin="round" />
            </svg>
            """);

        Assert.True(bounds.Right >= 17.07f, $"right edge {bounds.Right} misses the cap corner at 17.07");
    }

    [Fact]
    public void PaintBounds_RoundJoinsKeepHalfWidth()
    {
        var bounds = GetPaintBounds("""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <polyline id="shape" points="0,20 10,10 20,20" fill="none" stroke="black" stroke-width="4" stroke-linejoin="round" />
            </svg>
            """);

        Assert.Equal(-2f, bounds.Left, 3);
        Assert.Equal(22f, bounds.Right, 3);
    }
}

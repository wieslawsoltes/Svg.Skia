using System;
using System.Reflection;
using ShimSkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests;

// #660: RotatePath used to leave rect, round-rect and oval commands unrotated.
public class TextRotationFindingsTests
{
    private static void Rotate(SKPath path, SKPoint pivot, float degrees)
    {
        var compiler = typeof(SvgSceneCompiler).Assembly.GetType("Svg.Skia.SvgSceneTextCompiler", throwOnError: true)!;
        var rotate = compiler.GetMethod("RotatePath", BindingFlags.NonPublic | BindingFlags.Static)!;
        rotate.Invoke(null, new object[] { path, pivot, degrees });
    }

    private static void AssertBounds(SKRect expected, SKRect actual)
    {
        Assert.Equal(expected.Left, actual.Left, 3);
        Assert.Equal(expected.Top, actual.Top, 3);
        Assert.Equal(expected.Right, actual.Right, 3);
        Assert.Equal(expected.Bottom, actual.Bottom, 3);
    }

    [Fact]
    public void RotatePath_RotatesRectCommands()
    {
        var path = new SKPath();
        path.AddRect(SKRect.Create(0f, 0f, 20f, 10f));

        Rotate(path, new SKPoint(0f, 0f), 90f);

        AssertBounds(new SKRect(-10f, 0f, 0f, 20f), path.Bounds);
    }

    [Fact]
    public void RotatePath_RotatesOvalCommands()
    {
        var path = new SKPath();
        path.AddOval(SKRect.Create(0f, 0f, 20f, 10f));

        Rotate(path, new SKPoint(0f, 0f), 90f);

        AssertBounds(new SKRect(-10f, 0f, 0f, 20f), path.Bounds);
    }

    [Fact]
    public void RotatePath_RotatesRoundRectCommands()
    {
        var path = new SKPath();
        path.AddRoundRect(SKRect.Create(0f, 0f, 20f, 10f), 3f, 2f);

        Rotate(path, new SKPoint(0f, 0f), 90f);

        AssertBounds(new SKRect(-10f, 0f, 0f, 20f), path.Bounds);
        Assert.DoesNotContain(path.Commands!, command => command is AddRoundRectPathCommand);
    }
}

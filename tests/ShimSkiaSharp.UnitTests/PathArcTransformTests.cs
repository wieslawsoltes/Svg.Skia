using System;
using ShimSkiaSharp;
using ShimSkiaSharp.Editing;
using Xunit;

namespace ShimSkiaSharp.UnitTests;

public class PathArcTransformTests
{
    // Shape matrix A·Aᵀ of the ellipse image of the unit circle under A = S·R(θ)·diag(rx, ry).
    private static (double, double, double) Shape(double rx, double ry, double degrees, double sx, double sy)
    {
        var t = degrees * Math.PI / 180d;
        var a = sx * Math.Cos(t) * rx;
        var b = -sx * Math.Sin(t) * ry;
        var c = sy * Math.Sin(t) * rx;
        var d = sy * Math.Cos(t) * ry;
        return ((a * a) + (b * b), (a * c) + (b * d), (c * c) + (d * d));
    }

    [Theory]
    [InlineData(20f, 10f, 30f, 2f, 1f)]
    [InlineData(20f, 10f, 30f, -1f, 1f)]
    [InlineData(20f, 10f, 90f, 3f, 1f)]
    [InlineData(15f, 5f, 45f, 1f, -2f)]
    [InlineData(20f, 10f, 0f, 2f, 3f)]
    public void ArcEllipse_IsImageOfOriginalEllipse(float rx, float ry, float rotation, float sx, float sy)
    {
        var path = new SKPath();
        path.MoveTo(0, 0);
        path.ArcTo(rx, ry, rotation, SKPathArcSize.Small, SKPathDirection.Clockwise, 10, 5);

        path.Transform(SKMatrix.CreateScale(sx, sy));

        var arc = Assert.IsType<ArcToPathCommand>(path.Commands![1]);
        var expected = Shape(rx, ry, rotation, sx, sy);
        var actual = Shape(arc.Rx, arc.Ry, arc.XAxisRotate, 1d, 1d);
        Assert.Equal(expected.Item1, actual.Item1, 2);
        Assert.Equal(expected.Item2, actual.Item2, 2);
        Assert.Equal(expected.Item3, actual.Item3, 2);
    }

    [Fact]
    public void MirroredArc_FlipsSweep()
    {
        var path = new SKPath();
        path.MoveTo(0, 0);
        path.ArcTo(10, 5, 30, SKPathArcSize.Small, SKPathDirection.Clockwise, 10, 5);

        path.Transform(SKMatrix.CreateScale(-1, 1));

        var arc = Assert.IsType<ArcToPathCommand>(path.Commands![1]);
        Assert.Equal(SKPathDirection.CounterClockwise, arc.Sweep);
    }
}

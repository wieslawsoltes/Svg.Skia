using System;
using ShimSkiaSharp;
using Xunit;

namespace ShimSkiaSharp.UnitTests;

public class PathBoundsFindingsTests
{
    [Fact]
    public void Bounds_RotatedEllipticalArc_ReachesTheEllipseExtremes()
    {
        // Full ellipse rx=50, ry=20 rotated 45° around the origin, drawn as two half arcs (#583).
        var start = (float)(50 * Math.Cos(Math.PI / 4));
        var path = new SKPath();
        path.MoveTo(start, start);
        path.ArcTo(50f, 20f, 45f, SKPathArcSize.Small, SKPathDirection.Clockwise, -start, -start);
        path.ArcTo(50f, 20f, 45f, SKPathArcSize.Small, SKPathDirection.Clockwise, start, start);

        var extent = (float)Math.Sqrt((2500.0 * 0.5) + (400.0 * 0.5));
        var bounds = path.Bounds;

        Assert.Equal(-extent, bounds.Left, 2);
        Assert.Equal(-extent, bounds.Top, 2);
        Assert.Equal(extent, bounds.Right, 2);
        Assert.Equal(extent, bounds.Bottom, 2);
    }

    [Fact]
    public void Bounds_NegativeArcRadii_MatchAbsoluteRadii()
    {
        // SVG 1.1 F.6.6: negative radii are taken by absolute value (#584).
        var negative = new SKPath();
        negative.MoveTo(0f, 0f);
        negative.ArcTo(-10f, -10f, 0f, SKPathArcSize.Small, SKPathDirection.Clockwise, 20f, 0f);

        var positive = new SKPath();
        positive.MoveTo(0f, 0f);
        positive.ArcTo(10f, 10f, 0f, SKPathArcSize.Small, SKPathDirection.Clockwise, 20f, 0f);

        Assert.Equal(10f, negative.Bounds.Height, 3);
        Assert.Equal(positive.Bounds, negative.Bounds);
    }

    [Fact]
    public void Bounds_PathWithoutPoints_IsEmpty()
    {
        // Only a Close contributes no point: the bounds are empty, not the inverted sentinel (#585).
        var path = new SKPath();
        path.Close();

        Assert.Equal(SKRect.Empty, path.Bounds);
    }
}

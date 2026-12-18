using System.Collections.Generic;
using System.Linq;
using ShimSkiaSharp;
using ShimSkiaSharp.Editing;
using Xunit;

namespace ShimSkiaSharp.UnitTests;

public class FormalFindingsTests
{
    [Fact]
    public void EndRecording_ClosesOpenSaves()
    {
        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(SKRect.Create(0, 0, 10, 10));
        canvas.Save();
        canvas.Save();
        canvas.Restore();

        var picture = recorder.EndRecording();

        var saves = picture.Commands!.Count(c => c is SaveCanvasCommand);
        var restores = picture.Commands!.Count(c => c is RestoreCanvasCommand);
        Assert.Equal(2, saves);
        Assert.Equal(saves, restores);
    }

    [Fact]
    public void Restore_WithoutSaveIsIgnored()
    {
        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(SKRect.Create(0, 0, 10, 10));
        canvas.Restore();

        var picture = recorder.EndRecording();

        Assert.DoesNotContain(picture.Commands!, c => c is RestoreCanvasCommand);
    }

    private static SKPicture CreateSharedPictureChain(int depth)
    {
        var leaf = new SKPicture(SKRect.Create(0, 0, 1, 1), new List<CanvasCommand>
        {
            new ClipRectCanvasCommand(SKRect.Create(0, 0, 1, 1), SKClipOperation.Intersect, false)
        });
        var current = leaf;
        for (var i = 0; i < depth; i++)
        {
            current = new SKPicture(SKRect.Create(0, 0, 1, 1), new List<CanvasCommand>
            {
                new DrawPictureCanvasCommand(current),
                new DrawPictureCanvasCommand(current)
            });
        }

        return current;
    }

    [Fact]
    public void ReplaceCommands_EditsSharedPictureOnce()
    {
        var picture = CreateSharedPictureChain(1);
        var calls = 0;

        picture.ReplaceCommands(command =>
        {
            if (command is ClipRectCanvasCommand)
            {
                calls++;
            }

            return command;
        });

        Assert.Equal(1, calls);
    }

    [Fact]
    public void ReplaceCommands_IsLinearOnSharedPictureChains()
    {
        var picture = CreateSharedPictureChain(20);
        var visits = 0;

        picture.ReplaceCommands(command =>
        {
            visits++;
            return command;
        });

        Assert.Equal(2 * 20 + 1, visits);
    }

    [Fact]
    public void AddPolyPathCommand_ToStringPrintsPoints()
    {
        var path = new SKPath();
        path.AddPoly(new SKPoint(1, 2), new SKPoint(3, 4), new SKPoint(5, 6), close: true);

        var text = path.Commands!.OfType<AddPolyPathCommand>().Single().ToString();

        Assert.Contains("Points = [", text);
        Assert.Contains("Close = True", text);
    }

    [Fact]
    public void Matrix_EqualityIncludesPerspective()
    {
        var perspective = SKMatrix.CreateIdentity();
        perspective.Persp0 = 0.5f;

        Assert.False(perspective.IsIdentity);
        Assert.NotEqual(SKMatrix.CreateIdentity(), perspective);
    }

    [Fact]
    public void Matrix_AffineMatrixWithoutPerspectiveRowEqualsIdentity()
    {
        var affine = new SKMatrix { ScaleX = 1, ScaleY = 1 };

        Assert.True(affine.IsIdentity);
        Assert.Equal(SKMatrix.CreateIdentity().GetHashCode(), affine.GetHashCode());
    }

    [Fact]
    public void Matrix_EqualityIsReflexiveForNaN()
    {
        var matrix = SKMatrix.CreateIdentity();
        matrix.TransX = float.NaN;

        Assert.True(matrix.Equals(matrix));
    }

    [Fact]
    public void Matrix_HashSeparatesOppositeRotationsAndTransposedScales()
    {
        Assert.NotEqual(SKMatrix.CreateRotationDegrees(30).GetHashCode(), SKMatrix.CreateRotationDegrees(-30).GetHashCode());
        Assert.NotEqual(SKMatrix.CreateScale(2, 3).GetHashCode(), SKMatrix.CreateScale(3, 2).GetHashCode());
    }

    [Theory]
    [InlineData(0.5f, 128)]
    [InlineData(1.2f, 255)]
    [InlineData(-0.1f, 0)]
    [InlineData(float.NaN, 0)]
    [InlineData(1f, 255)]
    [InlineData(0f, 0)]
    public void ColorF_ConversionRoundsAndClamps(float channel, byte expected)
    {
        SKColor color = new SKColorF(channel, channel, channel, channel);

        Assert.Equal(expected, color.Red);
        Assert.Equal(expected, color.Alpha);
    }
}

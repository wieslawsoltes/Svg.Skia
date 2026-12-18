// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json;
using LeanTesting.Testing;
using LeanTesting.Xunit;
using ShimSkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests.Formal;

/// <summary>
/// Replays the deterministic conformance vectors exported from the kernel-checked Lean 4 models
/// (<c>formal/ExportConformance.lean</c> → <c>formal/conformance_vectors.json</c>) against the live
/// C# implementation, one test case per vector row (<c>[LeanVectors]</c> from LeanTesting.Xunit; the
/// file is located through <c>leantesting.json</c>). A failure means the implementation diverged
/// from the proved model.
/// </summary>
public class LeanConformanceTests
{
    private const double Tolerance = 1e-3;

    /// <summary>
    /// The shared LeanTesting gate (inventory freshness, per-family coverage ratchet, complete files,
    /// source contracts). It needs <c>formal/build/laws-manifest.json</c>, which the Lean CI job builds
    /// before running this class; elsewhere the test is a no-op.
    /// </summary>
    [Fact]
    public void ProofGate_Passes_WhenLawsManifestIsBuilt()
    {
        var config = LeanProject.Current;
        if (!File.Exists(config.Resolve(config.LawsManifest)))
        {
            return;
        }

        LeanAssert.InventoryIsFresh();
        LeanAssert.CoverageGatePasses();
        LeanAssert.ContractsHold();
    }

    private static double Q(JsonElement value) => LeanRational.Parse(value.GetString()!);

    private static double[] Qs(JsonElement array) => array.EnumerateArray().Select(Q).ToArray();

    private static SKMatrix ToMatrix(JsonElement array)
    {
        var v = Qs(array);
        return new SKMatrix((float)v[0], (float)v[1], (float)v[2], (float)v[3], (float)v[4], (float)v[5], 0, 0, 1);
    }

    private static void AssertClose(double expected, double actual, string label)
        => Assert.True(Math.Abs(expected - actual) <= Tolerance * Math.Max(1.0, Math.Abs(expected)),
            $"{label}: expected {expected.ToString(CultureInfo.InvariantCulture)}, actual {actual.ToString(CultureInfo.InvariantCulture)}");

    private static void AssertMatrix(JsonElement expected, SKMatrix actual, string label)
    {
        var v = Qs(expected);
        var a = new double[] { actual.ScaleX, actual.SkewX, actual.TransX, actual.SkewY, actual.ScaleY, actual.TransY };
        for (var i = 0; i < 6; i++)
        {
            AssertClose(v[i], a[i], $"{label}[{i}]");
        }
    }

    private static IEnumerable<CanvasCommand> Flatten(IEnumerable<CanvasCommand>? commands)
    {
        if (commands is null)
        {
            yield break;
        }

        foreach (var command in commands)
        {
            yield return command;
            if (command is DrawPictureCanvasCommand { Picture: { } nested })
            {
                foreach (var inner in Flatten(nested.Commands))
                {
                    yield return inner;
                }
            }
        }
    }

    private static List<CanvasCommand> Record(string svgText)
    {
        using var svg = new SKSvg();
        svg.FromSvg(svgText);
        Assert.NotNull(svg.Model);
        return Flatten(svg.Model!.Commands).ToList();
    }

    [Theory]
    [LeanVectors("matrixConcat")]
    public void MatrixConcat_Matches_Lean_Concat(LeanVector vector)
    {
        var row = vector.Element;
        var a = ToMatrix(row.GetProperty("a"));
        var b = ToMatrix(row.GetProperty("b"));
        AssertMatrix(row.GetProperty("ab"), a.PreConcat(b), "PreConcat");
        AssertMatrix(row.GetProperty("ab"), b.PostConcat(a), "PostConcat");
    }

    [Theory]
    [LeanVectors("matrixInvert")]
    public void MatrixInvert_Matches_Lean_Inverse(LeanVector vector)
    {
        var row = vector.Element;
        var m = ToMatrix(row.GetProperty("m"));
        var expected = row.GetProperty("inverse");
        var ok = m.TryInvert(out var inverse);
        if (expected.ValueKind == JsonValueKind.Null)
        {
            Assert.False(ok);
        }
        else
        {
            Assert.True(ok);
            AssertMatrix(expected, inverse, "TryInvert");
        }
    }

    [Theory]
    [LeanVectors("matrixMapPoint")]
    public void MatrixMapPoint_Matches_Lean_Map(LeanVector vector)
    {
        var row = vector.Element;
        var m = ToMatrix(row.GetProperty("m"));
        var p = Qs(row.GetProperty("p"));
        var expected = Qs(row.GetProperty("mapped"));
        var mapped = m.MapPoint(new SKPoint((float)p[0], (float)p[1]));
        AssertClose(expected[0], mapped.X, "MapPoint.X");
        AssertClose(expected[1], mapped.Y, "MapPoint.Y");
    }

    [Theory]
    [LeanVectors("quadBounds")]
    public void QuadraticPathBounds_Match_Lean_Extremum_Model(LeanVector vector)
    {
        var row = vector.Element;
        var p0 = Qs(row.GetProperty("p0"));
        var p1 = Qs(row.GetProperty("p1"));
        var p2 = Qs(row.GetProperty("p2"));
        var expected = Qs(row.GetProperty("bounds"));
        var path = new SKPath();
        path.MoveTo((float)p0[0], (float)p0[1]);
        path.QuadTo((float)p1[0], (float)p1[1], (float)p2[0], (float)p2[1]);
        var bounds = path.Bounds;
        AssertClose(expected[0], bounds.Left, "Left");
        AssertClose(expected[1], bounds.Top, "Top");
        AssertClose(expected[2], bounds.Right, "Right");
        AssertClose(expected[3], bounds.Bottom, "Bottom");
    }

    [Theory]
    [LeanVectors("colorUnit")]
    public void ColorByteToUnit_Matches_Lean_Unit8(LeanVector vector)
    {
        var row = vector.Element;
        var b = (byte)row.GetProperty("byte").GetInt32();
        SKColorF f = new SKColor(b, b, b, b);
        var expected = Q(row.GetProperty("unit"));
        AssertClose(expected, f.Red, "Red");
        AssertClose(expected, f.Alpha, "Alpha");
    }

    [Theory]
    [LeanVectors("viewBox")]
    public void ViewBoxPreserveAspectRatio_Matches_Lean_ViewBoxMatrix(LeanVector vector)
    {
        var row = vector.Element;
        var vb = Qs(row.GetProperty("viewBox"));
        var size = Qs(row.GetProperty("size"));
        var align = row.GetProperty("align").GetString();
        var slice = row.GetProperty("slice").GetBoolean() ? " slice" : " meet";
        string F(double v) => v.ToString(CultureInfo.InvariantCulture);
        var commands = Record(
            $"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{F(size[0])}\" height=\"{F(size[1])}\" " +
            $"viewBox=\"{F(vb[0])} {F(vb[1])} {F(vb[2])} {F(vb[3])}\" preserveAspectRatio=\"{align}{slice}\" overflow=\"visible\">" +
            $"<rect x=\"{F(vb[0])}\" y=\"{F(vb[1])}\" width=\"{F(vb[2])}\" height=\"{F(vb[3])}\" fill=\"red\"/></svg>");

        // The device-space bounds of a rect covering the viewBox must equal the Lean matrix image of
        // the viewBox, whether the renderer emits SetMatrix or bakes the transform into the geometry.
        var total = SKMatrix.Identity;
        SKRect? deviceBounds = null;
        foreach (var command in commands)
        {
            if (command is SetMatrixCanvasCommand setMatrix)
            {
                total = setMatrix.TotalMatrix;
            }
            else if (command is DrawPathCanvasCommand { Path: { } path })
            {
                deviceBounds = total.MapRect(path.Bounds);
            }
        }

        Assert.NotNull(deviceBounds);
        var m = ToMatrix(row.GetProperty("matrix"));
        var expected = m.MapRect(new SKRect((float)vb[0], (float)vb[1], (float)(vb[0] + vb[2]), (float)(vb[1] + vb[3])));
        var label = $"viewBox {align}{slice}";
        AssertClose(expected.Left, deviceBounds!.Value.Left, label + " Left");
        AssertClose(expected.Top, deviceBounds.Value.Top, label + " Top");
        AssertClose(expected.Right, deviceBounds.Value.Right, label + " Right");
        AssertClose(expected.Bottom, deviceBounds.Value.Bottom, label + " Bottom");
    }

    [Theory]
    [LeanVectors("gradientStops")]
    public void GradientStopOffsets_Match_Lean_AdjustStops(LeanVector vector)
    {
        var row = vector.Element;
        var offsets = Qs(row.GetProperty("offsets"));
        var expected = Qs(row.GetProperty("adjusted"));
        var stops = string.Concat(offsets.Select((o, i) =>
            $"<stop offset=\"{o.ToString(CultureInfo.InvariantCulture)}\" stop-color=\"#{(i * 40) % 256:X2}0000\"/>"));
        var commands = Record(
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"10\"><defs>" +
            $"<linearGradient id=\"g\">{stops}</linearGradient></defs>" +
            "<rect width=\"100\" height=\"10\" fill=\"url(#g)\"/></svg>");
        var shader = commands.OfType<DrawPathCanvasCommand>()
            .Select(c => c.Paint?.Shader).OfType<LinearGradientShader>().FirstOrDefault();
        Assert.NotNull(shader);
        Assert.NotNull(shader!.ColorPos);
        Assert.Equal(expected.Length, shader.ColorPos!.Length);
        for (var i = 0; i < expected.Length; i++)
        {
            AssertClose(expected[i], shader.ColorPos[i], $"ColorPos[{i}]");
        }
    }

    [Theory]
    [LeanVectors("dashIntervals")]
    public void StrokeDasharray_Matches_Lean_DashIntervals(LeanVector vector)
    {
        var row = vector.Element;
        var dasharray = Qs(row.GetProperty("dasharray"));
        var expected = Qs(row.GetProperty("intervals"));
        var commands = Record(
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"10\">" +
            $"<line x1=\"0\" y1=\"5\" x2=\"100\" y2=\"5\" stroke=\"black\" stroke-dasharray=\"{string.Join(" ", dasharray.Select(d => d.ToString(CultureInfo.InvariantCulture)))}\"/></svg>");
        var dash = commands.OfType<DrawPathCanvasCommand>()
            .Select(c => c.Paint?.PathEffect).OfType<DashPathEffect>().FirstOrDefault();
        Assert.NotNull(dash);
        Assert.Equal(expected, dash!.Intervals!.Select(v => (double)v).ToArray());
    }
}

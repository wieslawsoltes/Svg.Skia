// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using ShimSkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests.Formal;

/// <summary>
/// Checks the invariants assumed or proved by the Lean backend contract (<c>formal/SvgSkiaLean/Backend</c>)
/// on every W3C SVG 1.1 and resvg corpus file: recorded pictures are well bracketed (so inline and
/// guarded replay coincide), every <see cref="SetMatrixCanvasCommand.TotalMatrix"/> equals the replayed
/// product of deltas (recorder soundness), clip rectangles are finite and sorted, gradient stops are
/// monotone in [0,1], and dash intervals are even, non-negative and have a positive period.
/// </summary>
[Trait("Category", "FormalCorpus")]
public class LeanCorpusInvariantTests
{
    private static string? FindExternals()
    {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);
        while (directory is not null)
        {
            var candidate = Path.Combine(directory.FullName, "externals");
            if (Directory.Exists(Path.Combine(candidate, "resvg", "crates")))
            {
                return candidate;
            }

            directory = directory.Parent;
        }

        return null;
    }

    private static bool Close(SKMatrix a, SKMatrix b)
    {
        float[] x = { a.ScaleX, a.SkewX, a.TransX, a.SkewY, a.ScaleY, a.TransY };
        float[] y = { b.ScaleX, b.SkewX, b.TransX, b.SkewY, b.ScaleY, b.TransY };
        for (var i = 0; i < 6; i++)
        {
            if (Math.Abs(x[i] - y[i]) > 1e-3f * Math.Max(1f, Math.Abs(x[i])))
            {
                return false;
            }
        }

        return true;
    }

    private static void Check(IList<CanvasCommand>? commands, string file, List<string> violations)
    {
        if (commands is null)
        {
            return;
        }

        var total = SKMatrix.Identity;
        var stack = new Stack<SKMatrix>();
        var net = 0;
        foreach (var command in commands)
        {
            switch (command)
            {
                case SaveCanvasCommand:
                case SaveLayerCanvasCommand:
                    stack.Push(total);
                    net++;
                    break;
                case RestoreCanvasCommand:
                    if (stack.Count > 0)
                    {
                        total = stack.Pop();
                    }

                    net--;
                    if (net < 0)
                    {
                        violations.Add($"{file}: restore below the picture's own saves");
                    }

                    break;
                case SetMatrixCanvasCommand setMatrix:
                    total = total.PreConcat(setMatrix.DeltaMatrix);
                    if (!Close(total, setMatrix.TotalMatrix))
                    {
                        violations.Add($"{file}: recorded TotalMatrix differs from replayed delta product");
                    }

                    break;
                case ClipRectCanvasCommand clipRect:
                    var r = clipRect.Rect;
                    if (float.IsNaN(r.Left) || float.IsNaN(r.Right) || r.Right < r.Left || r.Bottom < r.Top)
                    {
                        violations.Add($"{file}: invalid clip rect {r}");
                    }

                    break;
                case DrawPathCanvasCommand drawPath:
                    if (drawPath.Paint?.Shader is LinearGradientShader { ColorPos: { } positions } &&
                        (positions.Zip(positions.Skip(1), (a, b) => b < a).Any(x => x) || positions.Any(p => p < 0f || p > 1f)))
                    {
                        violations.Add($"{file}: gradient stops not monotone in [0,1]");
                    }

                    if (drawPath.Paint?.PathEffect is DashPathEffect { Intervals: { } intervals } &&
                        (intervals.Length % 2 != 0 || intervals.Any(v => v < 0f) || intervals.Sum() <= 0f))
                    {
                        violations.Add($"{file}: invalid dash intervals");
                    }

                    break;
                case DrawPictureCanvasCommand { Picture: { } nested }:
                    Check(nested.Commands, file, violations);
                    break;
            }
        }

        if (net != 0)
        {
            violations.Add($"{file}: unbalanced picture (net save depth {net})");
        }
    }

    [Fact]
    public void Corpus_Pictures_Satisfy_Backend_Contract_Invariants()
    {
        var externals = FindExternals();
        if (externals is null)
        {
            return; // submodules not checked out
        }

        var files = new List<string>();
        var w3c = Path.Combine(externals, "W3C_SVG_11_TestSuite", "W3C_SVG_11_TestSuite", "svg");
        if (Directory.Exists(w3c))
        {
            files.AddRange(Directory.GetFiles(w3c, "*.svg"));
        }

        files.AddRange(Directory.GetFiles(Path.Combine(externals, "resvg", "crates", "resvg", "tests", "tests"), "*.svg", SearchOption.AllDirectories));

        var violations = new List<string>();
        foreach (var file in files)
        {
            if (Path.GetFileName(file) == "not-UTF-8-encoding.svg")
            {
                continue; // XML-level rejection is expected for non-UTF-8 input without a declaration.
            }

            using var svg = new SKSvg();
            svg.Load(file);
            Check(svg.Model?.Commands, Path.GetFileName(file), violations);
        }

        Assert.True(violations.Count == 0, string.Join(Environment.NewLine, violations.Take(50)));
    }
}

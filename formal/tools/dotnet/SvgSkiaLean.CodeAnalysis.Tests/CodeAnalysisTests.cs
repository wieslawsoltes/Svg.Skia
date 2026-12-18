using System.Text;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using SvgSkiaLean.CodeAnalysis;
using Xunit;

namespace SvgSkiaLean.CodeAnalysis.Tests;

public class CodeAnalysisTests
{
    [Fact]
    public void CountDecisions_CountsBranchesLoopsAndShortCircuits()
    {
        var body = CSharpSyntaxTree.ParseText("""
            class C { int M(int x, string? s) {
              if (x > 0 && x < 10) return 1;
              for (var i = 0; i < x; i++) { }
              var y = s ?? "";
              return x switch { 1 => 2, _ => x > 3 ? 4 : 5 };
            } }
            """).GetRoot().DescendantNodes().OfType<MethodDeclarationSyntax>().Single().Body!;

        // if, &&, for, ??, two switch arms, ?:
        Assert.Equal(7, MethodInventory.CountDecisions(body));
    }

    [Theory]
    [InlineData(10, 20, 10, 20, true)]
    [InlineData(10, 14, 10, 20, false)]
    [InlineData(10, 15, 10, 20, true)]
    [InlineData(1, 100, 10, 20, false)]
    [InlineData(5, 25, 10, 20, true)]
    public void Covers_RequiresTightOverlap(int ls, int le, int s, int e, bool expected)
        => Assert.Equal(expected, MethodCoverage.Covers(ls, le, s, e));

    [Fact]
    public void Split_MovesMembersVerbatimAndRecordsTheLineMap()
    {
        var root = Directory.CreateTempSubdirectory().FullName;
        Directory.CreateDirectory(Path.Combine(root, "src"));
        var sb = new StringBuilder("using System;\n\nnamespace N;\n\ninternal static class Big\n{\n");
        for (var i = 0; i < 40; i++)
        {
            sb.Append($"    // method {i}\n    public static int M{i}(int x)\n    {{\n        return x + {i};\n    }}\n\n");
        }

        sb.Append("}\n");
        File.WriteAllText(Path.Combine(root, "src", "Big.cs"), sb.ToString());

        var result = FileSplitter.Split(root, "src/Big.cs", maxLines: 100, targetLines: 60, write: true);

        Assert.Null(result.SkippedReason);
        Assert.NotEmpty(result.NewFiles);
        var all = new[] { "src/Big.cs" }.Concat(result.NewFiles).Select(f => File.ReadAllText(Path.Combine(root, f))).ToList();
        Assert.All(all, text => Assert.Contains("partial class Big", text));
        var methods = all.SelectMany(t => CSharpSyntaxTree.ParseText(t).GetRoot().DescendantNodes().OfType<MethodDeclarationSyntax>())
            .Select(m => m.ToString()).ToList();
        Assert.Equal(40, methods.Count);
        Assert.Equal(40, methods.Distinct().Count());

        // Every original line of a method body maps to the same text in its new file.
        var originalLines = sb.ToString().Split('\n');
        foreach (var move in result.Moves)
        {
            var newLines = File.ReadAllText(Path.Combine(root, move.NewFile)).Split('\n');
            for (var line = move.OldStart; line <= move.OldEnd; line++)
            {
                var original = originalLines[line - 1];
                if (original.Contains("class Big", StringComparison.Ordinal))
                {
                    continue;
                }

                Assert.Equal(original, newLines[move.NewStart + (line - move.OldStart) - 1]);
            }
        }
    }

    [Fact]
    public void Map_FollowsTheMovedRange()
    {
        var moves = new[]
        {
            new LineMove("a.cs", 1, 50, "a.cs", 1),
            new LineMove("a.cs", 51, 120, "a.Part01.cs", 7),
        };

        Assert.Equal(("a.Part01.cs", 17, 27), AnchorRemapper.Map(moves, "a.cs", 61, 71));
        Assert.Equal(("a.cs", 10, 20), AnchorRemapper.Map(moves, "a.cs", 10, 20));
        Assert.Equal(("a.cs", 45, 50), AnchorRemapper.Map(moves, "a.cs", 45, 60));
    }
}

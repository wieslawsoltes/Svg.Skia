namespace SvgSkiaLean.CodeAnalysis;

/// <summary>Coverage of one file's non-trivial methods by tightly anchored implementation laws.</summary>
public sealed record FileCoverage(string Path, int Lines, IReadOnlyList<(MethodInfo Method, IReadOnlyList<string> Laws)> Methods)
{
    public int Total => Methods.Count;

    public int Covered => Methods.Count(m => m.Laws.Count > 0);

    public IEnumerable<MethodInfo> Uncovered => Methods.Where(m => m.Laws.Count == 0).Select(m => m.Method);
}

/// <summary>
/// The method-coverage rule shared with formal/tools/check_method_coverage.py: a method with at
/// least one decision point is covered by a law with the same source file whose range overlaps at
/// least half of the method and is at most 2 * method length + 10 lines long.
/// </summary>
public static class MethodCoverage
{
    public static bool Covers(int lawStart, int lawEnd, int start, int end)
    {
        var length = end - start + 1;
        var overlap = Math.Min(lawEnd, end) - Math.Max(lawStart, start) + 1;
        return overlap * 2 >= length && lawEnd - lawStart + 1 <= 2 * length + 10;
    }

    public static IReadOnlyList<FileCoverage> Compute(IEnumerable<SourceFileInfo> files, IEnumerable<LawAnchor> laws)
    {
        var byFile = laws.Where(l => LawAnchors.ImplementationKinds.Contains(l.Kind))
            .GroupBy(l => l.SourceFile)
            .ToDictionary(g => g.Key, g => g.ToList());
        var result = new List<FileCoverage>();
        foreach (var file in files)
        {
            byFile.TryGetValue(file.Path, out var fileLaws);
            var methods = file.Methods.Where(m => m.Decisions >= 1)
                .Select(m => (m, (IReadOnlyList<string>)(fileLaws ?? new List<LawAnchor>())
                    .Where(l => Covers(l.Start, l.End, m.Start, m.End)).Select(l => l.Theorem).Distinct().ToList()))
                .ToList();
            result.Add(new FileCoverage(file.Path, file.Lines, methods));
        }

        return result;
    }

    public static string ToMarkdown(IReadOnlyList<FileCoverage> coverage, int top = 60)
    {
        var total = coverage.Sum(c => c.Total);
        var covered = coverage.Sum(c => c.Covered);
        var lines = new List<string>
        {
            "# Method coverage of the production files by Lean implementation laws",
            "",
            $"**{covered}/{total}** non-trivial methods covered ({(total == 0 ? 100 : 100 * covered / total)}%), " +
            $"{coverage.Count(c => c.Total > 0 && c.Covered == c.Total)}/{coverage.Count(c => c.Total > 0)} files complete.",
            "",
            "| File | Lines | Covered | % |",
            "|---|---:|---:|---:|",
        };
        foreach (var c in coverage.OrderByDescending(c => c.Lines).Take(top))
        {
            lines.Add($"| `{c.Path}` | {c.Lines} | {c.Covered}/{c.Total} | {(c.Total == 0 ? 100 : 100 * c.Covered / c.Total)}% |");
        }

        return string.Join("\n", lines) + "\n";
    }
}

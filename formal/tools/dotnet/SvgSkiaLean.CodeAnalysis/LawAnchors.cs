using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace SvgSkiaLean.CodeAnalysis;

/// <summary>An audited law anchored to a source range.</summary>
public sealed record LawAnchor(string Theorem, string Kind, string SourceFile, int Start, int End);

/// <summary>Reads formal/build/laws-manifest.json (written by formal/Audit.lean).</summary>
public static class LawAnchors
{
    public static readonly IReadOnlySet<string> ImplementationKinds = new HashSet<string> { "impl", "backend", "perf", "memory" };

    public static IReadOnlyList<LawAnchor> Load(string repoRoot)
    {
        var manifest = JsonNode.Parse(File.ReadAllText(Path.Combine(repoRoot, "formal", "build", "laws-manifest.json")))!;
        var result = new List<LawAnchor>();
        foreach (var law in manifest["laws"]!.AsArray())
        {
            var lines = law!["sourceLines"]?.GetValue<string>() ?? "";
            var m = Regex.Match(lines, @"^L(\d+)-L(\d+)$");
            if (!m.Success)
            {
                continue;
            }

            result.Add(new LawAnchor(
                law["theorem"]!.GetValue<string>(),
                law["kind"]!.GetValue<string>(),
                law["sourceFile"]!.GetValue<string>(),
                int.Parse(m.Groups[1].Value),
                int.Parse(m.Groups[2].Value)));
        }

        return result;
    }
}

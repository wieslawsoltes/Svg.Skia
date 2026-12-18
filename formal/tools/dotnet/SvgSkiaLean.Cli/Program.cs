using System.Text.Json;
using System.Text.Json.Nodes;
using SvgSkiaLean.CodeAnalysis;

// svgskialean — Roslyn-based tooling for the SvgSkiaLean proof suite.
//
//   svgskialean inventory [--root DIR]
//       Write formal/method_inventory.json (methods, spans, decision points, file hashes).
//   svgskialean coverage [--root DIR] [--markdown FILE] [--uncovered FILE.cs] [--min-percent N]
//       Method coverage by tightly anchored implementation laws (needs formal/build/laws-manifest.json).
//   svgskialean split [--root DIR] [--max-lines N] [--target-lines N] [--write] [--map FILE] [files...]
//       Split large production files into partial-type Part files (moves members verbatim).
//   svgskialean remap-anchors [--root DIR] --map FILE
//       Rewrite Lean law anchors and contract files after a split, using its line map.
var command = args.FirstOrDefault() ?? "help";
var options = ParseOptions(args.Skip(1).ToArray(), out var positional);
var root = Path.GetFullPath(options.GetValueOrDefault("root") ?? FindRoot());

switch (command)
{
    case "inventory":
    {
        var files = MethodInventory.Build(root);
        File.WriteAllText(Path.Combine(root, "formal", "method_inventory.json"),
            MethodInventory.ToJson(files).ToJsonString(new JsonSerializerOptions { WriteIndented = true }) + "\n");
        Console.WriteLine($"[inventory] {files.Count} files, {files.Sum(f => f.Methods.Count)} methods");
        return 0;
    }
    case "coverage":
    {
        var coverage = MethodCoverage.Compute(MethodInventory.Build(root), LawAnchors.Load(root));
        if (options.TryGetValue("uncovered", out var only))
        {
            foreach (var m in coverage.First(c => c.Path == only).Uncovered)
            {
                Console.WriteLine($"L{m.Start}-L{m.End}\t{m.Decisions}\t{m.Name}");
            }

            return 0;
        }

        if (options.TryGetValue("markdown", out var md))
        {
            File.WriteAllText(Path.Combine(root, md), MethodCoverage.ToMarkdown(coverage));
        }

        var total = coverage.Sum(c => c.Total);
        var covered = coverage.Sum(c => c.Covered);
        var percent = total == 0 ? 100 : 100 * covered / total;
        Console.WriteLine($"[coverage] {covered}/{total} non-trivial methods covered ({percent}%)");
        return options.TryGetValue("min-percent", out var min) && percent < int.Parse(min) ? 1 : 0;
    }
    case "split":
    {
        var maxLines = int.Parse(options.GetValueOrDefault("max-lines") ?? "1000");
        var target = int.Parse(options.GetValueOrDefault("target-lines") ?? "600");
        var write = options.ContainsKey("write");
        var files = positional.Count > 0 ? positional : MethodInventory.ProductionFiles(root).ToList();
        var results = new List<SplitResult>();
        foreach (var f in files)
        {
            var r = FileSplitter.Split(root, f, maxLines, target, write);
            if (r.SkippedReason is null || r.SkippedReason != "small")
            {
                Console.WriteLine(r.SkippedReason is null
                    ? $"[split] {f} -> {r.NewFiles.Count} part files"
                    : $"[split] {f}: skipped ({r.SkippedReason})");
            }

            results.Add(r);
        }

        var mapPath = options.GetValueOrDefault("map");
        if (mapPath is not null)
        {
            File.WriteAllText(mapPath, JsonSerializer.Serialize(results.Where(r => r.SkippedReason is null), new JsonSerializerOptions { WriteIndented = true }));
        }

        return 0;
    }
    case "remap-anchors":
    {
        var results = JsonSerializer.Deserialize<List<SplitResult>>(File.ReadAllText(options["map"]))!;
        var moves = results.SelectMany(r => r.Moves).ToList();
        var lean = AnchorRemapper.RemapLean(root, moves);
        var contracts = AnchorRemapper.RemapContracts(root, results);
        Console.WriteLine($"[remap] {lean} Lean law anchors and {contracts} contracts updated");
        return 0;
    }
    default:
        Console.WriteLine("usage: svgskialean (inventory | coverage | split | remap-anchors) [options]");
        return command == "help" ? 0 : 2;
}

static Dictionary<string, string> ParseOptions(string[] args, out List<string> positional)
{
    var options = new Dictionary<string, string>();
    positional = new List<string>();
    for (var i = 0; i < args.Length; i++)
    {
        if (args[i].StartsWith("--", StringComparison.Ordinal))
        {
            var key = args[i][2..];
            if (i + 1 < args.Length && !args[i + 1].StartsWith("--", StringComparison.Ordinal) && key is not "write")
            {
                options[key] = args[++i];
            }
            else
            {
                options[key] = "true";
            }
        }
        else
        {
            positional.Add(args[i]);
        }
    }

    return options;
}

static string FindRoot()
{
    var dir = new DirectoryInfo(Directory.GetCurrentDirectory());
    while (dir is not null && !File.Exists(Path.Combine(dir.FullName, "formal", "codebase_manifest.json")))
    {
        dir = dir.Parent;
    }

    return dir?.FullName ?? Directory.GetCurrentDirectory();
}

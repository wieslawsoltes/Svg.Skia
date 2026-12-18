using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace SvgSkiaLean.CodeAnalysis;

/// <summary>
/// After a mechanical move of code (see <see cref="FileSplitter"/>), rewrites the
/// <c>sourceFile</c>/<c>sourceLines</c> of every Lean <c>LawEntry</c> and the <c>file</c> of every
/// source contract so they point at the new location of the same code.
/// </summary>
public static partial class AnchorRemapper
{
    // ⟨``thm, .kind, subsystem, FILE, "Lx-Ly", …
    [GeneratedRegex(@"(⟨``[^,\s]+\s*,\s*\.\w+\s*,\s*(?:""[^""]*""|[^,""]+?)\s*,\s*)(""[^""]*""|[A-Za-z_][A-Za-z0-9_']*)(\s*,\s*)""(L(\d+)-L(\d+))""")]
    private static partial Regex EntryRegex();

    [GeneratedRegex(@"let\s+([A-Za-z_][A-Za-z0-9_']*)\s*:=\s*""([^""]*)""")]
    private static partial Regex LetRegex();

    public static (string File, int Start, int End)? Map(IReadOnlyList<LineMove> moves, string file, int start, int end)
    {
        var startMove = moves.FirstOrDefault(m => m.OldFile == file && m.OldStart <= start && start <= m.OldEnd);
        if (startMove is null)
        {
            return null;
        }

        var newStart = startMove.NewStart + (start - startMove.OldStart);
        var endMove = moves.FirstOrDefault(m => m.OldFile == file && m.OldStart <= end && end <= m.OldEnd);
        int newEnd;
        if (endMove is not null && endMove.NewFile == startMove.NewFile)
        {
            newEnd = endMove.NewStart + (end - endMove.OldStart);
        }
        else
        {
            // The range was cut by the split: keep the part in the file holding its start.
            newEnd = startMove.NewStart + (startMove.OldEnd - startMove.OldStart);
        }

        return (startMove.NewFile, newStart, Math.Max(newStart, newEnd));
    }

    /// <summary>Rewrites every Lean law entry anchored to a moved file. Returns the number of entries changed.</summary>
    public static int RemapLean(string repoRoot, IReadOnlyList<LineMove> moves)
    {
        var movedFiles = moves.Select(m => m.OldFile).ToHashSet();
        var changed = 0;
        foreach (var path in Directory.EnumerateFiles(Path.Combine(repoRoot, "formal", "SvgSkiaLean"), "*.lean", SearchOption.AllDirectories))
        {
            var text = File.ReadAllText(path);
            if (!movedFiles.Any(f => text.Contains(f, StringComparison.Ordinal)))
            {
                continue;
            }

            var lets = LetRegex().Matches(text).ToDictionary(m => m.Groups[1].Value, m => m.Groups[2].Value);
            var updated = EntryRegex().Replace(text, m =>
            {
                var fileExpr = m.Groups[2].Value;
                var file = fileExpr.StartsWith('"') ? fileExpr.Trim('"') : lets.GetValueOrDefault(fileExpr);
                if (file is null || !movedFiles.Contains(file))
                {
                    return m.Value;
                }

                var mapped = Map(moves, file, int.Parse(m.Groups[5].Value), int.Parse(m.Groups[6].Value));
                if (mapped is null)
                {
                    return m.Value;
                }

                changed++;
                return $"{m.Groups[1].Value}\"{mapped.Value.File}\"{m.Groups[3].Value}\"L{mapped.Value.Start}-L{mapped.Value.End}\"";
            });
            // Drop `let f := "…"` bindings that no entry references any more (Lean rejects unused lets).
            foreach (var (name, _) in lets)
            {
                var letLine = new Regex(@"^[ \t]*let\s+" + Regex.Escape(name) + @"\s*:=\s*""[^""]*""\s*\r?\n", RegexOptions.Multiline);
                var match = letLine.Match(updated);
                var code = Regex.Replace(updated, "\"[^\"]*\"|--[^\\n]*|/-[\\s\\S]*?-/", " ");
                if (match.Success &&
                    Regex.Matches(code, @"(?<![A-Za-z0-9_.`])" + Regex.Escape(name) + @"(?![A-Za-z0-9_'])").Count == 1)
                {
                    updated = updated.Remove(match.Index, match.Length);
                }
            }

            if (updated != text)
            {
                File.WriteAllText(path, updated);
            }
        }

        return changed;
    }

    /// <summary>Points every contract on a split file at the part file where its pattern now matches.</summary>
    public static int RemapContracts(string repoRoot, IReadOnlyList<SplitResult> splits)
    {
        var path = Path.Combine(repoRoot, "formal", "contracts.json");
        var doc = JsonNode.Parse(File.ReadAllText(path))!;
        var changed = 0;
        foreach (var contract in doc["contracts"]!.AsArray())
        {
            var file = contract!["file"]!.GetValue<string>();
            var split = splits.FirstOrDefault(s => s.File == file && s.NewFiles.Count > 0);
            if (split is null)
            {
                continue;
            }

            // Same semantics as formal/tools/check_contracts.py: whole-line // comments removed, '.' matches newlines.
            var pattern = new Regex(contract["pattern"]!.GetValue<string>(), RegexOptions.Singleline);
            foreach (var candidate in new[] { file }.Concat(split.NewFiles))
            {
                var source = Regex.Replace(File.ReadAllText(Path.Combine(repoRoot, candidate)), @"(?m)^\s*//.*$", "");
                if (pattern.IsMatch(source))
                {
                    if (candidate != file)
                    {
                        contract["file"] = candidate;
                        changed++;
                    }

                    break;
                }
            }
        }

        var json = doc.ToJsonString(new JsonSerializerOptions
        {
            WriteIndented = true,
            IndentSize = 2,
            Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
        });
        File.WriteAllText(path, json + "\n", new UTF8Encoding(false));
        return changed;
    }
}

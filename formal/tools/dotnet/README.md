# SvgSkiaLean Roslyn tooling

`SvgSkiaLean.CodeAnalysis` is a reusable library, and `SvgSkiaLean.Cli` (`svgskialean`) is a command-line front end for it. Together they connect the C# sources to the Lean proof suite in `formal/`. They use Roslyn (`Microsoft.CodeAnalysis.CSharp`) only to parse code; nothing is compiled or executed.

```
dotnet run --project formal/tools/dotnet/SvgSkiaLean.Cli -c Release -- <command> [options]
```

| Command | What it does |
|---|---|
| `inventory` | Writes `formal/method_inventory.json`. For every production file (the units in `formal/codebase_manifest.json`) it records the SHA-256 hash, the line count, and every method-like member: methods, constructors, accessors, operators and local functions. Each member gets its line span and its number of decision points: `if`, loops, `catch`, `?:`, switch labels and arms, `&&`, `\|\|` and `??`. |
| `coverage [--markdown FILE] [--uncovered FILE.cs] [--min-percent N]` | Reports method coverage by tightly anchored implementation laws (see below). It needs `formal/build/laws-manifest.json` from the Lean audit. `--uncovered` lists the methods of one file that still need a law. |
| `split [--max-lines N] [--target-lines N] [--write] [--map FILE] [files…]` | Splits files longer than `N` lines (default 1000) into partial-type part files `Name.PartNN.cs` of about `target` lines (default 600). Whole members are moved verbatim; the only edit is adding `partial` to the type declaration. A cut is made only between members where `#if`/`#region` nesting is balanced. Every moved line is recorded in the map. Without `--write` it is a dry run. |
| `remap-anchors --map FILE` | After a split, rewrites the `sourceFile`/`sourceLines` of every Lean `LawEntry`, and the `file` of every source contract, so they follow the moved code. |

## Method-coverage rule

A method with at least one decision point is *covered* when an audited `.impl`, `.backend`, `.perf` or `.memory` law meets all of these conditions:

- It has the same `sourceFile` as the method.
- Its `Lstart-Lend` range overlaps at least half of the method.
- Its range is at most `2 × method length + 10` lines long.

The Python gate `formal/tools/check_method_coverage.py` applies the same rule to the committed inventory, so CI needs no .NET in the Lean job. The gate also does three more things:

- It checks that the inventory is fresh: the file hashes must match.
- It ratchets per-file coverage against `formal/method_coverage_baseline.json`.
- It requires 100% coverage for the files listed there under `complete`.

## Splitting workflow

```
svgskialean split --write --map formal/build/split-map.json
svgskialean remap-anchors --map formal/build/split-map.json
svgskialean inventory
python3 formal/tools/gen_enum_proofs.py && python3 formal/tools/gen_index.py
python3 formal/tools/verify.py --all
```

Projects that compile a split file by an explicit path (for example `Svg.SourceGenerator.Skia` and `samples/svgc`) must include `Name*.cs` instead of `Name.cs`.

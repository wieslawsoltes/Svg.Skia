# SvgSkiaLean: Lean 4 Formal Verification Suite for Svg.Skia

Machine-checked **Lean 4 (`v4.36.0`)** proofs for the W3C SVG 1.1 specification and for the
Svg.Skia core libraries (`ShimSkiaSharp`, `Svg.Model`, `Svg.SceneGraph`, `Svg.Custom`,
`Svg.Animation`) and rendering libraries (`Svg.Skia`, `Svg.CodeGen.Skia`). The setup mirrors
the FerroUI (`FerroLean`) and ProGPU (`ProGpuLean`) suites: strict compiler flags, zero
external Lake packages, kernel axiom audit, independent kernel replay, executable
conformance vectors replayed against the live C# code, source contracts, and 100% coverage
gates — plus two Svg.Skia-specific gates: **100% W3C SVG 1.1 spec catalog coverage** and
**W3C + resvg test-corpus feature coverage**.

## New to Lean?

[Lean 4](https://lean-lang.org) is a functional programming language that is also a proof
assistant. You state a property of a function as a theorem, and a small trusted kernel checks the
proof for **every** input, not only the cases a unit test exercises. This suite uses Lean to model
the C# code and the SVG 1.1 specification.

What this suite adds to Svg.Skia's C#:
- **Checkable specifications.** SVG 1.1 sentences become precise theorems.
- **Properties over all inputs.** Theorems quantify over every input, so they also hold at zero,
  negative values, empty lists and boundary values.
- **A link from every method to a proof.** Every non-trivial method is tied to a theorem through
  a Roslyn inventory, a coverage gate and analyzers.
- **Ways to keep models honest.** Source contracts pin the C# tokens a law relies on, and
  conformance vectors replay the models against the real code.

The proofs are about models of the code. Contracts, vectors, unit tests and the W3C/resvg pixel
suites check that the models match the C#.

For a longer introduction aimed at C#/.NET developers, with tactics, a worked example and the
limits of proofs, see
[Lean 4 for .NET developers](https://wieslawsoltes.github.io/LeanTesting/articles/lean-for-dotnet/)
in the LeanTesting docs.

## Quickstart

```bash
# Full pipeline: index freshness, build --wfail, axiom audit, conformance zero-drift,
# contracts, spec/corpus/codebase coverage, naming & organisation
python3 formal/tools/verify.py --all

# Build only
cd formal && lake build --wfail

# Independent kernel replay
cd formal && lake env leanchecker --fresh SvgSkiaLean

# Regenerate barrels + law registry after adding/removing proof files
python3 formal/tools/gen_index.py

# Regenerate conformance vectors replayed by tests/Svg.Skia.UnitTests/Formal/*
cd formal && lake exe export_conformance --write conformance_vectors.json

# C# <-> Lean differential replay
dotnet test tests/Svg.Skia.UnitTests -c Release -f net10.0 --filter "FullyQualifiedName~LeanConformance"
```

## Layout

| Prefix | Purpose |
|---|---|
| `SvgSkiaLean/Core/` | `LawEntry` record + shared exact models (`Rat` geometry, affine matrices, colors, IEEE-754 special values). |
| `SvgSkiaLean/Spec/<Chapter>/` | Normative W3C SVG 1.1 formalisation, one directory per spec chapter (`Types`, `Struct`, `Styling`, `Coords`, `Paths`, `Shapes`, `Text`, `Painting`, `Color`, `Pservers`, `Masking`, `Filters`, `Interact`, `Linking`, `Script`, `Animate`, `Fonts`, `Metadata`, `Render`, `Concepts`, `Backward`, `Extend`, `Intro`). |
| `SvgSkiaLean/Backend/` | **Backend-agnostic rendering contract**: canvas command stream, state machine, `RenderBackend` class + laws, Porter–Duff/blend algebra. Any future backend (not just SkiaSharp) instantiates the class and inherits every theorem. |
| `SvgSkiaLean/Src/<Unit>/...` | Implementation proofs mirroring `src/<Unit>/...` 1:1 (`src/Svg.Model/Services/PaintingService.cs` → `Src/SvgModel/Services/PaintingService*.lean`). |
| `SvgSkiaLean/Performance/` | Time-complexity and memory/allocation bounds (`kind := .perf` / `.memory`). |
| `SvgSkiaLean/Interconnected/` | Cross-layer soundness chains: spec ↔ model ↔ scene graph ↔ commands ↔ backend. |
| `SvgSkiaLean/Catalogs/` | Machine-checked spec / codebase catalogs. |
| `SvgSkiaLean/Registry/` | **Generated** by `tools/gen_index.py`; aggregates every module's `laws`. |

## Conventions (enforced by `tools/check_naming_and_organization.py`)

1. **Small files**: proof modules `<= 300` lines. Split by topic, then `Part01..PartNN`.
2. **PascalCase** directories/files; no `Phase*`, `Wave*`, `*Fixes`, `*Deep`, `Batch*` tags.
   Directory and file names mirror the code base (spaces/dots removed: `Svg.Model` → `SvgModel`,
   `Filter Effects` → `FilterEffects`).
3. **Exactly one namespace** per module equal to its path: `SvgSkiaLean/Src/ShimSkiaSharp/SKMatrix.lean`
   → `namespace SvgSkiaLean.Src.ShimSkiaSharp.SKMatrix`.
4. **Theorem names** are lowercase `snake_case`.
5. **Co-located registry**: every non-barrel proof module ends with
   ```lean
   open SvgSkiaLean.Core.LawEntry in
   def laws : List LawEntry := [
     ⟨``my_theorem, .impl, "ShimSkiaSharp/SKMatrix", "src/ShimSkiaSharp/SKMatrix.cs", "L10-L42",
       ["coords.TransformAttribute"], "One-line summary."⟩ ]
   ```
   The ``` ``name ``` literal is resolved at elaboration time, so registry rows cannot go stale.
   Fields: theorem, kind (`.spec .impl .backend .perf .memory .interconnected .catalog`),
   subsystem, source anchor, line range, spec catalog ids, summary.
6. **Spec anchors** use `spec:<page>.html#<anchor>` with the W3C SVG 1.1 (Second Edition) page
   names; spec catalog ids are `<page>.<anchor>` (e.g. `coords.ViewBoxAttribute`,
   `painting.StrokeLinejoinProperty`), plus `element.<name>` and `property.<name>`.
   The full list lives in `formal/spec_manifest.json`; `tools/check_spec_coverage.py`
   requires every id to be discharged by at least one audited law.
7. Only `propext`, `Classical.choice`, `Quot.sound` axioms; no `sorry`, no `native_decide`.
8. After adding/removing files run `python3 formal/tools/gen_index.py` (barrels + registry are generated).
9. Defects are proved, not just described: name them `*_counterexample` / prefix the summary with
   `DEFECT:` / `PERF DEFECT:` / `MEMORY DEFECT:`, and file the GitHub issue under the matching epic.

## Trust boundary

Proofs are about exact mathematical models (rationals instead of IEEE floats, explicit IEEE
special-value model where NaN/∞ matter). The link to the shipped C# is maintained by
(1) `contracts.json` regex anchors on the exact source tokens each model encodes,
(2) `conformance_vectors.json` exported from the executable Lean models and replayed by xUnit
against the live implementation, (3) the W3C SVG 1.1 and resvg corpora (see `REPORT.md`).
Lean does not verify the .NET JIT, SkiaSharp/Skia native code, HarfBuzz, or font rasterisation.

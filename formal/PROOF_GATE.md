# SvgSkiaLean Shipped-Code Proof Gate

Every change to the Svg.Skia core and rendering libraries (`src/ShimSkiaSharp`, `src/Svg.Model`,
`src/Svg.SceneGraph`, `src/Svg.Custom`, `src/Svg.Animation`, `src/Svg.Skia`, `src/Svg.CodeGen.Skia`)
is checked by `formal/tools/check_change_proof_gate.py` in `.github/workflows/lean-formal-verification.yml`.

## Gates

1. **100% per-file coverage** (`check_codebase_coverage.py`): every production `.cs` file is the
   `sourceFile` of at least one kernel-audited law; every law points at an existing file.
2. **100% W3C SVG 1.1 catalog coverage** (`check_spec_coverage.py`): every section (incl. Appendix F/G),
   element, property and attribute id of `spec_manifest.json` is discharged by a law; no unknown ids.
3. **Per-statement review** (`check_spec_statements.py`): spec axis — every normative SVG 1.1 sentence in
   `spec_statements.json` is cited by exact id by a `.spec` law; implementation axis — every sentence is
   `implemented` (an `.impl`/`.backend` law anchored to the C# code cites the id), `unsupported` (a GitHub
   issue) or `out-of-scope` (a category and reason). Stale sentence hashes fail the gate.
3a. **Corpus coverage** (`check_corpus_coverage.py`): every W3C SVG 1.1 test and resvg feature group maps
   to fully proved spec ids (SVG 2/CSS groups tracked separately in `corpus_overrides.json`).
4. **Source contracts** (`check_contracts.py`): regex pins on the exact C# tokens each model encodes.
5. **Conformance vectors**: `lake exe export_conformance` must reproduce `conformance_vectors.json`
   byte-for-byte; `tests/Svg.Skia.UnitTests/Formal/LeanConformanceTests.cs` replays them against C#.
6. **Naming & organisation** (`check_naming_and_organization.py`): PascalCase paths mirroring the code
   base, one namespace per module, snake_case theorems, ≤300-line proof files, co-located `laws`.
7. **Kernel**: `lake build --wfail`, `Audit.lean` (only `propext`, `Classical.choice`, `Quot.sound`),
   `leanchecker --fresh SvgSkiaLean`.
8. **Change gate** (`--base-ref`): each changed shipped file needs, in the same diff, (a) a changed proof
   module with a law anchored to it, (b) a changed contract for it, or (c) a `proof_attestations.json`
   entry (pure refactors only).

## Fixing a proved defect

Laws whose summary starts with `DEFECT:` / `PERF DEFECT:` / `MEMORY DEFECT:` are counterexamples
against the current code. When fixing one, replace the counterexample with the corresponding
correctness theorem (same module) and update the matching contract in `contracts.json`; the change
gate then passes because the diff updates a law anchored to the fixed file.

## Attestation schema

```json
{
  "schemaVersion": 1,
  "attestations": [
    { "files": ["src/Svg.Model/Services/PaintingService.cs"],
      "laws": ["SvgSkiaLean.Src.SvgModel.Services.PaintingServiceFonts.bolder_matches_css"],
      "reason": "Renamed local variables; no semantic change." }
  ]
}
```

# SvgSkiaLean — Live Progress Report

> Live tracking file for the Lean 4 formal verification effort on Svg.Skia.
> Updated as work lands. Branch: `claude/funny-maxwell-txpf9c`.

## Status

| Track | Status | Notes |
|---|---|---|
| Scaffold (`lakefile`, strict flags, Audit, gen_index) | ✅ done | Lean 4.36.0, zero packages, co-located name-checked law registry |
| Core models (Rat, Geometry, Affine, Color, FloatModel) | ✅ done | exact rational geometry, IEEE special values |
| Spec (W3C SVG 1.1, 846 catalog ids) | 🔄 in progress | subagent |
| Backend-agnostic rendering contract | 🔄 in progress | |
| Src implementation proofs (7 units) | ⏳ pending | |
| Performance & memory proofs | ⏳ pending | |
| Tooling / gates / CI | ⏳ pending | |
| Conformance vectors + C# replay | ⏳ pending | |
| W3C + resvg corpus validation | ⏳ pending | |
| GitHub epics & issues | ⏳ pending | |

## Findings (proved defects)

| # | Area | Finding | Lean law | Issue |
|---|---|---|---|---|
| F1 | ShimSkiaSharp/SKMatrix | `Equals`/`IsIdentity` ignore `Persp0..2` | `Src.ShimSkiaSharp.SKMatrix.equals_ignores_perspective` | |
| F2 | ShimSkiaSharp/SKMatrix | Additive `GetHashCode` collides for every `rotate(θ)`/`rotate(-θ)` and `scale(a,b)`/`scale(b,a)` | `Src.ShimSkiaSharp.SKMatrix.hash_rotation_pair_collides` | |
| F3 | ShimSkiaSharp/SKMatrix | `Equals` not reflexive with NaN components (cache-key hazard) | `Src.ShimSkiaSharp.SKMatrix.equals_not_reflexive_with_nan` | |

## Log

- 2026-12-17: Analysed FerroUI (`FerroLean`) and ProGPU (`ProGpuLean`) suites; scaffolded `formal/`.
- 2026-12-17: Generated `spec_manifest.json` from W3C SVG 1.1 pages (491 sections, 80 elements, 61 properties, 214 attributes).

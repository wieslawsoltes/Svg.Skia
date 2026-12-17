# SvgSkiaLean — Live Progress Report

> Live tracking file for the Lean 4 formal verification effort on Svg.Skia.
> Updated as work lands. Branch: `claude/funny-maxwell-txpf9c`.

## Status

| Track | Status | Notes |
|---|---|---|
| Scaffold (`lakefile`, strict flags, Audit, gen_index) | ✅ done | Lean 4.36.0, zero packages, co-located name-checked law registry |
| Core models (Rat, Geometry, Affine, Color, FloatModel) | ✅ done | exact rational geometry, IEEE special values |
| Spec (W3C SVG 1.1, 846 catalog ids) | 🔄 in progress | subagent |
| Backend-agnostic rendering contract | ✅ done | `RenderBackend` + lawful SkiaSharp + template backend; generic refinement theorem |
| Src implementation proofs (7 units) | 🔄 in progress | ShimSkiaSharp 55/55, Svg.Model 20/20, total 115/209 files |
| Performance & memory proofs | ⏳ pending | |
| Tooling / gates / CI | ⏳ pending | |
| Conformance vectors + C# replay | ⏳ pending | |
| W3C + resvg corpus validation | ⏳ pending | |
| GitHub epics & issues | ⏳ pending | |

## Findings (proved in Lean; issues filed under epics below)

| # | Area | Finding | Lean law | Kind |
|---|---|---|---|---|
| F1 | ShimSkiaSharp/SKMatrix | `Equals`/`IsIdentity` ignore `Persp0..2` | `Src.ShimSkiaSharp.SKMatrix.equals_ignores_perspective` | bug |
| F2 | ShimSkiaSharp/SKMatrix | Additive `GetHashCode` collides for every `rotate(θ)`/`rotate(-θ)`, `scale(a,b)`/`scale(b,a)` | `…SKMatrix.hash_rotation_pair_collides` | perf |
| F3 | ShimSkiaSharp/SKMatrix | `Equals` not reflexive for NaN components (cache-key hazard) | `…SKMatrix.equals_not_reflexive_with_nan` | bug |
| F4 | Svg.Skia/SkiaModel | `Draw(SKPicture, SKCanvas)` and uncached nested `DrawPicture` replay without save/restoreToCount: unbalanced pictures corrupt/leak host canvas state; cached path is guarded → cache-dependent output | `Backend.CanvasState.inline_unbalanced_corrupts_host`, `…inline_missing_restore_leaks_matrix` | bug |
| F5 | ShimSkiaSharp/SKPictureRecorder | `EndRecording` keeps unclosed `Save`s (Skia auto-restores) | `Src.ShimSkiaSharp.SKCanvas.end_recording_keeps_open_saves` | bug |
| F6 | ShimSkiaSharp/SKPathBoundsHelper | Arc bounds test only quarter angles → rotated elliptical arcs under-approximated | `…SKPathBoundsHelper.arc_bounds_quarter_candidates_miss_rotated_extrema` | bug |
| F7 | ShimSkiaSharp/SKPathBoundsHelper | Negative arc radii bounded as a chord (spec: use `|r|`) | `…arc_bounds_negative_radius_counterexample` | bug |
| F8 | ShimSkiaSharp/SKPath | Paths with no contributing point return the inverted `MaxValue/MinValue` sentinel as bounds | `…SKPath.no_point_path_returns_inverted_sentinel` | bug |
| F9 | Svg.Skia/SkiaModel | Out-of-range `SKBlendMode` converts to `Clear` (destructive fallback) | `…SKBlendMode.s_k_blend_mode_fallback_is_destructive` | bug |
| F10 | ShimSkiaSharp/Editing | `SKPath.Transform` rewrites rotated arcs incorrectly under non-uniform scale | `…SKPathEditingExtensions.rotated_arc_nonuniform_scale_counterexample` | bug |
| F11 | ShimSkiaSharp/Editing | `ReplaceCommands` double-applies edits to shared nested pictures; nested walks are exponential on shared DAGs | `…SKPictureEditingExtensions.replace_commands_double_applies_shared`, `…exponential_on_shared_pictures` | bug + perf |
| F12 | ShimSkiaSharp/SKColorF | `SKColorF → SKColor` truncates (0.5 → 127) and does not clamp | `…SKColorF.trunc_vs_round_counterexample` | bug |
| F13 | Svg.Model/SvgGeometryService | Negative `rx`/`ry` made positive with `Math.Abs` (SVG 2/browsers: invalid → auto) | `…SvgGeometryService.negative_radius_counterexample` | bug |
| F14 | Svg.Model/MaskingService | Legacy `clip: rect(...)` meaning depends on comma vs whitespace separators | `…MaskingService.clip_rect_separator_dependent` | bug |
| F15 | Svg.Model/PathingService | `<rect rx="0" ry="5">` renders square but clips rounded (explicit 0 treated as unset) | `…PathingService.clip_rect_explicit_zero_radius_mismatch` | bug |
| F16 | Svg.Model/FilterEffectsService | 8-bit sRGB↔linear tables: round-trip error 6, 7 dark codes collapse to 0 | `…FilterEffectsServiceTables.round_trip_error_bound`, `…dark_codes_collapse` | precision |
| F17 | Svg.Model/TransformsService | Owner-less `em` falls back to 12px (CSS `medium` = 16px) | `…TransformsServiceUnits.em_fallback_at_96ppi` | compat |
| F18 | Svg.Model/GradientMeshService | Mesh gradients approximated by a 2-stop linear gradient; interior points ignored | `…GradientMesh.interior_points_ignored` | limitation |

## Log

- 2026-12-17: Analysed FerroUI (`FerroLean`) and ProGPU (`ProGpuLean`) suites; scaffolded `formal/`.
- 2026-12-17: Generated `spec_manifest.json` from W3C SVG 1.1 pages (491 sections, 80 elements, 61 properties, 214 attributes).
- 2026-12-17: Backend contract (CanvasState, Interface, SkiaSharp, Template) proved; shim recorder soundness proved.
- 2026-12-17: ShimSkiaSharp and Svg.Model at 100% per-file coverage (556 audited laws, 0 sorry, standard axioms only).

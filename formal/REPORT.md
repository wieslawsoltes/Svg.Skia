# SvgSkiaLean — Live Progress Report

> Live tracking file for the Lean 4 formal verification effort on Svg.Skia.
> Branch: `claude/funny-maxwell-txpf9c`. Regenerate the numbers with
> `python3 formal/tools/verify.py --all`.

## Status

| Track | Status | Result |
|---|---|---|
| Scaffold (`lakefile`, strict flags, Audit, generated index/registry) | ✅ done | Lean 4.36.0, zero Lake packages, `warningAsError`, co-located name-checked law registry |
| Core models | ✅ done | exact `Rat` geometry, affine matrices, colors/premultiplied, IEEE special values, versioned caches |
| W3C SVG 1.1 spec (all 23 chapters + Appendix F/G) | ✅ done | **870/870** catalog ids (515 sections, 80 elements, 61 properties, 214 attributes), 477 `.spec` laws, 75 modules |
| Backend-agnostic rendering contract | ✅ done | `RenderBackend`/`LawfulRenderBackend`, reference semantics, lawful SkiaSharp backend, template backend for future renderers |
| Implementation proofs (7 units) | ✅ done | **209/209** production files (ShimSkiaSharp 55, Svg.Model 20, Svg.SceneGraph 39, Svg.Custom 58, Svg.Animation 10, Svg.Skia 24, Svg.CodeGen.Skia 3) |
| Performance & memory proofs | ✅ done | 20 `.perf` + 16 `.memory` laws |
| Tooling / gates / CI | ✅ done | `verify.py`, 4 generators with drift checks, 7 gates, `.github/workflows/lean-formal-verification.yml` |
| Conformance vectors + C# replay | ✅ done | 132 vectors in 8 families replayed by `LeanConformanceTests` (all pass) |
| W3C + resvg corpus validation | ✅ done | 2103/2103 in-scope tests map to proved groups; invariant run over 2240 files (below) |
| GitHub epics & issues | ✅ filed | see "Issues" |

**Totals:** 1228 kernel-audited laws (5914 theorems, 13071 declarations swept), 0 `sorry`, only
`propext`/`Classical.choice`/`Quot.sound`; `leanchecker --fresh SvgSkiaLean` replay passes; 352 proof
files, all ≤ 300 lines (generated tables ≤ 600); 42 source contracts.

## Layout recap

```
formal/
  SvgSkiaLean/Core      shared exact models (Rat, Geometry, Affine, Color, FloatModel, Versioned)
  SvgSkiaLean/Spec      W3C SVG 1.1, one directory per chapter (Types, Coords, Paths, …, Implnote, Conform)
  SvgSkiaLean/Backend   Commands, CanvasState, Interface, Compositing, SkiaSharp/, Template/
  SvgSkiaLean/Src       1:1 mirror of src/<Unit>/… (ShimSkiaSharp, SvgModel, SvgSceneGraph, SvgCustom, …)
  SvgSkiaLean/Performance  complexity and memory bounds
  tools/                verify, generators (index, enums, LUTs, style names), gates
```

## Corpus validation

| Corpus | Mapping gate | Runtime invariant check (Linux) |
|---|---|---|
| W3C SVG 1.1 (525 tests, 22 chapters) | 22/22 chapter groups fully proved | 525/525 render, 0 invariant violations |
| resvg (1715 tests, 109 feature dirs) | 100/100 SVG 1.1 groups fully proved; 9 SVG 2/CSS groups (137 tests) tracked separately | 1714/1715 render (`not-UTF-8-encoding.svg`: `XmlException`), 0 invariant violations |

Runtime invariants (`tests/Svg.Skia.UnitTests/Formal/LeanCorpusInvariantTests.cs`): every recorded
picture is well bracketed (so the proved inline/guarded replay equivalence applies), every
`SetMatrixCanvasCommand.TotalMatrix` equals the replayed delta product (recorder soundness), clip rects
are finite and sorted, gradient stops are monotone in [0,1], dash intervals are even, non-negative and
have a positive period. Pixel-diff corpus rows remain macOS-only (font determinism) and were not
re-run here.

## Findings (proved in Lean; ✔ = reproduced at runtime)

| # | Area | Finding | Lean law | Kind |
|---|---|---|---|---|
| F1 ✔ | ShimSkiaSharp/SKMatrix | `Equals`/`IsIdentity` ignore `Persp0..2` | `SKMatrix.equals_ignores_perspective` | bug |
| F2 ✔ | ShimSkiaSharp/SKMatrix | additive `GetHashCode` collides for `rotate(θ)`/`rotate(-θ)`, `scale(a,b)`/`scale(b,a)` | `SKMatrix.hash_rotation_pair_collides` | perf |
| F3 ✔ | ShimSkiaSharp/SKMatrix | `Equals` not reflexive for NaN components | `SKMatrix.equals_not_reflexive_with_nan` | bug |
| F4 ✔ | Svg.Skia/SkiaModel | `Draw(SKPicture, SKCanvas)` / uncached nested `DrawPicture` replay without save/restoreToCount: extra `Restore` pops the host's save, open saves leak matrices; cached path is guarded | `CanvasState.inline_unbalanced_corrupts_host`, `…leaks_matrix` | bug |
| F5 ✔ | ShimSkiaSharp/SKPictureRecorder | `EndRecording` keeps unclosed `Save`s | `SKCanvas.end_recording_keeps_open_saves` | bug |
| F6 ✔ | ShimSkiaSharp/SKPathBoundsHelper | rotated elliptical arc bounds wrong (only quarter angles tested) | `…arc_bounds_quarter_candidates_miss_rotated_extrema` | bug |
| F7 ✔ | ShimSkiaSharp/SKPathBoundsHelper | negative arc radii bounded as a chord | `…arc_bounds_negative_radius_counterexample` | bug |
| F8 ✔ | ShimSkiaSharp/SKPath | no-point paths return inverted `MaxValue/MinValue` bounds | `SKPath.no_point_path_returns_inverted_sentinel` | bug |
| F9 ✔ | Svg.Skia/SkiaModel | out-of-range `SKBlendMode` → `Clear` | `SKBlendMode.s_k_blend_mode_fallback_is_destructive` | bug |
| F10 ✔ | ShimSkiaSharp/Editing | `SKPath.Transform` mangles rotated arcs under non-uniform scale (width 1.34 vs 20) | `…rotated_arc_nonuniform_scale_counterexample` | bug |
| F11 ✔ | ShimSkiaSharp/Editing | `ReplaceCommands` visits shared nested pictures once per reference; exponential on DAGs | `…replace_commands_double_applies_shared`, `…exponential_on_shared_pictures` | bug + perf |
| F12 ✔ | ShimSkiaSharp/SKColorF | `SKColorF → SKColor` truncates (0.5 → 127), no clamping | `SKColorF.trunc_vs_round_counterexample` | bug |
| F13 ✔ | Svg.Model/SvgGeometryService | negative `rx`/`ry` become positive (`Math.Abs`) instead of `auto` | `SvgGeometryService.negative_radius_counterexample` | bug |
| F14 ✔ | Svg.Model/MaskingService | `clip: rect(10, 90, 90, 10)` → 0×0 but `rect(10 90 90 10)` → 80×80 | `MaskingService.clip_rect_separator_dependent` | bug |
| F15 ✔ | Svg.Model/PathingService + SVG lib | `<rect rx="0" ry="5">` rounded (5,5) instead of square | `PathingService.explicit_zero_radius_rounded` | bug |
| F16 | Svg.Model/FilterEffectsService | 8-bit linearRGB tables: round-trip error 6, 7 dark codes collapse | `FilterEffectsServiceTables.round_trip_error_bound` | precision |
| F17 | Svg.Model/TransformsService | owner-less `em` = 12px (CSS medium is 16px) | `TransformsServiceUnits.em_fallback_at_96ppi` | compat |
| F18 | Svg.Model/GradientMeshService | mesh gradients approximated by a 2-stop linear gradient | `GradientMesh.interior_points_ignored` | limitation |
| F19 ✔ | Svg.CodeGen.Skia | `EspaceString` does not escape `\`: SVG text injects C# into generated sources (incl. source generator) | `SkiaCSharpModelExtensions.escape_string_injection` | security |
| F20 | Svg.Skia/DocumentFonts | WOFF `originalLength` uncapped: 64-byte font → 2 GiB allocation; `Align4`/output length int overflow | `…woff_table_amplification_unbounded`, `…align4_int_overflow` | memory/security |
| F21 | Svg.Skia/SKPictureExtensions | `ToBitmap`/`ToImage` upscales bypass the raster budget | `SKPictureExtensions.upscale_raster_unbounded` | memory |
| F22 ✔ | Svg.Custom/ExCssQuery | 4-bit specificity packing: 16 classes beat an id | `ExCssQuery.specificity_class_overflow_equals_id` | bug |
| F23 ✔ | Svg.Custom/ExSvgElementOps | `:nth-child`: `2n` → child 1 only, `2n+1` → children 2,4, `-n+2` → none | `ExSvgElementOps.nth_child_misses_tail` | bug |
| F24 ✔ | ShimSkiaSharp/SKPath | `AddPolyPathCommand.ToString()` stack overflow (`Points => this`) | `SKPathPolyCommand.inline_poly_tostring_never_terminates` | bug (crash) |
| F25 | Svg.Skia/SkiaModel.Caching | every native-cache lookup re-hashes full content; 32-bit revisions admit constructed collisions | `RevisionHashing.repeated_lookup_cost`, `…revision_collision_constructible` | perf |
| F26 | Svg.SceneGraph/SvgSceneNodeBoundsService | paint bounds inflated by w/2 miss miter tips | `…half_width_inflation_misses_miter` | bug |
| F27 | Svg.Skia caches | clear-all eviction discards the hot set | `BoundedCaches.overflow_discards_working_set` | perf |
| F28 | Svg.Custom/SvgDocumentLoadOptions | external resources enabled by default (non-secure mode) | `SvgExternalResourceResolver.default_options_allow_everything` | security posture |
| F29 | Svg.Custom/SvgElementAddress | address creation via `IndexOf` is quadratic in sibling count | `SvgElementAddress.create_all_children_quadratic` | perf |
| F30 | Svg.Skia/AnimationLayers | depth sort recomputes O(depth) walks per comparison | `SKSvgAnimationLayers.depth_comparator_cost` | perf |

Spec-text findings and 30 implementation questions from the spec formalisation: `formal/SPEC_NOTES.md`.

## Issues

Filed as epics with child issues (links in the PR description):
E1 geometry & bounds (F6, F7, F8, F10, F26) · E2 canvas/picture state & backend contract (F1, F3, F4, F5, F11, F24) ·
E3 SVG/CSS conformance (F9, F12, F13, F14, F15, F17, F22, F23) · E4 performance (F2, F25, F27, F29, F30, F11-perf) ·
E5 memory & security hardening (F19, F20, F21, F28) · E6 formal-verification follow-ups (SPEC_NOTES questions, F16, F18, deepen shallow per-file laws).

## Known limitations of this suite

- Models are exact-rational; IEEE behaviour is covered by the explicit `FloatModel`, contracts and runtime replay, not proved for every float path.
- Some per-file laws (mostly enum/record files and a few large text-layout files) are contract-level rather than deep functional proofs; E6 tracks deepening them.
- A few spec claims are proved on worked examples only (xml:space collapsing, class-list split, clock parsing, integer polygon winding) — see `SPEC_NOTES.md`.

## Log

- Analysed FerroUI (`FerroLean`) and ProGPU (`ProGpuLean`) suites; scaffolded `formal/` with the same trust layers.
- Generated `spec_manifest.json` from the W3C SVG 1.1 pages (+ Appendix F/G).
- Backend contract proved (reference semantics, lawful SkiaSharp and template backends, recorder soundness).
- All 209 production files covered; enum/LUT/style-name proofs generated from C# with drift checks.
- Spec subagent delivered 72 modules / 455 laws covering every chapter; merged → 870/870.
- Conformance replay (132 vectors) and corpus invariant run (2240 files) pass; 30 findings, 18 reproduced at runtime.

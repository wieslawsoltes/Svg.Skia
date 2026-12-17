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
| Implementation proof depth | ✅ done | 180 files carry hand-written or table-derived functional laws; the other 29 are declaration-only enum files (no control flow), checked by the depth gate in `check_codebase_coverage.py` |
| Per-statement W3C review | ✅ done | **467/467** normative sentences (must/shall/should/required/is an error) from `spec_statements.json` dispositioned in `spec_statement_dispositions.json`: **208 proved** by a named law citing the statement, **182 out of scope** (DOM API, scripting, viewer UI, network, authoring, DTD, editorial, each with a reason), **77 unsupported**, each linked to an issue under epic #642; checked by `check_spec_statements.py` |
| Performance & memory proofs | ✅ done | 20 `.perf` + 16 `.memory` laws |
| Tooling / gates / CI | ✅ done | `verify.py`, 4 generators with drift checks, 7 gates, `.github/workflows/lean-formal-verification.yml` |
| Conformance vectors + C# replay | ✅ done | 132 vectors in 8 families replayed by `LeanConformanceTests` (all pass) |
| W3C + resvg corpus validation | ✅ done | 2103/2103 in-scope tests map to proved groups; invariant run over 2240 files (below) |
| GitHub epics & issues | ✅ filed | 7 epics, 52 issues (see "Issues") |

**Totals:** 1460 kernel-audited laws (6877 theorems, 15568 declarations swept), 0 `sorry`, only
`propext`/`Classical.choice`/`Quot.sound`; `leanchecker --fresh SvgSkiaLean` replay passes; 422 proof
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
| F1 ✔ [#592](https://github.com/wieslawsoltes/Svg.Skia/issues/592) | ShimSkiaSharp/SKMatrix | `Equals`/`IsIdentity` ignore `Persp0..2` | `SKMatrix.equals_ignores_perspective` | bug |
| F2 ✔ [#601](https://github.com/wieslawsoltes/Svg.Skia/issues/601) | ShimSkiaSharp/SKMatrix | additive `GetHashCode` collides for `rotate(θ)`/`rotate(-θ)`, `scale(a,b)`/`scale(b,a)` | `SKMatrix.hash_rotation_pair_collides` | perf |
| F3 ✔ | ShimSkiaSharp/SKMatrix | `Equals` not reflexive for NaN components | `SKMatrix.equals_not_reflexive_with_nan` | bug |
| F4 ✔ [#588](https://github.com/wieslawsoltes/Svg.Skia/issues/588) | Svg.Skia/SkiaModel | `Draw(SKPicture, SKCanvas)` / uncached nested `DrawPicture` replay without save/restoreToCount: extra `Restore` pops the host's save, open saves leak matrices; cached path is guarded | `CanvasState.inline_unbalanced_corrupts_host`, `…leaks_matrix` | bug |
| F5 ✔ [#589](https://github.com/wieslawsoltes/Svg.Skia/issues/589) | ShimSkiaSharp/SKPictureRecorder | `EndRecording` keeps unclosed `Save`s | `SKCanvas.end_recording_keeps_open_saves` | bug |
| F6 ✔ [#583](https://github.com/wieslawsoltes/Svg.Skia/issues/583) | ShimSkiaSharp/SKPathBoundsHelper | rotated elliptical arc bounds wrong (only quarter angles tested) | `…arc_bounds_quarter_candidates_miss_rotated_extrema` | bug |
| F7 ✔ [#584](https://github.com/wieslawsoltes/Svg.Skia/issues/584) | ShimSkiaSharp/SKPathBoundsHelper | negative arc radii bounded as a chord | `…arc_bounds_negative_radius_counterexample` | bug |
| F8 ✔ [#585](https://github.com/wieslawsoltes/Svg.Skia/issues/585) | ShimSkiaSharp/SKPath | no-point paths return inverted `MaxValue/MinValue` bounds | `SKPath.no_point_path_returns_inverted_sentinel` | bug |
| F9 ✔ [#593](https://github.com/wieslawsoltes/Svg.Skia/issues/593) | Svg.Skia/SkiaModel | out-of-range `SKBlendMode` → `Clear` | `SKBlendMode.s_k_blend_mode_fallback_is_destructive` | bug |
| F10 ✔ [#586](https://github.com/wieslawsoltes/Svg.Skia/issues/586) | ShimSkiaSharp/Editing | `SKPath.Transform` mangles rotated arcs under non-uniform scale (width 1.34 vs 20) | `…rotated_arc_nonuniform_scale_counterexample` | bug |
| F11 ✔ [#590](https://github.com/wieslawsoltes/Svg.Skia/issues/590) | ShimSkiaSharp/Editing | `ReplaceCommands` visits shared nested pictures once per reference; exponential on DAGs | `…replace_commands_double_applies_shared`, `…exponential_on_shared_pictures` | bug + perf |
| F12 ✔ [#594](https://github.com/wieslawsoltes/Svg.Skia/issues/594) | ShimSkiaSharp/SKColorF | `SKColorF → SKColor` truncates (0.5 → 127), no clamping | `SKColorF.trunc_vs_round_counterexample` | bug |
| F13 ✔ [#595](https://github.com/wieslawsoltes/Svg.Skia/issues/595) | Svg.Model/SvgGeometryService | negative `rx`/`ry` become positive (`Math.Abs`) instead of `auto` | `SvgGeometryService.negative_radius_counterexample` | bug |
| F14 ✔ [#597](https://github.com/wieslawsoltes/Svg.Skia/issues/597) | Svg.Model/MaskingService | `clip: rect(10, 90, 90, 10)` → 0×0 but `rect(10 90 90 10)` → 80×80 | `MaskingService.clip_rect_separator_dependent` | bug |
| F15 ✔ [#596](https://github.com/wieslawsoltes/Svg.Skia/issues/596) | Svg.Model/PathingService + SVG lib | `<rect rx="0" ry="5">` rounded (5,5) instead of square | `PathingService.explicit_zero_radius_rounded` | bug |
| F16 [#611](https://github.com/wieslawsoltes/Svg.Skia/issues/611) | Svg.Model/FilterEffectsService | 8-bit linearRGB tables: round-trip error 6, 7 dark codes collapse | `FilterEffectsServiceTables.round_trip_error_bound` | precision |
| F17 [#600](https://github.com/wieslawsoltes/Svg.Skia/issues/600) | Svg.Model/TransformsService | owner-less `em` = 12px (CSS medium is 16px) | `TransformsServiceUnits.em_fallback_at_96ppi` | compat |
| F18 | Svg.Model/GradientMeshService | mesh gradients approximated by a 2-stop linear gradient | `GradientMesh.interior_points_ignored` | limitation |
| F19 ✔ [#606](https://github.com/wieslawsoltes/Svg.Skia/issues/606) | Svg.CodeGen.Skia | `EspaceString` does not escape `\`: SVG text injects C# into generated sources (incl. source generator) | `SkiaCSharpModelExtensions.escape_string_injection` | security |
| F20 [#607](https://github.com/wieslawsoltes/Svg.Skia/issues/607) | Svg.Skia/DocumentFonts | WOFF `originalLength` uncapped: 64-byte font → 2 GiB allocation; `Align4`/output length int overflow | `…woff_table_amplification_unbounded`, `…align4_int_overflow` | memory/security |
| F21 [#608](https://github.com/wieslawsoltes/Svg.Skia/issues/608) | Svg.Skia/SKPictureExtensions | `ToBitmap`/`ToImage` upscales bypass the raster budget | `SKPictureExtensions.upscale_raster_unbounded` | memory |
| F22 ✔ [#598](https://github.com/wieslawsoltes/Svg.Skia/issues/598) | Svg.Custom/ExCssQuery | 4-bit specificity packing: 16 classes beat an id | `ExCssQuery.specificity_class_overflow_equals_id` | bug |
| F23 ✔ [#599](https://github.com/wieslawsoltes/Svg.Skia/issues/599) | Svg.Custom/ExSvgElementOps | `:nth-child`: `2n` → child 1 only, `2n+1` → children 2,4, `-n+2` → none | `ExSvgElementOps.nth_child_misses_tail` | bug |
| F24 ✔ [#591](https://github.com/wieslawsoltes/Svg.Skia/issues/591) | ShimSkiaSharp/SKPath | `AddPolyPathCommand.ToString()` stack overflow (`Points => this`) | `SKPathPolyCommand.inline_poly_tostring_never_terminates` | bug (crash) |
| F25 [#602](https://github.com/wieslawsoltes/Svg.Skia/issues/602) | Svg.Skia/SkiaModel.Caching | every native-cache lookup re-hashes full content; 32-bit revisions admit constructed collisions | `RevisionHashing.repeated_lookup_cost`, `…revision_collision_constructible` | perf |
| F26 [#587](https://github.com/wieslawsoltes/Svg.Skia/issues/587) | Svg.SceneGraph/SvgSceneNodeBoundsService | paint bounds inflated by w/2 miss miter tips | `…half_width_inflation_misses_miter` | bug |
| F27 [#603](https://github.com/wieslawsoltes/Svg.Skia/issues/603) | Svg.Skia caches | clear-all eviction discards the hot set | `BoundedCaches.overflow_discards_working_set` | perf |
| F28 [#609](https://github.com/wieslawsoltes/Svg.Skia/issues/609) | Svg.Custom/SvgDocumentLoadOptions | external resources enabled by default (non-secure mode) | `SvgExternalResourceResolver.default_options_allow_everything` | security posture |
| F29 [#604](https://github.com/wieslawsoltes/Svg.Skia/issues/604) | Svg.Custom/SvgElementAddress | address creation via `IndexOf` is quadratic in sibling count | `SvgElementAddress.create_all_children_quadratic` | perf |
| F30 [#605](https://github.com/wieslawsoltes/Svg.Skia/issues/605) | Svg.Skia/AnimationLayers | depth sort recomputes O(depth) walks per comparison | `SKSvgAnimationLayers.depth_comparator_cost` | perf |
| F31 [#620](https://github.com/wieslawsoltes/Svg.Skia/issues/620) | Svg.SceneGraph/SvgSceneRenderer | `RestoreNode` pops the mask layer under a weaker condition than the save uses; balance relies on an unstated `MaskNode → MaskPaint` invariant | `SvgSceneRendererBracketing.mask_condition_mismatch_unbalances` | hardening |

### Statement-level findings (reproduced at runtime, all under epic #642)

| Issue | Statement(s) | Runtime evidence |
|---|---|---|
| [#635](https://github.com/wieslawsoltes/Svg.Skia/issues/635) | `implnote.PathElementImplementationNotes#2/#7` | `d='M10 10 L20 20 X L90 90'` still draws to (90,90) |
| [#633](https://github.com/wieslawsoltes/Svg.Skia/issues/633) | `text.TextDecorationProperties#2/#3` | underline `DrawPath` recorded after `DrawText` |
| [#639](https://github.com/wieslawsoltes/Svg.Skia/issues/639) | `types.BasicDataTypes#1/#3/#4` | `orient='22.5'` → 225 under de-DE; `orient='45deg'` → 0 |
| [#631](https://github.com/wieslawsoltes/Svg.Skia/issues/631) | `painting.StrokeProperties#7/#8` | `stroke-miterlimit='0.5'` recorded as-is |
| [#629](https://github.com/wieslawsoltes/Svg.Skia/issues/629) | `filters.feConvolveMatrixElement#6/#7` | out-of-range `targetX` still renders the element |
| [#625](https://github.com/wieslawsoltes/Svg.Skia/issues/625), [#626](https://github.com/wieslawsoltes/Svg.Skia/issues/626) | `color.*`, `struct.ExternalResourcesRequired#3–8` | `#ColorProfile` / `#ExternalResourcesRequired` report as supported but are not implemented |
| [#641](https://github.com/wieslawsoltes/Svg.Skia/issues/641) | (RFC 2397, not an SVG statement) | percent-encoded SVG data URL renders the placeholder instead of the image |

Spec-text findings and 30 implementation questions from the spec formalisation: `formal/SPEC_NOTES.md`.

## Issues

| Epic | Children |
|---|---|
| [#613 Geometry and bounds correctness](https://github.com/wieslawsoltes/Svg.Skia/issues/613) | [#583](https://github.com/wieslawsoltes/Svg.Skia/issues/583), [#584](https://github.com/wieslawsoltes/Svg.Skia/issues/584), [#585](https://github.com/wieslawsoltes/Svg.Skia/issues/585), [#586](https://github.com/wieslawsoltes/Svg.Skia/issues/586), [#587](https://github.com/wieslawsoltes/Svg.Skia/issues/587) |
| [#614 Canvas/picture state and the backend rendering contract](https://github.com/wieslawsoltes/Svg.Skia/issues/614) | [#588](https://github.com/wieslawsoltes/Svg.Skia/issues/588), [#589](https://github.com/wieslawsoltes/Svg.Skia/issues/589), [#590](https://github.com/wieslawsoltes/Svg.Skia/issues/590), [#591](https://github.com/wieslawsoltes/Svg.Skia/issues/591), [#592](https://github.com/wieslawsoltes/Svg.Skia/issues/592), [#620](https://github.com/wieslawsoltes/Svg.Skia/issues/620) |
| [#615 SVG/CSS specification conformance](https://github.com/wieslawsoltes/Svg.Skia/issues/615) | [#593](https://github.com/wieslawsoltes/Svg.Skia/issues/593), [#594](https://github.com/wieslawsoltes/Svg.Skia/issues/594), [#595](https://github.com/wieslawsoltes/Svg.Skia/issues/595), [#596](https://github.com/wieslawsoltes/Svg.Skia/issues/596), [#597](https://github.com/wieslawsoltes/Svg.Skia/issues/597), [#598](https://github.com/wieslawsoltes/Svg.Skia/issues/598), [#599](https://github.com/wieslawsoltes/Svg.Skia/issues/599), [#600](https://github.com/wieslawsoltes/Svg.Skia/issues/600) |
| [#616 Performance](https://github.com/wieslawsoltes/Svg.Skia/issues/616) | [#601](https://github.com/wieslawsoltes/Svg.Skia/issues/601), [#602](https://github.com/wieslawsoltes/Svg.Skia/issues/602), [#603](https://github.com/wieslawsoltes/Svg.Skia/issues/603), [#604](https://github.com/wieslawsoltes/Svg.Skia/issues/604), [#605](https://github.com/wieslawsoltes/Svg.Skia/issues/605) |
| [#617 Memory and security hardening](https://github.com/wieslawsoltes/Svg.Skia/issues/617) | [#606](https://github.com/wieslawsoltes/Svg.Skia/issues/606), [#607](https://github.com/wieslawsoltes/Svg.Skia/issues/607), [#608](https://github.com/wieslawsoltes/Svg.Skia/issues/608), [#609](https://github.com/wieslawsoltes/Svg.Skia/issues/609) |
| [#642 SVG 1.1 normative statements not yet met](https://github.com/wieslawsoltes/Svg.Skia/issues/642) | [#621](https://github.com/wieslawsoltes/Svg.Skia/issues/621), [#622](https://github.com/wieslawsoltes/Svg.Skia/issues/622), [#623](https://github.com/wieslawsoltes/Svg.Skia/issues/623), [#624](https://github.com/wieslawsoltes/Svg.Skia/issues/624), [#625](https://github.com/wieslawsoltes/Svg.Skia/issues/625), [#626](https://github.com/wieslawsoltes/Svg.Skia/issues/626), [#627](https://github.com/wieslawsoltes/Svg.Skia/issues/627), [#628](https://github.com/wieslawsoltes/Svg.Skia/issues/628), [#629](https://github.com/wieslawsoltes/Svg.Skia/issues/629), [#630](https://github.com/wieslawsoltes/Svg.Skia/issues/630), [#631](https://github.com/wieslawsoltes/Svg.Skia/issues/631), [#632](https://github.com/wieslawsoltes/Svg.Skia/issues/632), [#633](https://github.com/wieslawsoltes/Svg.Skia/issues/633), [#634](https://github.com/wieslawsoltes/Svg.Skia/issues/634), [#635](https://github.com/wieslawsoltes/Svg.Skia/issues/635), [#636](https://github.com/wieslawsoltes/Svg.Skia/issues/636), [#637](https://github.com/wieslawsoltes/Svg.Skia/issues/637), [#638](https://github.com/wieslawsoltes/Svg.Skia/issues/638), [#639](https://github.com/wieslawsoltes/Svg.Skia/issues/639), [#640](https://github.com/wieslawsoltes/Svg.Skia/issues/640), [#641](https://github.com/wieslawsoltes/Svg.Skia/issues/641) |
| [#618 Formal verification follow-ups](https://github.com/wieslawsoltes/Svg.Skia/issues/618) | [#610](https://github.com/wieslawsoltes/Svg.Skia/issues/610), [#611](https://github.com/wieslawsoltes/Svg.Skia/issues/611), [#612](https://github.com/wieslawsoltes/Svg.Skia/issues/612) |

## Known limitations of this suite

- Models are exact-rational; IEEE behaviour is covered by the explicit `FloatModel`, contracts and runtime replay, not proved for every float path.
- Every file with control flow now has at least one functional law, but one law does not prove a whole file: large files (text layout, scene compiler) are covered by models of selected functions, not by end-to-end refinement proofs. #612 tracks widening them.
- "Proved" in the statement review means a named law formalises the sentence's requirement. For about a dozen text, filter and masking statements the law is at spec level and Svg.Skia's own behaviour is not independently checked. A few laws are thin: raster format sniffing, float32 coordinate spacing, and rendering hints modelled as constants. The dispositions file notes each of these.
- Some statements are classed out of scope or editorial although they are really permissions or umbrella clauses (e.g. conform.ConformingSVGInterpreters#2/#4). The classification is reviewable line by line in `spec_statement_dispositions.json`.
- A few spec claims are proved on worked examples only (xml:space collapsing, class-list split, clock parsing, integer polygon winding) — see `SPEC_NOTES.md`.

## Log

- Analysed FerroUI (`FerroLean`) and ProGPU (`ProGpuLean`) suites; scaffolded `formal/` with the same trust layers.
- Generated `spec_manifest.json` from the W3C SVG 1.1 pages (+ Appendix F/G).
- Backend contract proved (reference semantics, lawful SkiaSharp and template backends, recorder soundness).
- All 209 production files covered; enum/LUT/style-name proofs generated from C# with drift checks.
- Spec subagent delivered 72 modules / 455 laws covering every chapter; merged → 870/870.
- Conformance replay (132 vectors) and corpus invariant run (2240 files) pass; 30 findings, 18 reproduced at runtime.
- Added functional laws for 27 behaviour files previously anchored only by generated enum proofs (paint-order parsing, animation backend resolution, clock values, bidi depth, `var()` depth bound, typeface cache bounds, renderer save/restore balance, CSS filter regions, charnum clamping, hash keys, …) and a depth gate that rejects enum-only anchoring of files with control flow. Renderer bracketing model surfaced F31 (#620).
- Extracted 467 normative SVG 1.1 statements and dispositioned all of them (208 proved, 182 out of scope, 77 unsupported). The subagent wrote 40+ new spec modules citing statement ids. I reproduced 7 code-vs-spec bugs at runtime and filed 21 issues under epic #642.

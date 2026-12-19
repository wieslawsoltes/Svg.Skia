# SvgSkiaLean — Live Progress Report

> Live tracking file for the Lean 4 formal verification effort on Svg.Skia.
> Branch: `claude/funny-maxwell-txpf9c`. Regenerate the numbers with
> `python3 formal/tools/verify.py --all`.

## Status

| Track | Status | Result |
|---|---|---|
| Scaffold (`lakefile`, strict flags, Audit, generated index/registry) | ✅ done | Lean 4.36.0, zero Lake packages, `warningAsError`, co-located name-checked law registry |
| Core models | ✅ done | exact `Rat` geometry, affine matrices, colors/premultiplied, IEEE special values, versioned caches |
| W3C SVG 1.1 spec (all 23 chapters + Appendix F/G) | ✅ done | **870/870** catalog ids (515 sections, 80 elements, 61 properties, 214 attributes) and **467/467** normative sentences each formalised by a universally quantified `.spec` law citing the sentence id; 926 `.spec` laws |
| Backend-agnostic rendering contract | ✅ done | `RenderBackend`/`LawfulRenderBackend`, reference semantics, lawful SkiaSharp backend, a lawful non-SkiaSharp parallel-stack backend (GPU/PDF style), and their proved agreement (`CrossBackend.flattened_agrees_with_skia`) |
| Implementation proofs (7 units) | ✅ done | **346/346** production files after splitting 29 large files into partial-class parts (`Name.PartNN.cs`, code moved verbatim); 317 with functional laws, 29 declaration-only enum files |
| Method-level coverage | ✅ done | **3671/3671** non-trivial methods (100%) in **283/283** files are covered by a law anchored to their own line range (Roslyn inventory; a law counts when it overlaps ≥ 50% of the method and is at most twice its length + 10 lines). Gate: `check_method_coverage.py` (fresh inventory + per-family ratchet in `method_coverage_baseline.json`) |
| Roslyn tooling | ✅ extracted | Shared [LeanTesting](https://github.com/wieslawsoltes/LeanTesting) repository, consumed as release 0.2.0: the `Soltes.LeanTesting.Tool` .NET tool (`.config/dotnet-tools.json`, run as `dotnet leantesting`), the `Soltes.LeanTesting.Xunit` NuGet package, and the Lean package via Lake (`git` + `subDir = "lean"`, pinned to the release commit). It provides: `LeanTesting.CodeAnalysis` + the `leantesting` tool (inventory, coverage in Markdown/JSON/Cobertura/lcov/SARIF, ratchet gate, contracts, split, remap-anchors; configured by `/leantesting.json`), `LeanTesting.Analyzers` (`[LeanLaw]` checks LT0001/LT0002, uncovered-method LT0003, generated `LeanLaws` catalog), `LeanTesting.Xunit`/`.V3` (`[LeanVectors]`, `[VerifiesLaw]`, `LeanAssert`, Lean-oracle differential tests) and the Lean package (`LawEntry`, the kernel auditor `Audit.lean` now calls, oracle server, vector export). The in-repo `formal/tools/dotnet` was removed |
| Implementation proof depth | ✅ done | 180 files carry hand-written or table-derived functional laws; the other 29 are declaration-only enum files (no control flow), checked by the depth gate in `check_codebase_coverage.py` |
| Per-statement W3C review — spec axis | ✅ done | **467/467** normative sentences (must/shall/should/required/is an error) have a `.spec` law citing the exact sentence id, and every sentence has at least one *quantified* one (a theorem over all inputs of a reference model, not a closed example; `Audit.lean` records `quantified`, the gate enforces it) |
| Per-statement W3C review — implementation axis | ✅ every sentence dispositioned | **217 implemented**: an `.impl`/`.backend` law anchored to the C# code that meets the sentence cites its id (and a source contract pins the modelled tokens); **60 Chrome-aligned deviations**: Svg.Skia deliberately does what Chrome does where Chrome departs from the SVG 1.1 sentence (AGENTS.md: prefer Chrome alignment). Each records the Chrome behaviour checked over HTTP, an issue, and `.impl` laws proving what Svg.Skia does; they are never counted as met; **0 unsupported**; **190 out of scope** for the core/rendering libraries (DOM API, scripting, viewer UI, network, authoring, DTD, editorial — each with a reason). Gate: `check_spec_statements.py` |
| Spec fixes in this PR | ✅ done | 38 sentences moved from unsupported to implemented by C# fixes with tests and proofs (below); 9 issues fixed or partly fixed |
| Performance & memory proofs | ✅ done | 20 `.perf` + 16 `.memory` laws |
| Tooling / gates / CI | ✅ done | `verify.py`, 4 generators with drift checks, 7 gates, `.github/workflows/lean-formal-verification.yml` |
| Conformance vectors + C# replay | ✅ done | 132 vectors in 8 families replayed by `LeanConformanceTests` (all pass) |
| W3C + resvg corpus validation | ✅ done | 2103/2103 in-scope tests map to proved groups; invariant run over 2240 files (below) |
| GitHub epics & issues | ✅ filed | 7 epics, 79 child issues (see "Issues"); 28 epic items checked off as fixed by this PR |

**Totals:** 8516 kernel-audited laws (7153 impl, 949 spec, 158 backend, 173 perf, 83 memory) backed by 31299 theorems,
0 `sorry`, only `propext`/`Classical.choice`/`Quot.sound`; `leanchecker --fresh SvgSkiaLean` replay passes; 1075 proof
files, all ≤ 300 lines (generated tables ≤ 600); 439 source contracts; 348/348 production files covered, and 3690/3690
methods with branches covered by a quantified law.

## Layout recap

```
formal/
  SvgSkiaLean/Core      shared exact models (Rat, Geometry, Affine, Color, FloatModel, Versioned)
  SvgSkiaLean/Spec      W3C SVG 1.1, one directory per chapter (Types, Coords, Paths, …, Implnote, Conform)
  SvgSkiaLean/Backend   Commands, CanvasState, Interface, Compositing, CrossBackend, SkiaSharp/, Template/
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
| F1 ✔ [#592](https://github.com/wieslawsoltes/Svg.Skia/issues/592) *fixed in this PR* | ShimSkiaSharp/SKMatrix | `Equals`/`IsIdentity` ignore `Persp0..2` | `SKMatrix.equals_ignores_perspective` | bug |
| F2 ✔ [#601](https://github.com/wieslawsoltes/Svg.Skia/issues/601) *fixed in this PR* | ShimSkiaSharp/SKMatrix | additive `GetHashCode` collides for `rotate(θ)`/`rotate(-θ)`, `scale(a,b)`/`scale(b,a)` | `SKMatrix.hash_rotation_pair_collides` | perf |
| F3 ✔ *fixed in this PR* | ShimSkiaSharp/SKMatrix | `Equals` not reflexive for NaN components | `SKMatrix.equals_not_reflexive_with_nan` | bug |
| F4 ✔ [#588](https://github.com/wieslawsoltes/Svg.Skia/issues/588) *fixed in this PR* | Svg.Skia/SkiaModel | `Draw(SKPicture, SKCanvas)` / uncached nested `DrawPicture` replay without save/restoreToCount: extra `Restore` pops the host's save, open saves leak matrices; cached path is guarded | `CanvasState.inline_unbalanced_corrupts_host`, `…leaks_matrix` | bug |
| F5 ✔ [#589](https://github.com/wieslawsoltes/Svg.Skia/issues/589) *fixed in this PR* | ShimSkiaSharp/SKPictureRecorder | `EndRecording` keeps unclosed `Save`s | `SKCanvas.end_recording_keeps_open_saves` | bug |
| F6 ✔ [#583](https://github.com/wieslawsoltes/Svg.Skia/issues/583) *fixed in this PR* | ShimSkiaSharp/SKPathBoundsHelper | rotated elliptical arc bounds wrong (only quarter angles tested) | `…arc_bounds_quarter_candidates_miss_rotated_extrema` | bug |
| F7 ✔ [#584](https://github.com/wieslawsoltes/Svg.Skia/issues/584) *fixed in this PR* | ShimSkiaSharp/SKPathBoundsHelper | negative arc radii bounded as a chord | `…arc_bounds_negative_radius_counterexample` | bug |
| F8 ✔ [#585](https://github.com/wieslawsoltes/Svg.Skia/issues/585) *fixed in this PR* | ShimSkiaSharp/SKPath | no-point paths return inverted `MaxValue/MinValue` bounds | `SKPath.no_point_path_returns_inverted_sentinel` | bug |
| F9 ✔ [#593](https://github.com/wieslawsoltes/Svg.Skia/issues/593) *fixed in this PR* | Svg.Skia/SkiaModel | out-of-range `SKBlendMode` → `Clear` | `SKBlendMode.s_k_blend_mode_fallback_is_destructive` | bug |
| F10 ✔ [#586](https://github.com/wieslawsoltes/Svg.Skia/issues/586) *fixed in this PR* | ShimSkiaSharp/Editing | `SKPath.Transform` mangles rotated arcs under non-uniform scale (width 1.34 vs 20) | `…rotated_arc_nonuniform_scale_counterexample` | bug |
| F11 ✔ [#590](https://github.com/wieslawsoltes/Svg.Skia/issues/590) *fixed in this PR* | ShimSkiaSharp/Editing | `ReplaceCommands` visits shared nested pictures once per reference; exponential on DAGs | `…replace_commands_double_applies_shared`, `…exponential_on_shared_pictures` | bug + perf |
| F12 ✔ [#594](https://github.com/wieslawsoltes/Svg.Skia/issues/594) *fixed in this PR* | ShimSkiaSharp/SKColorF | `SKColorF → SKColor` truncates (0.5 → 127), no clamping | `SKColorF.trunc_vs_round_counterexample` | bug |
| F13 ✔ [#595](https://github.com/wieslawsoltes/Svg.Skia/issues/595) *fixed in this PR* | Svg.Model/SvgGeometryService | negative `rx`/`ry` become positive (`Math.Abs`) instead of `auto` | `SvgGeometryService.negative_radius_counterexample` | bug |
| F14 ✔ [#597](https://github.com/wieslawsoltes/Svg.Skia/issues/597) *fixed in this PR* | Svg.Model/MaskingService | `clip: rect(10, 90, 90, 10)` → 0×0 but `rect(10 90 90 10)` → 80×80 | `MaskingService.clip_rect_separator_dependent` | bug |
| F15 ✔ [#596](https://github.com/wieslawsoltes/Svg.Skia/issues/596) *fixed in this PR* | Svg.Model/PathingService + SVG lib | `<rect rx="0" ry="5">` rounded (5,5) instead of square | `PathingService.explicit_zero_radius_rounded` | bug |
| F16 [#611](https://github.com/wieslawsoltes/Svg.Skia/issues/611) *fixed in this PR* | Svg.Model/FilterEffectsService | 8-bit linearRGB tables: round-trip error 6, 7 dark codes collapse | `FilterEffectsServiceTables.round_trip_error_bound` | precision |
| F17 [#600](https://github.com/wieslawsoltes/Svg.Skia/issues/600), [#655](https://github.com/wieslawsoltes/Svg.Skia/issues/655), [#656](https://github.com/wieslawsoltes/Svg.Skia/issues/656), [#657](https://github.com/wieslawsoltes/Svg.Skia/issues/657), [#658](https://github.com/wieslawsoltes/Svg.Skia/issues/658) | Svg.Model/TransformsService | owner-less `em` = 12px (CSS medium is 16px) — *#600 fixed in this PR* | `TransformsServiceUnits.em_fallback_at_96ppi` | compat |
| F18 *kept by decision* | Svg.Model/GradientMeshService | mesh gradients approximated by a 2-stop linear gradient. `meshgradient` is in neither SVG 1.1 nor the final SVG 2, and Chrome draws nothing for it; the approximation is kept as an extension, so no existing document loses its paint | `GradientMesh.interior_points_ignored` | limitation (out of SVG 1.1 scope) |
| F19 ✔ [#606](https://github.com/wieslawsoltes/Svg.Skia/issues/606) *fixed in this PR* | Svg.CodeGen.Skia | `EspaceString` does not escape `\`: SVG text injects C# into generated sources (incl. source generator) | `SkiaCSharpModelExtensions.escape_string_injection` | security |
| F20 [#607](https://github.com/wieslawsoltes/Svg.Skia/issues/607) *fixed in this PR* | Svg.Skia/DocumentFonts | WOFF `originalLength` uncapped: 64-byte font → 2 GiB allocation; `Align4`/output length int overflow | `…woff_table_amplification_unbounded`, `…align4_int_overflow` | memory/security |
| F21 [#608](https://github.com/wieslawsoltes/Svg.Skia/issues/608) *fixed in this PR* | Svg.Skia/SKPictureExtensions | `ToBitmap`/`ToImage` upscales bypass the raster budget | `SKPictureExtensions.upscale_raster_unbounded` | memory |
| F22 ✔ [#598](https://github.com/wieslawsoltes/Svg.Skia/issues/598) *fixed in this PR* | Svg.Custom/ExCssQuery | 4-bit specificity packing: 16 classes beat an id | `ExCssQuery.specificity_class_overflow_equals_id` | bug |
| F23 ✔ [#599](https://github.com/wieslawsoltes/Svg.Skia/issues/599) *fixed in this PR* | Svg.Custom/ExSvgElementOps | `:nth-child`: `2n` → child 1 only, `2n+1` → children 2,4, `-n+2` → none | `ExSvgElementOps.nth_child_misses_tail` | bug |
| F24 ✔ [#591](https://github.com/wieslawsoltes/Svg.Skia/issues/591) *fixed in this PR* | ShimSkiaSharp/SKPath | `AddPolyPathCommand.ToString()` stack overflow (`Points => this`) | `SKPathPolyCommand.inline_poly_tostring_never_terminates` | bug (crash) |
| F25 [#602](https://github.com/wieslawsoltes/Svg.Skia/issues/602) *fixed in this PR* | Svg.Skia/SkiaModel.Caching | every native-cache lookup re-hashes full content; 32-bit revisions admit constructed collisions | `RevisionHashing.repeated_lookup_cost`, `…revision_collision_constructible` | perf |
| F26 [#587](https://github.com/wieslawsoltes/Svg.Skia/issues/587) *fixed in this PR* | Svg.SceneGraph/SvgSceneNodeBoundsService | paint bounds inflated by w/2 miss miter tips | `…half_width_inflation_misses_miter` | bug |
| F27 [#603](https://github.com/wieslawsoltes/Svg.Skia/issues/603) *fixed in this PR* | Svg.Skia caches | clear-all eviction discards the hot set | `BoundedCaches.overflow_discards_working_set` | perf |
| F28 [#609](https://github.com/wieslawsoltes/Svg.Skia/issues/609) *fixed in this PR* | Svg.Custom/SvgDocumentLoadOptions | external resources enabled by default (non-secure mode) | `SvgExternalResourceResolver.default_options_allow_everything` | security posture |
| F29 [#604](https://github.com/wieslawsoltes/Svg.Skia/issues/604) *fixed in this PR* | Svg.Custom/SvgElementAddress | address creation via `IndexOf` is quadratic in sibling count | `SvgElementAddress.create_all_children_quadratic` | perf |
| F30 [#605](https://github.com/wieslawsoltes/Svg.Skia/issues/605) *fixed in this PR* | Svg.Skia/AnimationLayers | depth sort recomputes O(depth) walks per comparison | `SKSvgAnimationLayers.depth_comparator_cost` | perf |
| F31 [#620](https://github.com/wieslawsoltes/Svg.Skia/issues/620) *fixed in this PR* | Svg.SceneGraph/SvgSceneRenderer | `RestoreNode` pops the mask layer under a weaker condition than the save uses; balance relies on an unstated `MaskNode → MaskPaint` invariant | `SvgSceneRendererBracketing.mask_condition_mismatch_unbalances` | hardening |

### Statement-level findings (reproduced at runtime, all under epic #642; rows marked *fixed* are resolved by this PR)

| Issue | Statement(s) | Runtime evidence |
|---|---|---|
| [#635](https://github.com/wieslawsoltes/Svg.Skia/issues/635) *partly fixed* | `implnote.PathElementImplementationNotes#2/#7` | `d='M10 10 L20 20 X L90 90'` still draws to (90,90) |
| [#633](https://github.com/wieslawsoltes/Svg.Skia/issues/633) *fixed* | `text.TextDecorationProperties#2/#3` | underline `DrawPath` recorded after `DrawText` |
| [#639](https://github.com/wieslawsoltes/Svg.Skia/issues/639) *partly fixed* | `types.BasicDataTypes#1/#3/#4` | `orient='22.5'` → 225 under de-DE; `orient='45deg'` → 0 |
| [#631](https://github.com/wieslawsoltes/Svg.Skia/issues/631) *fixed* | `painting.StrokeProperties#7/#8` | `stroke-miterlimit='0.5'` recorded as-is |
| [#629](https://github.com/wieslawsoltes/Svg.Skia/issues/629) *partly fixed* | `filters.feConvolveMatrixElement#6/#7` | out-of-range `targetX` still renders the element |
| [#625](https://github.com/wieslawsoltes/Svg.Skia/issues/625), [#626](https://github.com/wieslawsoltes/Svg.Skia/issues/626) | `color.*`, `struct.ExternalResourcesRequired#3–8` | `#ColorProfile` / `#ExternalResourcesRequired` report as supported but are not implemented |
| [#641](https://github.com/wieslawsoltes/Svg.Skia/issues/641) *fixed* | (RFC 2397, not an SVG statement) | percent-encoded SVG data URL renders the placeholder instead of the image |
| [#645](https://github.com/wieslawsoltes/Svg.Skia/issues/645), [#646](https://github.com/wieslawsoltes/Svg.Skia/issues/646), [#647](https://github.com/wieslawsoltes/Svg.Skia/issues/647) | `coords.PreserveAspectRatioAttribute#4`, `coords.ViewBoxAttribute#1/#2` | `preserveAspectRatio="3"` accepted; tab-separated viewBox dropped; negative viewBox width mirrors |
| [#643](https://github.com/wieslawsoltes/Svg.Skia/issues/643)–[#644](https://github.com/wieslawsoltes/Svg.Skia/issues/644), [#648](https://github.com/wieslawsoltes/Svg.Skia/issues/648)–[#654](https://github.com/wieslawsoltes/Svg.Skia/issues/654) | animation base values / attributeType, mask gamma / size, rounded-rect dash start, stopless gradients, objectBoundingBox focal clamp, nested textLength, whitespace glyphs | code review against the formal model (not yet reproduced at runtime) |

Spec-text findings and 30 implementation questions from the spec formalisation: `formal/SPEC_NOTES.md`.

## Implementation fixes in this PR (spec sentence → C# change → proof)

| Sentence(s) | Change | Lean law(s) | Tests |
|---|---|---|---|
| `implnote.PathElementImplementationNotes#2/#7`, `paths.PathDataMovetoCommands#1`, `paths.PathDataBNF#1` | `SvgPathBuilder.Parse` renders up to (not including) the command with the first error: `CountValidSegments` (no initial moveto, unknown letters, incomplete groups, bad arc flags, numbers after `Z`); CSS `path("…")` is unwrapped by the converter | `SvgPathBuilderErrorPrefix.stop_ignores_rest`, `must_start_with_move_to`, `…Monotone.count_monotone`, `SvgPathBuilderNumberScan.scan_digits_maximal` | `SvgPathBuilderErrorProcessingTests`; W3C `paths-data-20-f` and resvg arc-flag fixtures match their references |
| `painting.StrokeProperties#7/#8` (#631) | `stroke-miterlimit` < 1 is ignored; the inherited/initial value applies | `SvgSceneStrokeMiterLimit.resolved_is_valid`, `invalid_declaration_ignored` | `SpecErrorProcessingTests` |
| `filters.feConvolveMatrixElement#3/#6/#7` (#629, partly) | non-integer `order` and out-of-range `targetX/Y` put the primitive in error instead of being truncated/clamped | `SvgSceneConvolveMatrixValidation.offset_inside_kernel`, `out_of_range_target_is_error` | `SpecErrorProcessingTests`; resvg `targetX=3`/`targetX=-1` now match |
| `conform.ConformingSVGViewers#10` (#627) | zlib-wrapped and raw deflate SVG streams are decoded besides gzip | `SvgServiceDecoding.zlib_header_well_formed`, `gzip_never_zlib` | `SvgServiceEncodingTests` |
| RFC 2397 (#641) | non-base64 `data:` URLs are percent-decoded | `SvgServiceDecoding.decode_encode` | `SvgServiceEncodingTests`, `DataUrlImageTests` |
| `types.BasicDataTypes#3/#4` (#639, partly) | marker `orient` accepts `deg/grad/rad/turn`, culture-invariant (new `Svg.Custom` converter) | `SvgOrientAngleParse.grad_suffix`, `unit_conversions` | `SvgOrientConverterTests`; resvg `orient=1.5rad` now matches |
| `text.GlyphOrientation#4` (#632, partly) | `glyph-orientation-vertical` rounds to 0/90/180/270 | `SvgSceneGlyphOrientationRounding.closest_multiple`, `result_permitted` | `GlyphOrientationRoundingTests` |
| `text.TextDecorationProperties#2/#3` (#633) | underline/overline are painted before the glyphs, line-through after, independent of `paint-order` (matches resvg) | `SvgSceneTextDecorationOrder.under_decorations_before_glyphs`, `each_decoration_drawn_once` | `SvgTextPaintOrderTests` (updated) |
| `coords.ViewBoxAttribute#1/#2` (#646, #647) | viewBox lists split on every SVG whitespace character; negative sizes are rejected (Svg.Custom converter override) | `SvgViewBox.tokens_separator_invariant`, `negative_size_rejected` | `SpecConformanceBatch2Tests` |
| `coords.PreserveAspectRatioAttribute#4` (#645) | `<align>` must be one of the ten keywords (no numeric / flag-combined enum values) | `SvgAspectRatioConverter.accepted_only_keywords` | `SpecConformanceBatch2Tests` |
| `pservers.GradientStops#1` (#651) | a gradient chain without stops paints as `none`, without the `url()` fallback (matches Chrome; resvg paints the fallback) | `SvgSceneGradientNoStops.no_stops_paints_none` | `SpecConformanceBatch2Tests` |
| `shapes.RectElement#1`, `shapes.EllipseElement#1` (#595) | negative `rx`/`ry` behave as `auto` (SVG 2, browsers) instead of `Math.Abs` | `SvgGeometryService.impl_radii_eq_spec` (counterexample replaced), `ellipse_negative_radius_auto` | `SpecConformanceBatch2Tests` |
| `masking.Masking#3` (#649) | a mask region with zero/negative size masks the element out | `SvgSceneMaskRegion.empty_region_hides_element` | `MaskRegionSizeTests` |
| `animate.TimingAttributes#2/#3` (#622) | `dur ≤ 0` behaves as absent, `repeatCount ≤ 0` as the default (verified against Chrome) | `SvgAnimationTimingValidity.invalid_duration_is_absent`, `invalid_repeat_count_default` | `SvgAnimationControllerTests` |
| `animate.ValueAttributes#1–#9`, `animate.AnimateMotionElement#2/#3` (#621, partly) | invalid `keyTimes`/`keySplines`/`keyPoints` disable the animation (verified against Chrome) | `SvgAnimationValueValidation.key_times_valid_spec`, `key_splines_valid_spec`, `invalid_disables` | `SvgAnimationValueValidationTests` |
| `text.SpacingProperties#1` (#632, partly) | the SVG 1.1 `kerning` property controls the HarfBuzz `kern` feature (`auto` on, a length off) | `PaintingServiceSvgKerning.length_disables_auto_kerning` | `SvgKerningPropertyTests`; resvg `text/kerning/*` now match |
| `filters.feColorMatrixElement` (#655) | the `matrix` translation column is passed normalised (it was multiplied by 255, saturating every fractional offset); matches Chrome | `SvgSceneFilterContextColorMatrix.matrix_values_verbatim`, `translation_domain_consistent` | `ColorMatrixTranslationTests`; resvg `feColorMatrix` fixtures 4.56% → 1.10% error |
| `filters.CommonAttributes` `in` default (#656) | a first-primitive `feMerge` resolves `feMergeNode` without `in` to SourceGraphic (matches Chrome) | `SvgSceneFilterContextMerge.first_merge_node_reads_source_graphic` | `FeMergeDefaultInputTests` |
| `text.TextLayoutIntroduction` (#657) | runs without fill and stroke advance the text position on the fallback text paths (`rotate`, spacing + decorations); matches Chrome | `SvgSceneTextCompilerNodeTraversal.invisible_text_advances` | `InvisibleTextAdvanceTests` |
| `types.BasicDataTypes` `<angle>` (#658) | the CSS angle validator recognises `grad` before `rad`, so `hue-rotate(200grad)` / `hsl(100grad …)` are no longer dropped | `SvgComputedStyleValidators.grad_not_read_as_rad` | `CssAngleUnitTests` |
| CSS Values 4 `<position>` (#659) | `shape-inside` circle/ellipse centres accept keyword pairs in either order (`at top right` = `at right top`) | `SvgSceneTextCompilerCssShapeReferences.center_keyword_order_independent` | `TryCreateTextContentMetrics_CircleCenterKeywordsAreOrderIndependent` |
| CSS Shapes `inset()` (#661) | `clip-path: inset(… round …)` rounds the corners (border-radius expansion and overflow scaling) instead of clipping square | `SvgSceneClipCompilerShapes.rounded_inset_keeps_radii` | `CssBasicShapeClipPathTests.InsetRound_*` |
| `property.clip-rule` (#662) | a clip child's own `clip-rule` wins over the `<clipPath>`'s (inherited property; matches Chrome) | `SvgSceneClipCompilerElements.child_rule_wins` | `ClipRule_ChildValueWinsOverClipPathValue` |
| CSS Values 4 `<position>` in `clip-path` (#663) | `circle()`/`ellipse()` centres accept keywords, one-value and edge-offset forms instead of dropping the clip | `SvgSceneClipCompilerPositions.center_keyword` | `CssBasicShapeClipPathTests.CirclePosition_*` |
| UAX #9 L2 (#664) | bidi reordering reverses only down to the lowest odd level, so LTR lines with LRE/LRI embeddings keep their order | `SvgTextBidiAlgorithm.even_levels_keep_order` | `BidiReorderingTests` |
| UAX #14 LB26/LB27 (#665) | Hangul syllables are classed as LV/LVT before the CJK ranges, so syllable + trailing jamo no longer breaks | `SvgTextBoundaryClasses.hangul_syllables_classified` | `HangulLineBreakTests` |
| SVG 1.1 conformance — compressed references (#666) | remote `.svgz` served as `image/svg+xml` with gzip content is decompressed (payload sniffing) | `SvgServiceReferenceIdentity.remote_svgz_with_svg_mime_decompressed` | probe (HttpListener) |
| Path editing (#586) | `SKPath.Transform` maps rotated arc ellipses exactly under non-uniform/mirrored scale (closed-form SVD) | `ShimPictureEditing.axis_aligned_arc_exact` | `PathArcTransformTests` |
| Selectors 3 §6.6.7, Selectors 4 §4.3 (#667) | `:not(X)` (ExCSS `NotSelector`) filters out what `X` matches over the whole tree instead of throwing and dropping the rule; compound, complex, chained and list forms | `ExCssQuerySelectors.not_excludes_inner`, `not_keeps_unmatched`, `double_negation_composes` | `CssSelectorConformanceTests.NotSelectors_MatchCssSemantics` (Chrome-checked) |
| `styling.ReferencingExternalStyleSheets`, HTML §4.6.7.1 (#668) | alternate style sheets (`rel="alternate stylesheet"`, `alternate="yes"`) are skipped; XHTML-namespace `<style>`/`<link>` are applied | `SvgCompatibilityLinkedStylesheets.alternate_stylesheet_skipped`, `alternate_pi_skipped`, `xhtml_link_recognised` | `OpenPath_DiscoversStylesheetsLikeBrowsers` (Chrome over HTTP) |
| Security hardening (#669) | legacy `SvgDocument.Open(XmlReader)` honours `DisableDtdProcessing` like the compatibility loader | `SvgDocumentLoadingCore.legacy_reader_never_parses_when_disabled` | `LegacyOpenXmlReader_HonorsDisableDtdProcessing` |
| `painting.StrokeProperties#1` (#650) | rounded rects are replayed from `(x + rx, y)` clockwise (SkiaSharp start index 0, in the renderer and in generated code), so dashes start where SVG 1.1 §9.2's outline starts | `SkiaModelRoundRectStart.replay_starts_at_svg_start`, `first_dash_on_top_edge` | `SpecBatch3Tests.RoundedRectDash_StartsAtTopEdgeAfterCorner` (Chrome: same 20px dash box) |
| `coords.PreserveAspectRatioAttribute#2` (#628) | `<image preserveAspectRatio="defer …">` of SVG content uses the referenced root's own value; raster images ignore `defer` | `SvgSceneImageAspectDefer.defer_uses_referenced`, `defer_none_uses_root_meet` | `SpecBatch3Tests.ImageDefer_UsesReferencedSvgAspectRatio` (4 Chrome-checked combinations) |
| CSS Images 3 / SVG 2 `image-rendering` (#670) | `pixelated` and `crisp-edges` scale raster images with nearest-neighbour sampling; the property is now an inherited computed property | `SvgSceneImageRendering.pixelated_is_nearest`, `inherited_from_ancestor` | `SpecBatch3Tests.ImageRendering_PixelatedUsesNearestNeighbour` (6 Chrome-checked cases) |
| SVG 1.1 §19.5 base values changed during animation (#643) | A script handler that mutates the DOM now rebuilds the animation bindings, so `to`/`by`/additive animations run on the base value the script wrote (before: the old one) | `SKSvgScriptBaseValueRefresh.mutated_handler_reads_new_base`, `to_frame_uses_new_base`, `refresh_keeps_timing` | `SpecBatch5Tests.ScriptBaseValueChange_FeedsRunningToAnimation`, `DomBaseValueChange_FeedsToAnimationAfterSourceRefresh` |
| SVG 1.1 §4.2 angle units in style sheets (#639) | In a style sheet or `style` attribute, `glyph-orientation-vertical` units are case-insensitive (`90DEG`, `100Grad`); presentation attributes and marker `orient` keep lower-case units (Chrome rejects `orient="45DEG"` too) | `SvgAngleUnitCase.css_upper_deg`, `css_mixed_grad`, `attribute_upper_not_recognised` | `SpecBatch5Tests.GlyphOrientation_StyleUnitsAreCaseInsensitive`, `GlyphOrientation_AttributeUnitsStayLowerCase` |
| SVG 1.1 §19.2.9/19.2.12/19.2.13 illegal animation values (#621) | An `animate`/`set`/`animateMotion` with an illegal value (bad length/number/paint/enum, unknown `visibility`/`display` keyword, malformed path data, malformed motion pair) is ignored, so the base value shows, as in Chrome | `SvgAnimationValueLegality.any_illegal_disables`, `set_illegal_to_disabled`, `malformed_pair_no_points`, `path_needs_moveto` | `SpecBatch6Tests` (24 cases, all compared with Chrome) |
| `styling.SVGUseOfCSS#1`, `conform.ConformingSVGViewers#25` (#598, #599) | selector specificity saturates per 4-bit field (ids always dominate); `:nth-child`/`:nth-last-child` test `a·k+b` membership | `ExCssQuery.ids_dominate`, `ExSvgElementOps.matches_every_member` (counterexamples replaced) | `CssSelectorConformanceTests` |

## Issues

| Epic | Children |
|---|---|
| [#613 Geometry and bounds correctness](https://github.com/wieslawsoltes/Svg.Skia/issues/613) | [#583](https://github.com/wieslawsoltes/Svg.Skia/issues/583), [#584](https://github.com/wieslawsoltes/Svg.Skia/issues/584), [#585](https://github.com/wieslawsoltes/Svg.Skia/issues/585), [#586](https://github.com/wieslawsoltes/Svg.Skia/issues/586), [#587](https://github.com/wieslawsoltes/Svg.Skia/issues/587) |
| [#614 Canvas/picture state and the backend rendering contract](https://github.com/wieslawsoltes/Svg.Skia/issues/614) | [#588](https://github.com/wieslawsoltes/Svg.Skia/issues/588), [#589](https://github.com/wieslawsoltes/Svg.Skia/issues/589), [#590](https://github.com/wieslawsoltes/Svg.Skia/issues/590), [#591](https://github.com/wieslawsoltes/Svg.Skia/issues/591), [#592](https://github.com/wieslawsoltes/Svg.Skia/issues/592), [#620](https://github.com/wieslawsoltes/Svg.Skia/issues/620) |
| [#615 SVG/CSS specification conformance](https://github.com/wieslawsoltes/Svg.Skia/issues/615) | [#593](https://github.com/wieslawsoltes/Svg.Skia/issues/593), [#594](https://github.com/wieslawsoltes/Svg.Skia/issues/594), [#595](https://github.com/wieslawsoltes/Svg.Skia/issues/595), [#596](https://github.com/wieslawsoltes/Svg.Skia/issues/596), [#597](https://github.com/wieslawsoltes/Svg.Skia/issues/597), [#598](https://github.com/wieslawsoltes/Svg.Skia/issues/598), [#599](https://github.com/wieslawsoltes/Svg.Skia/issues/599), [#600](https://github.com/wieslawsoltes/Svg.Skia/issues/600), [#655](https://github.com/wieslawsoltes/Svg.Skia/issues/655), [#656](https://github.com/wieslawsoltes/Svg.Skia/issues/656), [#657](https://github.com/wieslawsoltes/Svg.Skia/issues/657), [#658](https://github.com/wieslawsoltes/Svg.Skia/issues/658), [#659](https://github.com/wieslawsoltes/Svg.Skia/issues/659), [#661](https://github.com/wieslawsoltes/Svg.Skia/issues/661), [#662](https://github.com/wieslawsoltes/Svg.Skia/issues/662), [#663](https://github.com/wieslawsoltes/Svg.Skia/issues/663), [#664](https://github.com/wieslawsoltes/Svg.Skia/issues/664), [#665](https://github.com/wieslawsoltes/Svg.Skia/issues/665), [#666](https://github.com/wieslawsoltes/Svg.Skia/issues/666), [#667](https://github.com/wieslawsoltes/Svg.Skia/issues/667), [#668](https://github.com/wieslawsoltes/Svg.Skia/issues/668), [#671](https://github.com/wieslawsoltes/Svg.Skia/issues/671), [#672](https://github.com/wieslawsoltes/Svg.Skia/issues/672) |
| [#616 Performance](https://github.com/wieslawsoltes/Svg.Skia/issues/616) | [#601](https://github.com/wieslawsoltes/Svg.Skia/issues/601), [#602](https://github.com/wieslawsoltes/Svg.Skia/issues/602), [#603](https://github.com/wieslawsoltes/Svg.Skia/issues/603), [#604](https://github.com/wieslawsoltes/Svg.Skia/issues/604), [#605](https://github.com/wieslawsoltes/Svg.Skia/issues/605), [#660](https://github.com/wieslawsoltes/Svg.Skia/issues/660) |
| [#617 Memory and security hardening](https://github.com/wieslawsoltes/Svg.Skia/issues/617) | [#606](https://github.com/wieslawsoltes/Svg.Skia/issues/606), [#607](https://github.com/wieslawsoltes/Svg.Skia/issues/607), [#608](https://github.com/wieslawsoltes/Svg.Skia/issues/608), [#609](https://github.com/wieslawsoltes/Svg.Skia/issues/609), [#669](https://github.com/wieslawsoltes/Svg.Skia/issues/669) |
| [#642 SVG 1.1 normative statements not yet met](https://github.com/wieslawsoltes/Svg.Skia/issues/642) | [#621](https://github.com/wieslawsoltes/Svg.Skia/issues/621), [#622](https://github.com/wieslawsoltes/Svg.Skia/issues/622), [#623](https://github.com/wieslawsoltes/Svg.Skia/issues/623), [#624](https://github.com/wieslawsoltes/Svg.Skia/issues/624), [#625](https://github.com/wieslawsoltes/Svg.Skia/issues/625), [#626](https://github.com/wieslawsoltes/Svg.Skia/issues/626), [#627](https://github.com/wieslawsoltes/Svg.Skia/issues/627), [#628](https://github.com/wieslawsoltes/Svg.Skia/issues/628), [#629](https://github.com/wieslawsoltes/Svg.Skia/issues/629), [#630](https://github.com/wieslawsoltes/Svg.Skia/issues/630), [#631](https://github.com/wieslawsoltes/Svg.Skia/issues/631), [#632](https://github.com/wieslawsoltes/Svg.Skia/issues/632), [#633](https://github.com/wieslawsoltes/Svg.Skia/issues/633), [#634](https://github.com/wieslawsoltes/Svg.Skia/issues/634), [#635](https://github.com/wieslawsoltes/Svg.Skia/issues/635), [#636](https://github.com/wieslawsoltes/Svg.Skia/issues/636), [#637](https://github.com/wieslawsoltes/Svg.Skia/issues/637), [#638](https://github.com/wieslawsoltes/Svg.Skia/issues/638), [#639](https://github.com/wieslawsoltes/Svg.Skia/issues/639), [#640](https://github.com/wieslawsoltes/Svg.Skia/issues/640), [#641](https://github.com/wieslawsoltes/Svg.Skia/issues/641), [#643](https://github.com/wieslawsoltes/Svg.Skia/issues/643), [#644](https://github.com/wieslawsoltes/Svg.Skia/issues/644), [#645](https://github.com/wieslawsoltes/Svg.Skia/issues/645), [#646](https://github.com/wieslawsoltes/Svg.Skia/issues/646), [#647](https://github.com/wieslawsoltes/Svg.Skia/issues/647), [#648](https://github.com/wieslawsoltes/Svg.Skia/issues/648), [#649](https://github.com/wieslawsoltes/Svg.Skia/issues/649), [#650](https://github.com/wieslawsoltes/Svg.Skia/issues/650), [#651](https://github.com/wieslawsoltes/Svg.Skia/issues/651), [#652](https://github.com/wieslawsoltes/Svg.Skia/issues/652), [#653](https://github.com/wieslawsoltes/Svg.Skia/issues/653), [#654](https://github.com/wieslawsoltes/Svg.Skia/issues/654) |
| [#618 Formal verification follow-ups](https://github.com/wieslawsoltes/Svg.Skia/issues/618) | [#610](https://github.com/wieslawsoltes/Svg.Skia/issues/610), [#611](https://github.com/wieslawsoltes/Svg.Skia/issues/611), [#612](https://github.com/wieslawsoltes/Svg.Skia/issues/612) |

## Known limitations of this suite

- Models are exact-rational; IEEE behaviour is covered by the explicit `FloatModel`, contracts and runtime replay, not proved for every float path.
- Every method with control flow (3,690 of them) now has at least one quantified law over its own lines, but a law about a method is not an end-to-end refinement proof of it: large methods (text layout, scene compiler, filter context) are covered by models of their decisions, not by a proof that the C# computes the model.
- Every sentence has a quantified spec theorem, but faithfulness varies: advisory/authoring sentences are modelled as lint-style predicates, conformance classes as feature-list inclusion, codecs (gzip/deflate, base64) by round-trip properties, rendering hints as cost/quality choices, and a few laws are characterisation iffs paired with a more substantive law. The spec-depth subagent's list of such models is reviewable in the Spec modules' doc comments.
- On the implementation axis, five filter sentences (lighting normals, spot-light cone smoothing, fractional `feOffset`, `feTile` seams) and zero-length caps rely on modelled SkiaSharp behaviour (`SkiaModelFilterReplay`, `.backend` laws), not on a decision taken in C#. Some partial coverage: no ligatures across chunks is shown for the shared-layout path only; `BaselineAlignmentProperties#1` for SVG fonts only; feConvolveMatrix/feTurbulence errors suppress the element only when the failing primitive is the last in the chain.
- Some statements are classed out of scope or editorial although they are really permissions or umbrella clauses (e.g. conform.ConformingSVGInterpreters#2/#4). The classification is reviewable line by line in `spec_statement_dispositions.json`.
- The spec claims that used to rest on worked examples (xml:space collapsing, clock parsing, integer polygon winding; class lists were already general) now have general theorems for every input (#612). The examples remain as conformance vectors.

## Log

- Analysed FerroUI (`FerroLean`) and ProGPU (`ProGpuLean`) suites; scaffolded `formal/` with the same trust layers.
- Generated `spec_manifest.json` from the W3C SVG 1.1 pages (+ Appendix F/G).
- Backend contract proved (reference semantics, lawful SkiaSharp and template backends, recorder soundness).
- All 209 production files covered; enum/LUT/style-name proofs generated from C# with drift checks.
- Spec subagent delivered 72 modules / 455 laws covering every chapter; merged → 870/870.
- Conformance replay (132 vectors) and corpus invariant run (2240 files) pass; 30 findings, 18 reproduced at runtime.
- Added functional laws for 27 behaviour files previously anchored only by generated enum proofs (paint-order parsing, animation backend resolution, clock values, bidi depth, `var()` depth bound, typeface cache bounds, renderer save/restore balance, CSS filter regions, charnum clamping, hash keys, …) and a depth gate that rejects enum-only anchoring of files with control flow. Renderer bracketing model surfaced F31 (#620).
- Extracted 467 normative SVG 1.1 statements and dispositioned all of them (208 proved, 182 out of scope, 77 unsupported). The subagent wrote 40+ new spec modules citing statement ids. I reproduced 7 code-vs-spec bugs at runtime and filed 21 issues under epic #642.
- Split the statement gate into two axes. Spec axis: the subagent added 87 spec modules so all 467 sentences have a `.spec` law citing the exact id. Implementation axis: every former "proved" sentence was re-reviewed against the C# code — 147 got implementation laws (≈40 new `Src` modules, 135 new contracts), 38 turned out not to be met (12 new issues #643–#654), 8 are out of scope. The review overturned earlier "proved" claims such as `shapes.RectElement#1` (negative `rx` made positive, #595).
- Fixed 8 C# behaviours against the spec (table above), each with unit tests and implementation proofs; W3C/resvg fixtures affected by the fixes were re-rendered and compared with their references (no regressions; several now match). Full Svg.Model/Svg.Skia/Svg.Editor/Svg.JavaScript/ShimSkiaSharp unit test runs pass on Linux except a root-only file-permission test unrelated to the change.
- Second fix batch (above): viewBox/preserveAspectRatio parsing, stopless gradients, negative radii, empty mask regions, SMIL `dur`/`repeatCount`/`keyTimes`/`keySplines`/`keyPoints` validation, the SVG `kerning` property, CSS specificity and `:nth-child`. SMIL behaviour was checked against Chrome (Playwright Chromium); a full before/after render of all 2240 W3C + resvg files changed only 4 outputs (the two kerning fixtures now match resvg; two stopless-gradient-with-fallback fixtures follow Chrome rather than resvg).
- Spec depth gate: `Audit.lean` now records whether each law is universally quantified over data; the statement gate requires a quantified `.spec` law for every sentence. 103 sentences were only covered by closed examples; 43 spec modules were extended (3 new) to prove general properties.
- Roslyn tooling: a reusable `SvgSkiaLean.CodeAnalysis` library and `svgskialean` CLI inventory every C# method (with decision-point counts), measure which methods are covered by a law anchored to their line range, split large files into partial-class parts and remap Lean/contract anchors after the split. The method-coverage gate (fresh inventory, per-family ratchet) runs in `verify.py` and CI.
- Split 29 files over 1000 lines into ~133 part files (code moved verbatim, solution builds, tests unchanged); 750 Lean anchors and 115 contracts were remapped automatically. Every part file now has a functional law (346/346).
- Method-level proofs: whole families covered method by method (animation controller, scene compiler, filter context, computed style, SKSvg model, SVG-font renderer; text compiler in progress by the subagent). This surfaced and fixed four more bugs, all checked against Chrome: feColorMatrix offsets scaled by 255 (#655), feMerge default input (#656), invisible text not advancing on fallback paths (#657), and `grad` angles rejected by the CSS validator (#658). The before/after corpus render changed only the two resvg feColorMatrix fixtures, which now match their references.
- Method coverage reached 2231/3657 (61%). The SvgSceneTextCompiler family (871 methods) and the SvgCssCompatibilityProcessor family (@import scanning, stylesheet security policy, media queries, declaration scanning, root selectors, rule passes) are now complete. Verifying the subagent's DEFECT laws gave one real bug, fixed: `shape-inside` position keywords were not reordered (#659). The other two are latent: an unused line-break classifier with unreachable Hangul rules, and `RotatePath` not rotating rect/oval commands (#660, epic #616).
- Method coverage 2511/3667 (68%). Scene document, renderer, node, clip compiler and painting service families are complete (subagent), and SkiaModel Part01–03 are covered. Checking the subagent's clip DEFECT laws gave three real bugs, all reproduced in tests and fixed: `inset()` radii ignored (#661), the `<clipPath>`'s clip-rule overriding a child's own (#662, matches Chrome), and position keywords disabling circle/ellipse clips (#663). The corpus before/after render changed 0 of 2240 outputs.
- Method coverage 2733/3667 (74%): all of src/Svg.SceneGraph (1871 methods, subagent), SkiaModel and SkiaModel.Caching are complete. Two more subagent DEFECTs were confirmed by running code and fixed: bidi L2 reversing LTR lines without odd levels (#664) and Hangul syllables never reaching LB26/LB27 (#665). Corpus render unchanged (0 of 2240).
- Method coverage 3369/3669 (91%). Every project except Svg.Custom (in progress with the subagent) is complete: Svg.Model (subagent), all of Svg.Skia, Svg.CodeGen.Skia, ShimSkiaSharp (including an inline-storage refinement proof that SKPath's 2-command small buffer behaves like a list) and Svg.Animation. Fixed: remote gzip `.svgz` references (#666) and the long-standing rotated-arc transform bug (#586).
- Method coverage **3671/3671 (100%)**, 283/283 files. Svg.Custom is complete: Painting/DataTypes/Animation/SceneGraph/Svg2/Text (main session) and Compatibility (subagent: loader, element factory, ExCssQuery, dynamic styles, variables, input guards, limits). Four DEFECT/doubt reports were checked by running code; three were real and are fixed with Chrome-verified tests: `:not()` selectors dropped whole rules (#667); alternate style sheets were applied and XHTML `<style>`/`<link>` ignored (#668); legacy `Open(XmlReader)` ignored `DisableDtdProcessing` (#669). Latent notes (no visible effect): `:nth-of-type` counts unknown/foreign elements in one bucket (each known element has its own class); the unused `SvgGradientServer.LoadStops` has no cycle guard. Corpus render unchanged (0 of 2240). Two modules that had been overwritten by mistake (`SvgExternalResourcePolicy` generated enum, `SvgExternalResourceResolver`) were restored; the new resolver laws live in `SvgExternalResourceResolution`.
- Tooling extracted to [LeanTesting](https://github.com/wieslawsoltes/LeanTesting) (submodule `externals/LeanTesting`). `SvgSkiaLean.Core.LawEntry` now re-exports `LeanTesting.LawEntry`, and `Audit.lean` calls `LeanTesting.Audit.run`; the manifest it writes is unchanged. The C# gate (`leantesting verify`) reproduces the Python method-coverage gate and baseline byte for byte. `LeanConformanceTests` now uses `[LeanVectors]`, so each of the 132 vectors is its own test case.
- Spec batch 3, checked against Chrome over HTTP. Rounded-rect dashes now start at `(x + rx, y)` (#650; Skia's default contour started on the left edge), and `preserveAspectRatio="defer"` on SVG images uses the referenced root's value (#628). The implementation axis moves to 196 implemented and 81 unsupported. Also checked: `orient="90deg"` already matched Chrome (the #639 note for markers was stale).
- SVG fonts: a glyph for a whitespace character keeps its advance but is drawn blank, even when the font gives it an outline (`text.WhiteSpace#2`, #654). System-font text is unchanged, because removing spaces from text commands would break text extraction, so the sentence stays tracked as unsupported. #652 (radial focal point): Chrome does not clamp the focal point (SVG 2), while Svg.Skia clamps it for `userSpaceOnUse` only. That is left as a policy question on the issue.
- `image-rendering: pixelated | crisp-edges` now scale images with nearest-neighbour sampling, inherited and settable from CSS, matching Chrome (#670). Validation: the W3C and resvg pixel suites are `[OSXTheory]` (macOS-only on CI). Run on Linux with that gate lifted, every rendering change in batches 3–4 was compared before and after across all 1448 rows, and no row changed outcome.
- Base values changed while animating (#643): `SKSvg.DispatchJavaScriptEvent` now calls `SvgAnimationController.RefreshBindings` after a mutating handler, as `RefreshFromSourceDocument` already did for host DOM edits. A click that sets `width` from 0 to 100 under `to="200"` now renders 150 at the halfway point (before: 100). Bindings are rebuilt only when the mutation version moved; the clock and timing instances stay on the controller. The implementation axis moves to 197 implemented and 80 unsupported. No pixel-suite run: the change only affects script event dispatch, which the W3C/resvg rows do not exercise.
- Angle units (#639, `types.BasicDataTypes#1`): the old note was stale. Marker `orient` and `glyph-orientation-vertical` already parse deg/grad/rad/turn through `SvgOrientConverter.TryParseAngle`. What remained was case: CSS values now match units case-insensitively, while attributes stay lower-case. Chrome supports no `glyph-orientation-vertical` to compare with, and it rejects `orient="45DEG"` as Svg.Skia does. No W3C or resvg fixture uses upper-case units, so the pixel suites are unaffected. The implementation axis moves to 198 implemented and 79 unsupported.
- Illegal animation values (#621): Chrome ignores any animation with an illegal value. That covers `width values="10;foo;100"`, `to`/`from`/`by="foo"`, `set to="foo"`, `fill="foo"`, `visibility="sideways"` and `opacity="50%"`. It also covers `d` values that are malformed or lack a leading moveto, and `animateMotion` with one bad pair. Svg.Skia used to run these with string or discrete fallbacks; it now skips them too. The legality check is cached per binding. `paths.PathElement#1` stays unsupported: Chrome switches discretely between paths with different command lists (SVG 2) instead of treating them as an error. Pixel suites, Linux, gate lifted: 0 of 1448 rows changed outcome. The implementation axis moves to 203 implemented and 74 unsupported.
- New disposition `chrome-aligned` for sentences where Chrome departs from SVG 1.1 and Svg.Skia follows Chrome. The gate requires an issue, the Chrome behaviour recorded in the `chrome` field, and implementation laws citing the sentence; it reports these separately from `implemented`. The first 15 were each re-checked in Chrome over HTTP and in Svg.Skia (`SpecBatch7Tests`, 9 tests):
  - `attributeType` is ignored (#644).
  - `d` with different command lists switches discretely (#621).
  - `contentStyleType` is ignored (#638).
  - `externalResourcesRequired` is ignored (#626, 6 sentences).
  - `color-rendering` (4 sentences) and `image-rendering` on `feOffset` change no pixels (#630).
  
  There are five new Lean modules, one per source file. The implementation axis is now 203 implemented, 15 Chrome-aligned, 190 out of scope and 59 unsupported.
- CSS lengths and keyword case (#637), each checked in Chrome:
  - Style sheets now drop unitless non-zero `font-size`, `letter-spacing` and `word-spacing` (`IsUnitlessCss2Length`), as Chrome does. `types.BasicDataTypes#5` is now implemented.
  - Unitless `font-size` stays accepted in a `style` attribute, as in Chrome (`styling.StyleAttribute#2`, and the style-attribute half of `types.BasicDataTypes#6`).
  - Keyword case stays insensitive (`EVENODD`, `SRGB`), as in Chrome (`styling.CaseSensitivity#3`/`#4`). These are now Chrome-aligned.
  - Upper-case units in presentation attributes (`types.BasicDataTypes#7`/`#8`) stay unsupported. Chrome accepts them everywhere. Svg.Skia rejects them for `stroke-width`/`font-size`/spacing (asserted by W3C `types-basic-02-f`) but accepts them elsewhere, so it matches neither rule.
  
  Pixel suites: 0 of 1448 rows changed outcome. The implementation axis is now 204 implemented, 19 Chrome-aligned and 54 unsupported.
- Error processing (#636). I wrote 22 small documents, each with one erroneous construct followed by more content, and rendered them in Chrome over HTTP and in Svg.Skia. `SpecBatch8Tests` replays them against Chrome's green-ink bounding boxes. Two real bugs turned up and are fixed:
  - An animation `xlink:href` into another document was loaded through `IdManager`, and a missing file threw and aborted the whole load. `TargetElement` now resolves only same-document `#id` references (`animate.TargetElement#1`, now implemented).
  - A `use` of a `symbol` or `svg` with zero or negative `width`/`height` was drawn at a fallback size. Chrome draws nothing, and SVG 1.1 says zero disables rendering; `UseDimensionsDisableRendering` now does the same.

  Thirteen sentences are now Chrome-aligned: Chrome skips only the erroneous part and renders the rest, and Svg.Skia does the same. They cover animation targets, negative sizes (`foreignObject`, nested `svg`, `use`, filter primitives), negative `stdDeviation`/`radius`/`pathLength`/`textLength`, invalid mask references, and no truncation at the first error. Three new Lean modules. Pixel suites: 0 of 1448 rows changed. The implementation axis is now 205 implemented, 32 Chrome-aligned, 190 out of scope and 40 unsupported.
- Rendering hints, clip references and arcs (#630, #634, #635), each compared with Chrome by screenshot:
  - `text-rendering="optimizeSpeed"` now turns ligatures off (`SetPaintText`). Chrome renders it exactly like `font-variant-ligatures: none` and keeps kerning, so `painting.TextRenderingProperty#2` is now implemented.
  - A `use` inside `clipPath` that references another `use` now contributes nothing, matching the spec and Chrome (`masking.EstablishingANewClippingPath#1`, now implemented).
  - Now Chrome-aligned:
    - `geometricPrecision` and `image-rendering` `optimizeSpeed`/`optimizeQuality` render like `auto` in Chrome, and in Svg.Skia.
    - Zero arc radii draw a line and negative radii use their absolute value, as F.6.2 and Chrome do.
  - `textPath` referencing a basic shape stays unsupported with basis `svg2`. Chrome renders nothing there, as SVG 1.1 requires, but Svg.Skia keeps the SVG 2 behaviour deliberately: three existing tests assert it.

  Pixel suites: 0 of 1448 rows changed. The implementation axis is now 207 implemented, 36 Chrome-aligned and 34 unsupported.
- Features Chrome ignores, and Svg.Skia with it (#625, #629, #632). Each was checked by screenshot in Chrome over HTTP and in `SpecBatch7Tests`:
  - `kernelUnitLength` on `feConvolveMatrix` and the lighting filters, whether positive, zero or negative (5 sentences).
  - ICC colour profiles: the `color-profile` element, property and `@color-profile` rule (7 sentences).
  - `textPath spacing="auto"` (2 sentences).
  - Ligatures: `letter-spacing` turns them off but the `kerning` property does not (1 sentence).

  No code changed in this step. One more difference turned up: Chrome rejects a legacy `#0f0 icc-color(...)` paint outright, while Svg.Skia uses the sRGB fallback that SVG 1.1 specifies. This is not tied to an open sentence, so it is noted here and left as is. The implementation axis is now 207 implemented, 51 Chrome-aligned, 190 out of scope and 19 unsupported.
- Chrome keeps animations running after an erroneous element (`implnote.ErrorProcessing#3`, #636), and it resolves `attributeName` prefixes in the animation element's scope (`animate.TargetAttributes#1`, #623). Both are pixel-identical to Svg.Skia and now Chrome-aligned.

  Checked but left as they are:
  - **Focal point outside the circle with `userSpaceOnUse` (#652).** Chrome does not clamp, while Svg.Skia clamps, deliberately and as SVG 1.1 says; three existing tests assert it. Policy question still open on #652.
  - **`color-interpolation="linearRGB"` on gradients.** Chrome ignores it; Svg.Skia honours it, per the spec.
  - **8-bit linearRGB filter precision (#611).** Within 10 levels of Chrome, which is not conclusive.

  The implementation axis is now 207 implemented, 53 Chrome-aligned, 190 out of scope and 17 unsupported.
- Animation (#624, #636), each checked against Chrome:
  - **Accumulation bug, fixed.** `accumulate="sum"` added `i·(end − start)` per iteration instead of SMIL's `i·f(end)`, so `from="10" to="50"` repeated 3 times ended at 130 instead of 150. This affected colours, numbers and transforms; `values` lists and `from`/`by` are fixed the same way. `by`-only animations, which build on the base value, keep adding the `by` offset, and Chrome gives 130 for those.
  - **Late colour clamping, now implemented** (`animate.AnimateColorElement#1`, `implnote.RangeClamping#1`). Every colour contribution is non-negative: parsing clamps, and Chrome ignores a negative `by` colour. The Lean theorem `early_equals_late` proves that clamping after each step then equals clamping once at presentation.
  - **Non-animatable attributes.** Animations of `id`, `xml:*`, conditional-processing attributes, `version` and event handlers are now dropped, as in Chrome. `style` deliberately stays animatable (an existing test asserts it), so `animate.TargetAttributes#2` remains unsupported.

  Pixel suites: 0 of 1448 rows changed. The implementation axis is now 209 implemented, 53 Chrome-aligned, 190 out of scope and 15 unsupported.
- Image transfer curves (#648). Chrome honours PNG `gAMA`/`iCCP` and embedded ICC profiles: a grey 128 PNG tagged `gAMA 1.0` shows as 188, both as an image and as mask luminance. Svg.Skia ignored the tag and showed 128. `SkiaModel.ToSKImage` now decodes images tagged with a non-sRGB colour space into sRGB through Skia's codec (`DecodeColorManagedImage`); untagged and sRGB images keep the lazy path. `masking.Masking#2` is now implemented. Pixel suites: 0 of 1448 rows changed. The implementation axis is now 210 implemented, 53 Chrome-aligned, 190 out of scope and 14 unsupported.
- SVG font validity (#636, #634). Chrome has no SVG fonts, so these follow the spec:
  - A `kern` without the required `k` contributes no rule. It used to become a zero rule that hid later rules for the same pair.
  - An `altGlyph` accepts only `glyph`/`altGlyphDef` targets. Any other reference renders the element's own text.

  Both sentences are now implemented. Pixel suites: 0 of 1448 rows changed. The implementation axis is now 212 implemented, 53 Chrome-aligned, 190 out of scope and 12 unsupported.
- Nested `textLength` (#653).
  - **Bug found.** Ordinary text applied an ancestor's `textLength` to each of its runs separately. `<text textLength="900">II<tspan textLength="300">II</tspan>II</text>` ran out to x = 1190.
  - **Fix.** Text with a descendant `textLength` now goes through the flattened layout, which keeps the descendant's advance fixed:
    - with `spacing`, gaps inside the descendant are left alone;
    - with `spacingAndGlyphs`, the descendant's glyphs are not scaled;
    - every glyph scales around its own origin.
  - **Result.** The text ends within 900 and the `tspan` keeps its 300 (`text.TSpanElement#3`, now implemented). Lean proves the fixed part is unchanged and the total lands on the specified length.
  - **Checks.** Pixel suites: 0 of 1448 rows changed. The implementation axis is now 213 implemented, 53 Chrome-aligned, 190 out of scope and 11 unsupported.
- Filter colour precision (#611).
  - **Float transfer functions.** sRGB ↔ linearRGB conversions between filter primitives used 8-bit lookup tables. They now use a new shim `GammaColorFilter`, which Skia replays with its floating-point `SrgbToLinearGamma`/`LinearToSrgbGamma`; code generation, caching and deep copy were updated too. A linearRGB blur and colour matrix now match Chrome exactly (maximum difference 0, down from 10). `conform.ConformingSVGViewers#16` is Chrome-aligned, because both renderers keep 8-bit intermediate surfaces.
  - **`feDisplacementMap` keeps `in` in its own colour space,** as the spec requires. With a neutral map `#0a0503` stays unchanged; Chrome turns it into `#0d0000`. `filters.feDisplacementMapElement#1` is now implemented.
  - **Separate difference found.** Chrome ignores the displacement when the map comes from `feImage` of a `defs` element. That's unrelated to colour space and is noted for follow-up.
  - **Checks.** Pixel suites: 0 of 1448 rows changed. The implementation axis is now 214 implemented, 54 Chrome-aligned, 190 out of scope and 9 unsupported.
- Transform precision (#640). Chrome also composes transforms in single precision (Skia matrices). On precision-stressing probes, Chrome and Svg.Skia give identical pixel bounds, within one device pixel of the exact geometry:
  - translations of ±10⁶ that cancel out;
  - 10⁻⁶ × 10⁶ scale pairs;
  - nested rotate/scale/matrix.

  `types.Precision#1` and `conform.ConformingSVGViewers#15` are now Chrome-aligned (`TransformsPrecision.lean`). The implementation axis is now 214 implemented, 56 Chrome-aligned, 190 out of scope and 7 unsupported. Of the 7, 6 wait on a policy decision (Chrome versus the current SVG 1.1/SVG 2 choice) and 1 is `text.WhiteSpace#2` for system fonts.
- Whitespace glyphs in system and web fonts (#654). I built a TTF whose space glyph is an inked box (fontTools) and loaded it via `@font-face` in Chrome and in Svg.Skia. Chrome draws the inked space ("A A" gives three ink runs at x = 7, 17, 27), and Svg.Skia renders the same runs. SVG fonts still blank whitespace glyphs as the spec suggests. `text.WhiteSpace#2` is now Chrome-aligned.

  The implementation axis is now 214 implemented, 57 Chrome-aligned, 190 out of scope and 6 unsupported. All 6 are deliberate project choices that differ from Chrome and wait on a policy decision:
  - `textPath` on basic shapes (SVG 2): `linking.processingIRI#20`, `text.TextPathElement#6`;
  - upper-case units in presentation attributes (asserted by W3C `types-basic-02-f`): `types.BasicDataTypes#7`/`#8`;
  - animating `style`: `animate.TargetAttributes#2`;
  - clamping an out-of-circle focal point: `pservers.RadialGradients#2`.
- Displacement maps from gamma-tagged PNGs (regression from #648, found by macOS CI). Once images were decoded through their PNG `gAMA` curve into sRGB, an older scene-graph workaround became wrong. It skipped the linearRGB conversion for `feImage` maps whose PNG has `gAMA` 1.0, because the raw bytes used to be linear already. With colour-managed decoding, the map arrives as sRGB (grey 127 → 187), so skipping the conversion displaced by the wrong amount. W3C `filters-displace-01-f` went from error 0.073 to 0.177 on macOS. Chrome applies `gAMA` in both `<image>` and `feImage` (probe: 127 → 187) and then converts the map like any other input.
  - **Fix.** The workaround is removed (`HasLinearPngGamma` and its filter set), so every map goes through `ApplyColourInterpolationAndClip`. `filters-displace-01-f` improves to 0.065, below the 0.073 it had before the regression.
  - **Proofs.** `SvgSceneFilterContextResults.lean` gains `srgb_map_linearised` and `ordinary_map_converted`, which is now unconditional.
  - **Checks.** Pixel suites: 0 pass/fail changes, and no error value of a failing row changed except this improvement.
  - **Process fix.** Pixel comparisons now also diff the error values of failing rows. A pass/fail-only diff missed this regression, because the row already fails on Linux for font reasons.
- The last six sentences (user decision: follow SVG 1.1 and Chrome). Chrome was checked over HTTP for each one, and the implementation axis is now **217 implemented, 60 Chrome-aligned, 190 out of scope, 0 unsupported**.
  - **`textPath` targets** (`text.TextPathElement#6`, `linking.processingIRI#20`, #634). SVG 1.1 and Chrome agree that a `textPath` must reference a `path`, and Chrome renders nothing for a circle or rect target. `ResolveTextPathGeometryReference` now returns only an `SvgPath`, so the SVG 2 basic-shape targets are gone. The three tests are now `RetainedSceneGraph_TextPathHrefTo*RendersNothing`. Proofs: `non_path_target_rejected`, `path_target_kept`, `missing_target_none`. Implemented.
  - **Animating `style`** (`animate.TargetAttributes#2`, #636). SVG 1.1 and Chrome agree that `style` is not animatable. It is now on the `IsNonAnimatableAttribute` list, and the test is now `CreateAnimatedDocument_IgnoresAnimatedInlineStyle`. Proof: `style_not_animated`. Implemented.
  - **Upper-case units in presentation attributes** (`types.BasicDataTypes#7`/`#8`, #637). SVG 1.1 calls them errors, but Chrome's CSS parser accepts them: `stroke-width="20PX"`, `font-size="40PX"` and `stroke-dashoffset="10PX"` match their lower-case forms pixel for pixel. The per-attribute rejection list in `SvgElementFactory` is removed. A Chrome override for W3C `types-basic-02-f` was captured with `scripts/capture_w3c_chrome_overrides.mjs` (the `10PX` circle is drawn 10 wide), and its assertion now expects 10. New module `SvgElementFactoryUnitCase.lean`. Chrome-aligned.
  - **Focal point outside the circle** (`pservers.RadialGradients#2`, #652). SVG 1.1 says to clamp it, but Chrome keeps the authored focal point and draws the cone for both unit modes. Svg.Skia already did that for `objectBoundingBox` and clamped only for `userSpaceOnUse`. The clamp (`CorrectRadialGradientFocalPoint`) is removed in both painting paths, and the three tests are now `*KeepsFocalPointOutsideCircleLikeChrome`. New module `SvgSceneRadialFocalPoint.lean`. Chrome-aligned.
  - **Checks.** Pixel suites: 0 pass/fail changes and no error change above 0.002; `types-basic-02-f` passes against its new Chrome override. All gates pass: 7254 laws, 0 sorry, 3686/3686 methods, 284/284 files.
- Switched from the `externals/LeanTesting` submodule to the LeanTesting 0.1.0 release. The tool now comes from the `Soltes.LeanTesting.Tool` NuGet package (`dotnet tool restore`, then `dotnet leantesting inventory|verify|coverage`). The test project references the `Soltes.LeanTesting.Xunit` package, and `formal/lakefile.toml` requires the Lean package from git at the release commit. The submodule is removed. Checked locally against the 0.1.0 packages: `leantesting verify` passes, all 133 `LeanConformance` tests pass, and the Lean build and audit pass.
- Moved to LeanTesting 0.2.0 (`Soltes.LeanTesting.*`, which adds xUnit v4 support). The `LeanTesting.*` and `Lean.*` nuget.org ID prefixes are reserved by other owners, so the packages are published as `Soltes.LeanTesting.*`. Svg.Skia uses `Soltes.LeanTesting.Tool` and `Soltes.LeanTesting.Xunit` 0.2.0, and the Lean package at the `v0.2.0` commit.
- #612, part 1: the spec laws that rested only on worked examples are now general theorems. Three new modules hold them:
  - **`Spec/Text/WhiteSpaceGeneral.lean`:** for every input, `xml:space="default"` output has no newline or tab, never starts or ends with a space, never has two spaces in a row, keeps every other character in order, and is idempotent. `preserve` removes newlines and tabs and keeps every other character at its position.
  - **`Spec/Animate/ClockValuesGeneral.lean`:** every clock value that parses has a positive denominator. For every digit string *n*, `n`, `ns`, `nms`, `nmin` and `nh` denote exactly *n*, *n*, *n*/1000, 60*n* and 3600*n* seconds. `hh:mm:ss` and `mm:ss` denote exactly 3600*h* + 60*m* + *s* and 60*m* + *s* for minutes and seconds in 00..59.
  - **`Spec/Painting/FillRuleGeneral.lean`:** for every integer polygon, a point strictly below or at/above every vertex has winding number 0 and is outside under both rules. Reversing an edge negates its crossing. Translating the polygon and the point together preserves the winding number and both fill-rule results.

  Class lists were already covered for every input by `class_names_white_space_separated`. Audit: 7275 laws, 0 sorry. All gates pass.
- #612, part 2 (started): deepening the large files.
  - **New gate, method depth** (`tools/check_method_depth.py`, run by `verify.py`). A method with branches counts as *deep* when a quantified law (one that holds for every input, not a worked example) is anchored over it. `method_depth_baseline.json` records the deep count per file, and the gate fails if a file drops. `--file PATH` lists the next candidates, most branches first.
  - **Baseline:** 2745 of 3686 methods with branches (74.5%) are deep. The largest remaining gaps are the computed-style cascade, the VectorDrawable converter, the SVG-font text renderer, the C# code generator and text shaping.
  - **Paint-server factory** (`SvgPaintServerColorValuesGeneral.lean`), 13 → 21 deep methods:
    - every hex digit and byte round-trips, and `TryParseHexColor` reads back exactly what `FormatHexColor` writes for every colour, so paint serialisation is lossless;
    - every parsed channel is a byte;
    - `rgb()`, alpha and percentage values stay in range for every finite input, and non-finite numbers are rejected;
    - hue units are linear and agree on a full turn.
  - **Filter context** (`SvgSceneFilterContextTransferGeneral.lean`):
    - `Discrete` always reads inside the table and writes a byte, and a one-entry table is constant;
    - `Linear` with slope 1 and intercept 0 is the identity on bytes.
- #612, text compiler batch: added general theorems for the inline-size text predicates. Text compiler methods with a quantified law went from 754 to 786 of 878. Overall method depth is 2777/3686 (75.3%), and the ratchet baseline is raised.
  - **Spacing (Part36):** per-glyph layout is needed exactly when one of its five triggers holds. Inherited rotate applies exactly when an ancestor has a non-blank `rotate`. Letter-spacing is suppressed exactly for runs that are cursive apart from white space. The emoji and cursive scans are exact.
  - **CSS (Part25):** each position keyword class is characterised and vertical and horizontal keywords never overlap, so a keyword pair is swapped exactly by the stated rule. Blank and `clip` text-overflow values give no marker, and every quoted string is unquoted.
  - **Line breaking (UAX #14 subset):** the break-prohibited classes with and without strict breaking; numbers and joiners never break; the parenthesis rules are exact; LB26 only joins Hangul classes and joins every listed jamo sequence; regional indicators pair up; LVT syllables are characterised; and CJK scalars default to ideographic.
  - **Code points (Part37):** the cursive and emoji code-point tests are exact and the two are disjoint. Exactly `rl` and `rl-tb` are right-to-left writing modes. White-space-only text is exactly non-empty text that is all white space.
  - **References and bidi (Part44):** absolute URIs are never same-document references, every `#fragment` is one, and a same-document reference always contains `#`. Unknown `unicode-bidi` values are `normal`. Nothing below U+0590 is right-to-left. The nearest non-blank cascaded value wins and blank chains inherit nothing. `baseline-shift` applies exactly for a non-blank value other than `baseline`.
- #612, further batches. Overall method depth is now **3051/3686 (82.8%)**, and the ratchet baseline is raised after each batch.
  - **Font size (Part39):** absolute font sizes resolve and relative ones never do. The attribute wins over the cascaded value. The nearest resolved ancestor size wins, an unsupported ancestor stops the fast path, and with nothing specified the size is 12. The result is always the default or one of the resolved ancestor sizes.
  - **Computed-style cascade (`SvgComputedStyle.cs`):**
    - own feature flags are exactly the requested candidate flags; adding a flag adds exactly the declared one and never removes another, and the geometry flag is sticky;
    - each candidate test (feature, marker, cursor, `enable-background`) is characterised;
    - the property sets are exactly the four marker properties and the nine geometry properties;
    - the highest non-presentation CSS rule wins, presentation attributes alone give no CSS declaration, and the exact-case declaration wins.
  - **VectorDrawable converter:**
    - a VectorDrawable is exactly a `vector` root in the Android namespace;
    - `ValidateRoot` accepts exactly plain vectors (not animated, no tint, `autoMirrored` absent or false);
    - exactly `group`, `path` and `clip-path` are supported elements;
    - the keyword parsers accept exactly their case-sensitive keywords;
    - Android pixel units are pixels, and splitting a number from its unit loses no characters;
    - alpha clamps into [0, 1];
    - colours have 3, 4, 6 or 8 digits and every hex pair is a byte;
    - an unused id is kept.
  - **SVG font glyph selection:**
    - every style accepts itself, and only `italic` also accepts another style (`oblique`); the style distance is zero exactly for the same style;
    - the joining-neighbour search never returns a transparent mark and skips every run of them;
    - a non-joining letter is always isolated;
    - a language matches itself and its `-` subtags;
    - the candidate bucket keeps a longest candidate (proved for every candidate list), and the chosen glyph is always one of the candidates.
  - **C# code generator (`SkiaCSharpModelExtensions.cs`):**
    - every enum emitter writes `Type.Member` for each declared member, falls back to the first member otherwise, and is injective on declared members (weights, widths, slants, paint styles, caps, joins, alignments, encodings, edgings, tile modes);
    - array literals declare their item count, every item ends with a separator, and the body length is the item lengths plus two per item;
    - verbatim string escaping adds exactly one character per quote, leaves quote-free text unchanged and distributes over concatenation;
    - gradient positions are a float array exactly when every value is finite, and `null` otherwise;
    - point and colour arrays separate consecutive items with one separator and no trailing one;
    - a typeface lookup is emitted exactly when a non-empty family list exists.
  - **Text shaping inputs (`SkiaModel.TextShaping.cs`):**
    - OpenType tags are exactly four printable ASCII characters, and every parsed `font-feature-settings` part (so every setting passed to HarfBuzz) carries a valid tag;
    - the comma splitter never yields an empty part and yields at most one part more than there are commas;
    - absent, blank or keyword values are default, kerning is overridden exactly for non-default values, and only with 0 or 1;
    - ligature keywords only toggle the five ligature features on or off;
    - glyph-run paths exist exactly for aligned non-empty runs with outlines, and stable measuring fonts are used exactly for sizes strictly between 0 and the stable size;
    - memory-backed font data is wrapped without copying, and shapers exist exactly when a font stream does;
    - after a lookup the advance cache holds the returned value, and trimming keeps it within its limit.
  - **Element factory attribute routing (`SvgElementFactory.cs`):**
    - a document is created exactly for an `svg` root with a reader;
    - unprefixed DOM attribute names are kept and prefixed ones (other than `xlink:href`) are joined with `:`;
    - only foreign namespaces are unbindable, and SVG 2 geometry names are never presentation attributes;
    - opacity, geometry and script attribute names are exactly their listed sets, and the `on` fast path never rejects a known script name;
    - normalised percentage opacities are always in [0, 1], and only malformed percentages are ignored;
    - kept computed-style declarations are characterised, never `filter: none` or a single `url()`;
    - event attributes are known script names declared as events by the element type.
  - **CSS selector adapter (`ExSvgElementOps.cs`):**
    - `MatchesNthPosition` holds exactly for positions `a·k + b` with `k ≥ 0`, for every step, offset and position; this replaces the bounded exhaustive check;
    - `[a=v]` and `[a!=v]` need the attribute and never both match; `~=` is whole-word membership;
    - `|=`, `^=`, `$=` and `*=` are characterised, never match an empty value or a missing attribute, and a `|=` match always has the value as a prefix;
    - `GetByTypes` selects siblings in order, so `:nth-of-type` and `:nth-last-of-type` only select siblings and never a parentless element;
    - descendant enumeration stays within its budget, and following siblings are a suffix of the sibling list.
  - **Bidi helpers (`SvgTextBidiResolver.Part02.cs`):**
    - all 60 paired-bracket pairs are modelled, and the opening and closing tables are mutually inverse with opposite orientation;
    - `GetBidiClass` maps ASCII digits to EN, the Hebrew block to R, Arabic letters to AL and both Arabic-Indic digit ranges to AN, and the explicit formatting characters to their own classes; outside the table scalars take their category class, which is never R or AL;
    - every class search returns a class from the requested isolate depth, strong searches return only L or R, and removed (BN) classes are never returned;
    - isolates without strong text take the fallback direction;
    - the next embedding level is one or two above with the requested parity, and its strong class recovers the direction.
  - **Line break classes (`SvgTextBoundaryResolver.Part01.cs`):**
    - every unified ideograph is a CJK break code point and classifies as ideographic, the full twelve-range CJK table extends the BMP model, and nothing below Hiragana is CJK;
    - strictly prohibited code points all lie in the kana and half-width blocks, and every small katakana extension and half-width small kana is prohibited (a nonstarter);
    - combining code points are ZWJ or combining marks, LV syllables are exactly every 28th Hangul syllable and classify as LV, and Thai and Lao are complex-context scripts;
    - the alphabetic, keep-all, word-initial hyphen, numeric, apostrophe and bracket pair rules are characterised;
    - regional indicators alternate along a run, so flags pair up.
  - **Document fonts (`SkiaSvgAssetLoader.DocumentFonts.cs`):**
    - the `@font-face` declaration scanner never yields a blank name or value, so no property reads a blank value; source lists never contain blank parts and have at most one part more than there are commas;
    - `font-stretch` maps into 1..9 (unknown values are normal) and `font-style` into 0..2;
    - hex digits decode below 16 and hex bytes below 256; percent-decoding never lengthens a payload and leaves `%`-free payloads unchanged;
    - readable ranges lie inside the buffer, checked `uint` conversions keep the value or fail with -1, and the SFNT entry selector is ⌊log₂ n⌋ for every table count;
    - typefaces need every loading stage, only `url()` sources are kept, and packaged fonts resolve under `resources/` with the requested file name.
  - **Compatibility loader (`SvgDocumentCompatibilityLoader.cs`):**
    - case-insensitive prefix and suffix tests accept every exact prefix and suffix, and a token found at an offset fits the input;
    - the span scan finds every exact occurrence of a style-source token, the stream scan finds every token inside a chunk, and the carried tail is the last bytes read, at most 15;
    - attribute lookups return a stored value under a case-insensitively equal name, and the exact attribute wins;
    - a `rel` list is a style sheet exactly when it lists `stylesheet` and not `alternate`, and a missing type is CSS;
    - pseudo-attribute parsing adds at most one attribute per step, whitespace skipping stops at a non-blank character, and aggregated text needs a content node.
  - **Typeface matching and caches (`SkiaSvgAssetLoader.cs`):**
    - image alpha exists exactly for decoded images with positive size, one byte per pixel;
    - the renderable code points of a text have no duplicates and are exactly its kept code points;
    - combining marks and variation selectors are span glue, plain code points below them are not, and surrogate pairs decode to supplementary code points;
    - synthetic bold keeps the heavier of the resolved and requested weights, and only upright faces take the requested slant;
    - provider typefaces come from the cache, the shared cache or the provider; caches are rebuilt exactly when the providers change, a cached paint is reused exactly when it is live with an equal signature, and trimmed caches stay within their limits.
  - **Retained scene access (`SKSvg.SceneGraph.cs`):** every entry point delegates to the compiled scene or returns its fixed default, so found nodes and resources and applied mutations always come from the scene; element overloads fall back to the empty address key; a picture exists exactly when the scene and its model exist; selections render exactly the selected elements that have nodes; and a rebuilt scene is kept exactly when it was compiled from the current document.
  - **Computed-style validators and caches (`SvgComputedStyle.cs`):** the `text-overflow`, `inline-size`, OpenType tag and `font-variant-ligatures` validators are characterised; the comma splitter never yields an empty part and yields at most one part more than there are commas; declaration lookups take the exact rule and then the case-insensitive one, and presentation values are the ones stored under the presentation key; the OpenType feature properties are exactly the three font properties; feature flags never exceed the request or the cached subtree flags; resolved values are memoised and answered from the cache; and temporary-parent scopes never go below zero.
  - **SVG font definitions (`SvgFontTextRenderer.Part03.cs`):** a `U+X??` wildcard covers exactly `16^k` code points and every completion of its digits; `unicode-range` matchers keep exactly the parsed tokens and exist only when one parses, and a code point is supported exactly inside a token (or when there are none); code point counts lie between half and all of the UTF-16 length and equal it without surrogates; `arabic-form`, `font-style` and `font-variant` accept only their keywords and weights are the number, 700 for `bold` or 400; kerning needs a match on both sides and multi-character unicode matches are literal.
  - **Picture export (`SKPictureExtensions.cs`):** every SVG, PDF and XPS export (both overloads each) and every raster image info needs a strictly positive scaled size; `Draw` clears first, draws the picture once and balances every save with a restore; render scales keep up-scales, never fall below the target and never exceed 1 for down-scales, so the chosen raster scales always lie between the target scale and `max(scale, 1)`; a raster fits the budget exactly when it is non-empty and at most 16 Mpx; and bitmaps and images are produced only for sized targets.
  - **CSS colour syntax (`SvgPaintServerFactory.cs`):** the function-end scan returns the index of a `)` inside the text; function content is never empty and alias content comes from the name or the alias; a function name is followed by its `(`; top-level argument splitting yields between one and (separators + 1) arguments, a top-level solidus is a `/` in the text, and space tokens are never empty; split colour components and colour functions always have exactly three channels; zero saturation is grey; hex output has 7 or 9 characters; and system colours are always named colours.
  - **CSS root selectors and rules (`SvgCssCompatibilityProcessor.Part01.cs`):** a root selector's suffix is exactly the text after the root keyword, and suffixes of plain selector characters are always simple; identifiers, attribute names, rule selectors and declaration names are never empty, and identifier reading splits its input without loss; the top-level block scan only extends the scanned prefix and media rules are blocks closed by `}`; unquoting never lengthens a value; collected custom and raw static declarations are exactly the present ones with kept names; and the raw static names are exactly the sixteen geometry and transform properties.
  - **Animation bindings and event timing (`SvgAnimationController.Part02.cs`):** timing lists never contain unparsable tokens and keep every parsable one; a target outside the root's children disables the top-level index optimisation; access-key dependents are listed once and dependencies are exactly the access-key specs; preserved event times come from future instances of the same key and pruning only removes times; only unnamed attribute animations and other elements lack an attribute name; event-handler attributes are `on` plus lower-case ASCII letters; and exactly the listed attributes are never animated.
  - **Clip references and basic shapes (`SvgSceneClipCompiler.cs`):** clip references are never empty and never come from `none`/`inherit`; basic-shape values start with a shape function and are never fragment references, raw values are present and non-empty, and trimming never lengthens a value; range comparisons need matching or sufficient lengths; the matching-paren scan returns a `)` inside the text; circles need positive radii, `closest-side` never exceeds `farthest-side`, and uniform rounded insets always have positive radii.

### Issue fixes from the open findings

- **Security and memory (#617).**
  - #606: the C# code generator escapes backslashes, quotes, control characters and line terminators. `literal_end_escape` proves, for every text, that the emitted literal ends exactly at the closing quote the generator writes; `escape_no_terminators` proves no raw line terminator remains.
  - #607: WOFF decoding sums the declared table lengths in `long` and rejects fonts above `MaxWoffSfntLength` (64 MiB) before inflating anything; inflation reads exactly the declared length. `checked_size_bound` and `checked_size_fits_int` prove the cap and that every accepted size fits an `int`.
  - #608: `ToBitmap`/`ToImage` reject rasters above `MaxRasterPixels` (2²⁸ pixels, 1 GiB of RGBA8) for every scale (`accepted_raster_within_budget`).
  - #609: a document with a non-file base URI never reads local `file:` resources, under any policy (`remote_document_never_reads_files`); `SvgDocumentLoadOptions.ForUntrustedContent()` gives secure static processing with only same-document and `data:` resources. The default stays `Enabled` for compatibility and is documented.
- **Canvas state and core types (#614, #615, #616).**
  - #588: picture playback in `SkiaModel` wraps the recorded commands in a save and restores to that floor, so an extra `Restore` or a leaked matrix in a picture can no longer change the host canvas (`guarded_playback_preserves_host`).
  - #589: `SKPictureRecorder.EndRecording` closes every open save, and `SKCanvas.Restore` on an empty stack records nothing (`end_recording_balanced`, `unmatched_restore_ignored`).
  - #590: picture editing visits each shared picture once, so shared sub-pictures are edited once and enumeration is linear (`walk_nodup`).
  - #591: `AddPolyPathCommand.ToString` prints its points by value instead of recursing (`fixed_print_terminates`).
  - #592, #601: `SKMatrix.Equals` compares all nine elements (perspective included) and `GetHashCode` mixes every element with a rotate-xor-multiply step, so the old sign-flip collisions are separated (`fixed_equals_sees_perspective`, `former_collisions_separated`, `hash_consistent`).
  - #593: an unknown blend mode maps to `SrcOver`, not a destructive mode (`s_k_blend_mode_fallback_arm`).
  - #594: `SKColorF` → `SKColor` rounds to nearest (`to_byte_nearest`), so 0.5 maps to 128.
  - #620: a mask node without a mask paint no longer restores a layer it never opened (`mask_node_without_paint_balanced`).
- **Geometry, bounds and units (#613, #615).**
  - #583: arc bounds test the exact stationary angles `atan2(-ry·sin φ, rx·cos φ)` and `atan2(ry·cos φ, rx·sin φ)` (and their opposites), which attain the rotated ellipse's extremes (`stationary_candidates_bound_ellipse`, via Cauchy–Schwarz).
  - #584: negative arc radii are made absolute before the zero-radius guard (`fixed_arc_guard_matches_spec`).
  - #585: a path with no contributing point has empty bounds (`fixed_no_point_path_empty`, `fixed_bounds_eq_spec`).
  - #587: paint bounds inflate by the stroke outset factor: the miter limit for miter joins, √2 (rounded up) for square caps, otherwise 1 (`miter_within_factor`, `square_cap_corner_within`).
  - #596: rectangle radii are read from the authored attributes, so `rx="0" ry="5"` has square corners, and clip-path rectangles reuse the rendered outline (`fixed_clip_eq_render_eq_spec`, `fixed_explicit_zero_square`).
  - #597: `clip: rect(...)` offsets each side inward with commas or whitespace alike, as the W3C and resvg suites expect (Chrome ignores `clip` on images either way; `fixed_clip_separator_independent`).
  - #600: owner-less `em`/`ex` resolve against CSS `medium` (16px at 96 ppi; `em_fallback_medium_at_96ppi`).
  - Checked locally by running the macOS-only W3C/resvg pixel rows on Linux before and after: the same rows fail in both runs (font differences only), and no new failures appear.
- **Performance (#616).**
  - #602: in-place edits of encoded image bytes are supported (and tested), and any validator that skips a byte misses an edit there (`in_place_detection_reads_every_byte`), so a hit must read every byte. The native image cache is now validated exactly: same version, same array and the same bytes as a snapshot, compared with a vectorized memory compare instead of a 32-bit hash, so collisions can no longer return a stale image (`snapshot_validation_exact`). Revision hashing reads eight bytes per step (`word_wise_steps`). Path revisions already use `Version` except for poly commands.
  - #602 (collisions): `RevisionBuilder` is now keyed SipHash-1-3 with a per-process random key, replacing the linear `(h·397) ⊕ x` combiner. That combiner collided for `(a, b)` and `(a ⊕ 2³¹, b ⊕ 2³¹)` whatever the start state, so crafted content could validate a stale native path or picture. The kernel checks the transcribed SipRound against the published SipHash-2-4 vectors (`sip24_reference_vectors`).
  - Poly-path bounds stay uncached by design: their point lists can be edited in place without a version bump, so any valid cache would read every point (`in_place_detection_reads_every_byte`).
  - #603: shaped-text, small poly path, typeface, text-advance and asset-loader caches use `SecondChanceCache`: an overflow drops only entries not used since the last sweep, falling back to half the limit (`working_set_survives`, `trim_bounded`).
  - #604: `SvgElementAddress` keeps a per-parent child-index snapshot, validated against the live children on every hit, so addressing all children is linear (`validated_index_sound`).
  - #605: compilation-root pruning computes each depth once and sorts by `(depth, index)` (`cached_depth_cost`, `key_lt_total`).
- **Text (#615, #616).**
  - #660: the unused UAX #14 classifier in `SvgSceneTextCompiler.LineBreaking.cs` is removed. Nothing called it, and its Hangul syllable rules were unreachable. Soft wrapping already came from `SvgTextLineBreakPlanner`. `RotatePath` now expands rect, round-rect and oval commands into lines and arcs before rotating them (`expanded_all_rotatable`).
  - #671: white space across `tspan` boundaries now matches Chrome in all nine screenshot cases:
    - The prepared-text fast path no longer skips the collapse-mode edge trim (`shortcut_sound`).
    - Positioned `tspan`s no longer trim their leading space (`child_trim_ignores_positioning`).
    - Trailing white space is dropped only at the end of the whole `text` element (`ancestor_content_not_terminal`).
    - Every W3C fixture whose rendering changed moved closer to its Chrome reference. Of the changed resvg text fixtures scored against Chrome, three improved and two moved by about 0.02%.
  - #672: a forced line break no longer hides the inline-size overflow marker (`forced_break_keeps_overflow`).
- #612, method depth complete. **3690/3690 (100%)** methods with branches now have a quantified law anchored to their own lines, up from 3065 (83.1%). One module per C# file (`<File>Depth.lean`), each law ranged to exactly one method or overload, so the coverage gate's tight-range rule still holds (3690/3690, 286/286 files). The new laws cover Svg.Custom (CSS scanners, the input guard, media queries, custom properties, `!important`, style snapshots), Svg.Skia (layer caching, native caches, interaction routing, viewer runtime, typeface providers), Svg.Model services, Svg.Animation, the code generator, ShimSkiaSharp editing, and the remaining Svg.SceneGraph files.
  - Writing them turned up four bugs, now fixed and filed:
    - #673: a remote `.svgz` image served as `image/svg+xml` went to the plain XML loader and failed. Images now sniff the gzip magic, like external references (`web_loader_spec`, `svgz_as_svg_mime_decompressed`).
    - #674: the two-slot converted-picture window did not promote a hit, so a picture used one conversion ago could fall out. Hits now promote (`should_cache_most_recent`, `should_cache_window_two`).
    - #675: media queries without a media type accepted `(a) (b)` without `and`. Every feature after the first term now needs `and` (`mq_requires_and`), with new test rows.
    - #676: `RasterizeDimensions` divided by a zero aspect ratio for zero-height sources. The width is now kept (`rasterize_zero_height`), with a unit test.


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
| Backend-agnostic rendering contract | ✅ done | `RenderBackend`/`LawfulRenderBackend`, reference semantics, lawful SkiaSharp backend, template backend for future renderers |
| Implementation proofs (7 units) | ✅ done | **346/346** production files after splitting 29 large files into partial-class parts (`Name.PartNN.cs`, code moved verbatim); 317 with functional laws, 29 declaration-only enum files |
| Method-level coverage | 🔄 in progress | **3369/3669** non-trivial methods (91%) are covered by a law anchored to their own line range; **242** files complete, including the full SvgAnimationController, SvgSceneCompiler, SvgSceneFilterContext, SvgComputedStyle, SKSvg.Model and SvgFontTextRenderer families. Gate: `check_method_coverage.py` (fresh inventory + per-family ratchet in `method_coverage_baseline.json`) |
| Roslyn tooling | ✅ done | `formal/tools/dotnet`: `SvgSkiaLean.CodeAnalysis` library (method inventory, law-anchor coverage, file splitter, anchor remapper) and the `svgskialean` CLI (`inventory`, `coverage`, `split`, `remap-anchors`), with xunit tests; CI checks the inventory is fresh |
| Implementation proof depth | ✅ done | 180 files carry hand-written or table-derived functional laws; the other 29 are declaration-only enum files (no control flow), checked by the depth gate in `check_codebase_coverage.py` |
| Per-statement W3C review — spec axis | ✅ done | **467/467** normative sentences (must/shall/should/required/is an error) have a `.spec` law citing the exact sentence id, and every sentence has at least one *quantified* one (a theorem over all inputs of a reference model, not a closed example; `Audit.lean` records `quantified`, the gate enforces it) |
| Per-statement W3C review — implementation axis | ✅ every sentence dispositioned | **194 implemented**: an `.impl`/`.backend` law anchored to the C# code that meets the sentence cites its id (and a source contract pins the modelled tokens); **83 unsupported**, each linked to an issue (epics #642, #615, #617, #618); **190 out of scope** for the core/rendering libraries (DOM API, scripting, viewer UI, network, authoring, DTD, editorial — each with a reason). Gate: `check_spec_statements.py` |
| Spec fixes in this PR | ✅ done | 38 sentences moved from unsupported to implemented by C# fixes with tests and proofs (below); 9 issues fixed or partly fixed |
| Performance & memory proofs | ✅ done | 20 `.perf` + 16 `.memory` laws |
| Tooling / gates / CI | ✅ done | `verify.py`, 4 generators with drift checks, 7 gates, `.github/workflows/lean-formal-verification.yml` |
| Conformance vectors + C# replay | ✅ done | 132 vectors in 8 families replayed by `LeanConformanceTests` (all pass) |
| W3C + resvg corpus validation | ✅ done | 2103/2103 in-scope tests map to proved groups; invariant run over 2240 files (below) |
| GitHub epics & issues | ✅ filed | 7 epics, 72 issues (see "Issues"); 4 fixed by this PR, 4 partly fixed |

**Totals:** 6681 kernel-audited laws (5414 impl, 928 spec, 105 backend, 160 perf, 74 memory),
0 `sorry`, only `propext`/`Classical.choice`/`Quot.sound`; `leanchecker --fresh SvgSkiaLean` replay passes; 738 proof
files, all ≤ 300 lines (generated tables ≤ 600); 303 source contracts; 346/346 production files and 3369/3669 methods covered.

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
| F13 ✔ [#595](https://github.com/wieslawsoltes/Svg.Skia/issues/595) *fixed in this PR* | Svg.Model/SvgGeometryService | negative `rx`/`ry` become positive (`Math.Abs`) instead of `auto` | `SvgGeometryService.negative_radius_counterexample` | bug |
| F14 ✔ [#597](https://github.com/wieslawsoltes/Svg.Skia/issues/597) | Svg.Model/MaskingService | `clip: rect(10, 90, 90, 10)` → 0×0 but `rect(10 90 90 10)` → 80×80 | `MaskingService.clip_rect_separator_dependent` | bug |
| F15 ✔ [#596](https://github.com/wieslawsoltes/Svg.Skia/issues/596) | Svg.Model/PathingService + SVG lib | `<rect rx="0" ry="5">` rounded (5,5) instead of square | `PathingService.explicit_zero_radius_rounded` | bug |
| F16 [#611](https://github.com/wieslawsoltes/Svg.Skia/issues/611) | Svg.Model/FilterEffectsService | 8-bit linearRGB tables: round-trip error 6, 7 dark codes collapse | `FilterEffectsServiceTables.round_trip_error_bound` | precision |
| F17 [#600](https://github.com/wieslawsoltes/Svg.Skia/issues/600), [#655](https://github.com/wieslawsoltes/Svg.Skia/issues/655), [#656](https://github.com/wieslawsoltes/Svg.Skia/issues/656), [#657](https://github.com/wieslawsoltes/Svg.Skia/issues/657), [#658](https://github.com/wieslawsoltes/Svg.Skia/issues/658) | Svg.Model/TransformsService | owner-less `em` = 12px (CSS medium is 16px) | `TransformsServiceUnits.em_fallback_at_96ppi` | compat |
| F18 | Svg.Model/GradientMeshService | mesh gradients approximated by a 2-stop linear gradient | `GradientMesh.interior_points_ignored` | limitation |
| F19 ✔ [#606](https://github.com/wieslawsoltes/Svg.Skia/issues/606) | Svg.CodeGen.Skia | `EspaceString` does not escape `\`: SVG text injects C# into generated sources (incl. source generator) | `SkiaCSharpModelExtensions.escape_string_injection` | security |
| F20 [#607](https://github.com/wieslawsoltes/Svg.Skia/issues/607) | Svg.Skia/DocumentFonts | WOFF `originalLength` uncapped: 64-byte font → 2 GiB allocation; `Align4`/output length int overflow | `…woff_table_amplification_unbounded`, `…align4_int_overflow` | memory/security |
| F21 [#608](https://github.com/wieslawsoltes/Svg.Skia/issues/608) | Svg.Skia/SKPictureExtensions | `ToBitmap`/`ToImage` upscales bypass the raster budget | `SKPictureExtensions.upscale_raster_unbounded` | memory |
| F22 ✔ [#598](https://github.com/wieslawsoltes/Svg.Skia/issues/598) *fixed in this PR* | Svg.Custom/ExCssQuery | 4-bit specificity packing: 16 classes beat an id | `ExCssQuery.specificity_class_overflow_equals_id` | bug |
| F23 ✔ [#599](https://github.com/wieslawsoltes/Svg.Skia/issues/599) *fixed in this PR* | Svg.Custom/ExSvgElementOps | `:nth-child`: `2n` → child 1 only, `2n+1` → children 2,4, `-n+2` → none | `ExSvgElementOps.nth_child_misses_tail` | bug |
| F24 ✔ [#591](https://github.com/wieslawsoltes/Svg.Skia/issues/591) | ShimSkiaSharp/SKPath | `AddPolyPathCommand.ToString()` stack overflow (`Points => this`) | `SKPathPolyCommand.inline_poly_tostring_never_terminates` | bug (crash) |
| F25 [#602](https://github.com/wieslawsoltes/Svg.Skia/issues/602) | Svg.Skia/SkiaModel.Caching | every native-cache lookup re-hashes full content; 32-bit revisions admit constructed collisions | `RevisionHashing.repeated_lookup_cost`, `…revision_collision_constructible` | perf |
| F26 [#587](https://github.com/wieslawsoltes/Svg.Skia/issues/587) | Svg.SceneGraph/SvgSceneNodeBoundsService | paint bounds inflated by w/2 miss miter tips | `…half_width_inflation_misses_miter` | bug |
| F27 [#603](https://github.com/wieslawsoltes/Svg.Skia/issues/603) | Svg.Skia caches | clear-all eviction discards the hot set | `BoundedCaches.overflow_discards_working_set` | perf |
| F28 [#609](https://github.com/wieslawsoltes/Svg.Skia/issues/609) | Svg.Custom/SvgDocumentLoadOptions | external resources enabled by default (non-secure mode) | `SvgExternalResourceResolver.default_options_allow_everything` | security posture |
| F29 [#604](https://github.com/wieslawsoltes/Svg.Skia/issues/604) | Svg.Custom/SvgElementAddress | address creation via `IndexOf` is quadratic in sibling count | `SvgElementAddress.create_all_children_quadratic` | perf |
| F30 [#605](https://github.com/wieslawsoltes/Svg.Skia/issues/605) | Svg.Skia/AnimationLayers | depth sort recomputes O(depth) walks per comparison | `SKSvgAnimationLayers.depth_comparator_cost` | perf |
| F31 [#620](https://github.com/wieslawsoltes/Svg.Skia/issues/620) | Svg.SceneGraph/SvgSceneRenderer | `RestoreNode` pops the mask layer under a weaker condition than the save uses; balance relies on an unstated `MaskNode → MaskPaint` invariant | `SvgSceneRendererBracketing.mask_condition_mismatch_unbalances` | hardening |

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
| `styling.SVGUseOfCSS#1`, `conform.ConformingSVGViewers#25` (#598, #599) | selector specificity saturates per 4-bit field (ids always dominate); `:nth-child`/`:nth-last-child` test `a·k+b` membership | `ExCssQuery.ids_dominate`, `ExSvgElementOps.matches_every_member` (counterexamples replaced) | `CssSelectorConformanceTests` |

## Issues

| Epic | Children |
|---|---|
| [#613 Geometry and bounds correctness](https://github.com/wieslawsoltes/Svg.Skia/issues/613) | [#583](https://github.com/wieslawsoltes/Svg.Skia/issues/583), [#584](https://github.com/wieslawsoltes/Svg.Skia/issues/584), [#585](https://github.com/wieslawsoltes/Svg.Skia/issues/585), [#586](https://github.com/wieslawsoltes/Svg.Skia/issues/586), [#587](https://github.com/wieslawsoltes/Svg.Skia/issues/587) |
| [#614 Canvas/picture state and the backend rendering contract](https://github.com/wieslawsoltes/Svg.Skia/issues/614) | [#588](https://github.com/wieslawsoltes/Svg.Skia/issues/588), [#589](https://github.com/wieslawsoltes/Svg.Skia/issues/589), [#590](https://github.com/wieslawsoltes/Svg.Skia/issues/590), [#591](https://github.com/wieslawsoltes/Svg.Skia/issues/591), [#592](https://github.com/wieslawsoltes/Svg.Skia/issues/592), [#620](https://github.com/wieslawsoltes/Svg.Skia/issues/620) |
| [#615 SVG/CSS specification conformance](https://github.com/wieslawsoltes/Svg.Skia/issues/615) | [#593](https://github.com/wieslawsoltes/Svg.Skia/issues/593), [#594](https://github.com/wieslawsoltes/Svg.Skia/issues/594), [#595](https://github.com/wieslawsoltes/Svg.Skia/issues/595), [#596](https://github.com/wieslawsoltes/Svg.Skia/issues/596), [#597](https://github.com/wieslawsoltes/Svg.Skia/issues/597), [#598](https://github.com/wieslawsoltes/Svg.Skia/issues/598), [#599](https://github.com/wieslawsoltes/Svg.Skia/issues/599), [#600](https://github.com/wieslawsoltes/Svg.Skia/issues/600), [#655](https://github.com/wieslawsoltes/Svg.Skia/issues/655), [#656](https://github.com/wieslawsoltes/Svg.Skia/issues/656), [#657](https://github.com/wieslawsoltes/Svg.Skia/issues/657), [#658](https://github.com/wieslawsoltes/Svg.Skia/issues/658), [#659](https://github.com/wieslawsoltes/Svg.Skia/issues/659), [#661](https://github.com/wieslawsoltes/Svg.Skia/issues/661), [#662](https://github.com/wieslawsoltes/Svg.Skia/issues/662), [#663](https://github.com/wieslawsoltes/Svg.Skia/issues/663), [#664](https://github.com/wieslawsoltes/Svg.Skia/issues/664), [#665](https://github.com/wieslawsoltes/Svg.Skia/issues/665), [#666](https://github.com/wieslawsoltes/Svg.Skia/issues/666) |
| [#616 Performance](https://github.com/wieslawsoltes/Svg.Skia/issues/616) | [#601](https://github.com/wieslawsoltes/Svg.Skia/issues/601), [#602](https://github.com/wieslawsoltes/Svg.Skia/issues/602), [#603](https://github.com/wieslawsoltes/Svg.Skia/issues/603), [#604](https://github.com/wieslawsoltes/Svg.Skia/issues/604), [#605](https://github.com/wieslawsoltes/Svg.Skia/issues/605), [#660](https://github.com/wieslawsoltes/Svg.Skia/issues/660) |
| [#617 Memory and security hardening](https://github.com/wieslawsoltes/Svg.Skia/issues/617) | [#606](https://github.com/wieslawsoltes/Svg.Skia/issues/606), [#607](https://github.com/wieslawsoltes/Svg.Skia/issues/607), [#608](https://github.com/wieslawsoltes/Svg.Skia/issues/608), [#609](https://github.com/wieslawsoltes/Svg.Skia/issues/609) |
| [#642 SVG 1.1 normative statements not yet met](https://github.com/wieslawsoltes/Svg.Skia/issues/642) | [#621](https://github.com/wieslawsoltes/Svg.Skia/issues/621), [#622](https://github.com/wieslawsoltes/Svg.Skia/issues/622), [#623](https://github.com/wieslawsoltes/Svg.Skia/issues/623), [#624](https://github.com/wieslawsoltes/Svg.Skia/issues/624), [#625](https://github.com/wieslawsoltes/Svg.Skia/issues/625), [#626](https://github.com/wieslawsoltes/Svg.Skia/issues/626), [#627](https://github.com/wieslawsoltes/Svg.Skia/issues/627), [#628](https://github.com/wieslawsoltes/Svg.Skia/issues/628), [#629](https://github.com/wieslawsoltes/Svg.Skia/issues/629), [#630](https://github.com/wieslawsoltes/Svg.Skia/issues/630), [#631](https://github.com/wieslawsoltes/Svg.Skia/issues/631), [#632](https://github.com/wieslawsoltes/Svg.Skia/issues/632), [#633](https://github.com/wieslawsoltes/Svg.Skia/issues/633), [#634](https://github.com/wieslawsoltes/Svg.Skia/issues/634), [#635](https://github.com/wieslawsoltes/Svg.Skia/issues/635), [#636](https://github.com/wieslawsoltes/Svg.Skia/issues/636), [#637](https://github.com/wieslawsoltes/Svg.Skia/issues/637), [#638](https://github.com/wieslawsoltes/Svg.Skia/issues/638), [#639](https://github.com/wieslawsoltes/Svg.Skia/issues/639), [#640](https://github.com/wieslawsoltes/Svg.Skia/issues/640), [#641](https://github.com/wieslawsoltes/Svg.Skia/issues/641), [#643](https://github.com/wieslawsoltes/Svg.Skia/issues/643), [#644](https://github.com/wieslawsoltes/Svg.Skia/issues/644), [#645](https://github.com/wieslawsoltes/Svg.Skia/issues/645), [#646](https://github.com/wieslawsoltes/Svg.Skia/issues/646), [#647](https://github.com/wieslawsoltes/Svg.Skia/issues/647), [#648](https://github.com/wieslawsoltes/Svg.Skia/issues/648), [#649](https://github.com/wieslawsoltes/Svg.Skia/issues/649), [#650](https://github.com/wieslawsoltes/Svg.Skia/issues/650), [#651](https://github.com/wieslawsoltes/Svg.Skia/issues/651), [#652](https://github.com/wieslawsoltes/Svg.Skia/issues/652), [#653](https://github.com/wieslawsoltes/Svg.Skia/issues/653), [#654](https://github.com/wieslawsoltes/Svg.Skia/issues/654) |
| [#618 Formal verification follow-ups](https://github.com/wieslawsoltes/Svg.Skia/issues/618) | [#610](https://github.com/wieslawsoltes/Svg.Skia/issues/610), [#611](https://github.com/wieslawsoltes/Svg.Skia/issues/611), [#612](https://github.com/wieslawsoltes/Svg.Skia/issues/612) |

## Known limitations of this suite

- Models are exact-rational; IEEE behaviour is covered by the explicit `FloatModel`, contracts and runtime replay, not proved for every float path.
- Every file with control flow now has at least one functional law, but one law does not prove a whole file: large files (text layout, scene compiler) are covered by models of selected functions, not by end-to-end refinement proofs. #612 tracks widening them.
- Every sentence has a quantified spec theorem, but faithfulness varies: advisory/authoring sentences are modelled as lint-style predicates, conformance classes as feature-list inclusion, codecs (gzip/deflate, base64) by round-trip properties, rendering hints as cost/quality choices, and a few laws are characterisation iffs paired with a more substantive law. The spec-depth subagent's list of such models is reviewable in the Spec modules' doc comments.
- On the implementation axis, five filter sentences (lighting normals, spot-light cone smoothing, fractional `feOffset`, `feTile` seams) and zero-length caps rely on modelled SkiaSharp behaviour (`SkiaModelFilterReplay`, `.backend` laws), not on a decision taken in C#. Some partial coverage: no ligatures across chunks is shown for the shared-layout path only; `BaselineAlignmentProperties#1` for SVG fonts only; feConvolveMatrix/feTurbulence errors suppress the element only when the failing primitive is the last in the chain.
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

import SvgSkiaLean.Core.LawEntry

/-!
  # Error recovery in the scene compiler and filter context (Chrome-aligned)

  SVG 1.1's error processing (implnote.ErrorProcessing#2) renders a document up to, but not
  including, the first element in error. Browsers abandoned this. Chrome, checked over HTTP, skips
  only the offending part and renders everything after it. Svg.Skia matches Chrome pixel for pixel
  on every case in SpecBatch8Tests, each a sentence that says "a negative value is an error" or
  "it is an error":
  - `foreignObject` with negative width: not drawn (`TryGetForeignObjectBounds`).
  - Filter primitive with negative width: dropped from the chain (`IsUsableRegion`).
  - `feGaussianBlur` with negative `stdDeviation`, `feMorphology` with negative `radius`: the
    input passes through (`CreateBlur`/`CreateMorphology` return no filter;
    `GetFilterResultOrPassThrough`).
  - `mask` referencing a missing or non-mask element: drawn unmasked (`TryGetMaskResourceKey`).
  - Negative `pathLength`: ignored (`TryGetAuthorPathLength`).
  - Nested `svg` with negative width: draws nothing (`GetFragmentViewport`).
  - Negative `textLength` on `text`/`tspan`: ignored (`TryGetOwnTextLength`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneErrorRecovery

/-- A document as a list of elements; `bad` marks an element in error. -/
structure El where
  bad : Bool
  draws : Bool
  deriving DecidableEq

/-- What Svg.Skia (and Chrome) draws: every good element; a bad element contributes nothing. -/
def rendered (es : List El) : List Bool := es.map (fun e => !e.bad && e.draws)

/-- Content after an erroneous element still renders (no truncation). -/
theorem later_content_renders (pre post : List El) (e : El) (_h : e.bad = true) :
    (rendered (pre ++ e :: post)).drop (pre.length + 1) = rendered post := by
  simp [rendered, List.drop_append]

/-- Removing the erroneous element changes nothing else. -/
theorem error_is_local (pre post : List El) (e : El) (h : e.bad = true) :
    rendered (pre ++ e :: post) = rendered pre ++ false :: rendered post := by
  simp [rendered, h]

/-- Filter primitives: an unusable region drops just that primitive. -/
def chain (prims : List (Bool × Nat)) : List Nat := prims.filterMap (fun (ok, p) => if ok then some p else none)

theorem bad_primitive_dropped (pre post : List (Bool × Nat)) (p : Nat) :
    chain (pre ++ (false, p) :: post) = chain pre ++ chain post := by
  simp [chain, List.filterMap_append]

/-- Blur/morphology with negative parameters: pass-through. -/
def blur (sigma : Int) (input : Nat) (blurred : Nat) : Nat := if sigma > 0 then blurred else input

theorem negative_sigma_passes_through (s : Int) (i b : Nat) (h : s < 0) : blur s i b = i := by
  simp [blur]; omega

/-- Optional positive lengths (`pathLength`, `textLength`): non-positive values are ignored. -/
def authorLength (v : Option Int) : Option Int := match v with | some x => if x > 0 then some x else none | none => none

theorem negative_length_ignored (x : Int) (h : x < 0) : authorLength (some x) = none := by
  simp [authorLength]; omega

theorem positive_length_kept (x : Int) (h : 0 < x) : authorLength (some x) = some x := by
  simp [authorLength, h]

/-- Masks: a reference that does not resolve to a mask draws the element unmasked. -/
def maskKey (resolvesToMask : Bool) (key : String) : Option String := if resolvesToMask then some key else none

theorem missing_mask_unmasked (k : String) : maskKey false k = none := rfl

/-- Nested `svg`/`foreignObject` with a negative size: no viewport, nothing drawn. -/
def viewportUsable (w h : Int) : Bool := decide (0 < w) && decide (0 < h)

theorem negative_viewport_draws_nothing (w h : Int) (hw : w < 0) : viewportUsable w h = false := by
  simp [viewportUsable]; omega

/-- Nested `svg` with a negative width: same rule as `foreignObject` (`GetFragmentViewport`). -/
theorem nested_svg_negative_draws_nothing (w h : Int) (hw : w < 0) : viewportUsable w h = false :=
  negative_viewport_draws_nothing w h hw

/-- `feMorphology` with a negative radius passes through like `feGaussianBlur`. -/
theorem negative_radius_passes_through (r : Int) (i m : Nat) (h : r < 0) : blur r i m = i :=
  negative_sigma_passes_through r i m h

/-- `textLength` uses the same positive-length rule as `pathLength`. -/
theorem negative_text_length_ignored (x : Int) (h : x < 0) : authorLength (some x) = none :=
  negative_length_ignored x h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  [ ⟨``later_content_renders, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs", "L17-L43",
      ["implnote.ErrorProcessing#2", "implnote.ErrorProcessing"], "Content after an element in error still renders, as in Chrome."⟩,
    ⟨``error_is_local, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs", "L17-L43",
      ["implnote.ErrorProcessing#2"], "An element in error affects only itself."⟩,
    ⟨``negative_viewport_draws_nothing, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs", "L17-L43",
      ["extend.ForeignObjectElement#1"], "foreignObject with a negative size is not drawn (Chrome)."⟩,
    ⟨``bad_primitive_dropped, .impl, "Svg.SceneGraph/SvgSceneFilterContext", "src/Svg.SceneGraph/SvgSceneFilterContext.cs", "L341-L344",
      ["filters.CommonAttributes#1"], "A primitive with a negative size is dropped from the chain (Chrome)."⟩,
    ⟨``negative_sigma_passes_through, .impl, "Svg.SceneGraph/SvgSceneFilterContext", "src/Svg.SceneGraph/SvgSceneFilterContext.Part08.cs", "L49-L71",
      ["filters.feGaussianBlurElement#1"], "Negative stdDeviation passes the input through (Chrome)."⟩,
    ⟨``negative_radius_passes_through, .impl, "Svg.SceneGraph/SvgSceneFilterContext", "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L294-L324",
      ["filters.feMorphologyElement#1"], "Negative radius passes the input through (Chrome)."⟩,
    ⟨``missing_mask_unmasked, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs", "L125-L138",
      ["masking.Masking#1"], "A missing or non-mask reference draws unmasked (Chrome)."⟩,
    ⟨``negative_length_ignored, .impl, "Svg.SceneGraph/SvgSceneTextCompiler", "src/Svg.SceneGraph/SvgSceneTextCompiler.Part35.cs", "L66-L81",
      ["paths.PathElement#2"], "Negative pathLength is ignored (Chrome)."⟩,
    ⟨``negative_text_length_ignored, .impl, "Svg.SceneGraph/SvgSceneTextCompiler", "src/Svg.SceneGraph/SvgSceneTextCompiler.Part36.cs", "L485-L498",
      ["text.TextElement#1", "text.TSpanElement#4"], "Negative textLength is ignored (Chrome)."⟩,
    ⟨``positive_length_kept, .impl, "Svg.SceneGraph/SvgSceneTextCompiler", "src/Svg.SceneGraph/SvgSceneTextCompiler.Part36.cs", "L485-L498",
      ["text.TextElement#1"], "Positive textLength is honoured."⟩,
    ⟨``nested_svg_negative_draws_nothing, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs", "L156-L178",
      ["struct.SVGElement#3"], "Nested svg with a negative size draws nothing (Chrome)."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneErrorRecovery

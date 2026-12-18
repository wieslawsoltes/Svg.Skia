import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — result bookkeeping and input clipping

  SVG 1.1 §15.7.2 (`result`, `in`): a primitive's output is stored under its `result` name so later
  primitives can reference it; a non-blank `in` naming nothing is an unresolved reference.
  Methods: `GetFilterResult`, `GetFilterResultOrPassThrough`, `IsExplicitUnresolvedInput`,
  `ApplyColourInterpolationAndClip`, `ApplyDisplacementMapInterpolationAndClip`, `ClipFilterInput`.
  Image filters are symbolic terms so that the shape of the produced graph can be stated.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextResults

inductive CS
  | srgb
  | linear
  deriving DecidableEq, Repr

/-- `SvgSceneFilterResult`: key, image filter id, colour space. -/
structure Res where
  key : String
  filter : Nat
  cs : CS
  deriving DecidableEq, Repr

/-- `string.IsNullOrWhiteSpace`. -/
def blank (s : String) : Bool := s.toList.all Char.isWhitespace

/-- `GetFilterResult`: the new result (if a filter was produced) and the updated result table. -/
def getFilterResult (key : String) (produced : Option Nat) (cs : CS) (results : List (String × Res)) :
    Option Res × List (String × Res) :=
  match produced with
  | some f =>
    let r : Res := ⟨key, f, cs⟩
    (some r, if blank key then results else (key, r) :: results)
  | none => (none, results)

/-- A named result is what later lookups of that name return; no filter means no result. -/
theorem named_result_retrievable (key : String) (f : Nat) (cs : CS) (results : List (String × Res))
    (h : blank key = false) :
    (getFilterResult key (some f) cs results).1 = some ⟨key, f, cs⟩ ∧
    ((getFilterResult key (some f) cs results).2).lookup key = some ⟨key, f, cs⟩ := by
  simp [getFilterResult, h]

theorem no_filter_no_result (key : String) (cs : CS) (results : List (String × Res)) :
    getFilterResult key none cs results = (none, results) := rfl

/-- `GetFilterResultOrPassThrough`. -/
def orPassThrough (key : String) (produced : Option Nat) (cs : CS) (pass : Option Res)
    (results : List (String × Res)) : Option Res × List (String × Res) :=
  match produced with
  | some _ => getFilterResult key produced cs results
  | none =>
    match pass with
    | none => (none, results)
    | some p =>
      if blank key then (some p, results)
      else let r : Res := ⟨key, p.filter, p.cs⟩; (some r, (key, r) :: results)

/-- When the primitive yields no filter, its input passes through with the same filter and colour
    space, re-registered under the primitive's own `result` name. -/
theorem pass_through_preserves_input (key : String) (cs : CS) (p : Res) (results : List (String × Res)) :
    ∃ r, (orPassThrough key none cs (some p) results).1 = some r ∧ r.filter = p.filter ∧ r.cs = p.cs ∧
      (blank key = false → (orPassThrough key none cs (some p) results).2.lookup key = some r) := by
  unfold orPassThrough
  cases h : blank key
  · exact ⟨⟨key, p.filter, p.cs⟩, by simp, rfl, rfl, fun _ => by simp⟩
  · exact ⟨p, by simp, rfl, rfl, fun h' => by simp at h'⟩

theorem produced_filter_wins (key : String) (f : Nat) (cs : CS) (pass : Option Res) (results : List (String × Res)) :
    orPassThrough key (some f) cs pass results = getFilterResult key (some f) cs results := rfl

/-- `IsExplicitUnresolvedInput`. -/
def explicitUnresolved (key : String) (r : Option Res) : Bool := !blank key && r.isNone

theorem explicit_unresolved_iff (key : String) (r : Option Res) :
    explicitUnresolved key r = true ↔ blank key = false ∧ r = none := by
  cases r <;> simp [explicitUnresolved]

/-! ## Colour-space conversion and clipping of inputs -/

/-- Symbolic image filters: a stored result, sRGB↔linear conversions, an identity crop. -/
inductive F
  | src (n : Nat)
  | toLinear (i : Option F)
  | toSrgb (i : Option F)
  | crop (i : Option F)
  deriving Repr

/-- `ApplyColourInterpolation` (`implicit` = the input is left implicit for `SourceGraphic`). -/
def applyCI (i : Res) (dst : CS) (allowImplicit : Bool) : Option F :=
  let useImplicit := allowImplicit && i.key == "SourceGraphic"
  let inner : Option F := if useImplicit then none else some (.src i.filter)
  match i.cs, dst with
  | .srgb, .srgb => inner
  | .linear, .linear => inner
  | .srgb, .linear => some (.toLinear inner)
  | .linear, .srgb => some (.toSrgb inner)

/-- `ApplyColourInterpolationAndClip`; `shouldClip` is `IsUsableRegion(clip) && !AreSameRegion(inputRegion, clip)`. -/
def applyCIClip (input : Option Res) (dst : CS) (shouldClip allowImplicit : Bool) : Option F :=
  match input with
  | none => none
  | some i =>
    let f := applyCI i dst (allowImplicit && !shouldClip)
    if f.isNone && (!shouldClip || !allowImplicit || i.key != "SourceGraphic") then none
    else if shouldClip then some (.crop f) else f

theorem apply_ci_no_implicit_some (i : Res) (dst : CS) : (applyCI i dst false).isSome = true := by
  unfold applyCI; cases i.cs <;> cases dst <;> simp

/-- A present input is always cropped to the primitive subregion when the regions differ. -/
theorem clip_wraps_crop (i : Res) (dst : CS) (imp : Bool) :
    ∃ g, applyCIClip (some i) dst true imp = some (.crop (some g)) := by
  have h := apply_ci_no_implicit_some i dst
  simp only [applyCIClip, Bool.not_true, Bool.and_false]
  rcases hf : applyCI i dst false with _ | g
  · simp [hf] at h
  · exact ⟨g, by simp⟩

/-- Same colour space, no clip, explicit input: the stored filter is used as is. -/
theorem same_space_unclipped_passthrough (i : Res) :
    applyCIClip (some i) i.cs false false = some (.src i.filter) := by
  obtain ⟨k, f, cs⟩ := i
  cases cs <;> simp [applyCIClip, applyCI]

/-- An sRGB input feeding a linearRGB primitive is converted to linear (and vice versa). -/
theorem space_mismatch_converted (k : String) (f : Nat) :
    applyCIClip (some ⟨k, f, .srgb⟩) .linear false false = some (.toLinear (some (.src f))) ∧
    applyCIClip (some ⟨k, f, .linear⟩) .srgb false false = some (.toSrgb (some (.src f))) := by
  simp [applyCIClip, applyCI]

/-- `ClipFilterInput`: crop or pass through; never a colour conversion. -/
def clipFilterInput (input : Option Res) (shouldClip : Bool) : Option F :=
  match input with
  | none => none
  | some i => if shouldClip then some (.crop (some (.src i.filter))) else some (.src i.filter)

theorem clip_filter_input_shape (input : Option Res) (sc : Bool) :
    clipFilterInput input sc = input.map (fun i => if sc then .crop (some (.src i.filter)) else .src i.filter) := by
  cases input <;> cases sc <;> rfl

/-- `ApplyDisplacementMapInterpolationAndClip`: a linear-gamma PNG `feImage` map is not re-linearised. -/
def displacementInput (input : Option Res) (dst : CS) (shouldClip : Bool) (linearPng : Nat → Bool) : Option F :=
  match input with
  | some i => if dst = .linear && i.cs = .srgb && linearPng i.filter then clipFilterInput input shouldClip
    else applyCIClip input dst shouldClip false
  | none => applyCIClip input dst shouldClip false

theorem linear_png_map_not_reconverted (k : String) (f : Nat) (sc : Bool) (lp : Nat → Bool) (h : lp f = true) :
    displacementInput (some ⟨k, f, .srgb⟩) .linear sc lp = clipFilterInput (some ⟨k, f, .srgb⟩) sc := by
  simp [displacementInput, h]

theorem ordinary_map_converted (i : Res) (dst : CS) (sc : Bool) (lp : Nat → Bool) (h : lp i.filter = false) :
    displacementInput (some i) dst sc lp = applyCIClip (some i) dst sc false := by
  simp [displacementInput, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``named_result_retrievable, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L248-L261", ["filters.CommonAttributes", "attribute.result"],
      "A result stored under a non-blank result name is returned by later lookups of that name."⟩,
    ⟨``no_filter_no_result, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L248-L261", ["attribute.result"],
      "No image filter means no result and an unchanged result table."⟩,
    ⟨``pass_through_preserves_input, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L263-L288", ["attribute.result"],
      "A pass-through result keeps the input's filter and colour space and is stored under the result name."⟩,
    ⟨``produced_filter_wins, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L263-L288", ["attribute.result"],
      "A produced filter is registered exactly as by GetFilterResult."⟩,
    ⟨``explicit_unresolved_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L243-L246", ["attribute.in"],
      "An input is explicitly unresolved exactly when its key is non-blank and nothing resolved."⟩,
    ⟨``clip_wraps_crop, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L386-L411", ["filters.FilterPrimitiveSubRegion"],
      "A present input is cropped to the primitive subregion whenever clipping is required."⟩,
    ⟨``same_space_unclipped_passthrough, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L386-L411", ["property.color-interpolation-filters"],
      "An input already in the target colour space and region is passed through unchanged."⟩,
    ⟨``space_mismatch_converted, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L386-L411", ["property.color-interpolation-filters"],
      "Inputs are converted between sRGB and linearRGB to match color-interpolation-filters."⟩,
    ⟨``clip_filter_input_shape, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L429-L440", ["filters.FilterPrimitiveSubRegion"],
      "ClipFilterInput crops or passes the input through and never converts its colour space."⟩,
    ⟨``linear_png_map_not_reconverted, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L413-L427",
      ["filters.feDisplacementMapElement", "property.color-interpolation-filters"],
      "A linear-gamma PNG displacement map is clipped but not re-linearised."⟩,
    ⟨``ordinary_map_converted, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L413-L427", ["filters.feDisplacementMapElement"],
      "Other displacement maps go through the regular colour-space conversion and clip."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextResults

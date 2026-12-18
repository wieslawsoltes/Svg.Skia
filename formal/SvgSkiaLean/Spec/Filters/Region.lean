import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # SVG 1.1 §15.1–15.7 Filter element, `filter` property, regions, `in`/`result` chaining

  * default filter region (`filterUnits="objectBoundingBox"`): `-10%, -10%, 120%, 120%`;
    `primitiveUnits` defaults to `userSpaceOnUse`; `filterRes` negative = error, zero = disabled;
  * a `filter` reference to a missing/non-filter element ⇒ the element is not rendered;
  * primitive subregion default: union of the referenced inputs' subregions, or the whole filter
    region if there are no inputs, a standard input is referenced, or the primitive is `feTile`;
    subregions are hard clips;
  * `in` resolution: explicit keyword / closest *preceding* `result`; missing `in` ⇒
    `SourceGraphic` for the first primitive, previous result otherwise; forward references error;
  * `BackgroundImage` is only available below an ancestor with `enable-background: new`.
-/

namespace SvgSkiaLean.Spec.Filters.Region
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Core.Models.Geometry

/-- Filter region in bounding-box fractions (`filterUnits = objectBoundingBox`). -/
def filterRegion (bb : Rect) (x y w h : Rat) : Rect :=
  ⟨bb.l + x * bb.width, bb.t + y * bb.height, bb.l + (x + w) * bb.width, bb.t + (y + h) * bb.height⟩

def defaultFilterRegion (bb : Rect) : Rect := filterRegion bb (-1 / 10) (-1 / 10) (12 / 10) (12 / 10)

theorem default_filter_region (bb : Rect) (hw : 0 ≤ bb.width) (hh : 0 ≤ bb.height) :
    bb.subset (defaultFilterRegion bb) ∧
    (defaultFilterRegion bb).width = 12 / 10 * bb.width ∧
    (defaultFilterRegion bb).height = 12 / 10 * bb.height := by
  simp only [defaultFilterRegion, filterRegion, Rect.subset, Rect.width, Rect.height] at *
  refine ⟨⟨?_, ?_, ?_, ?_⟩, ?_, ?_⟩ <;> grind

/-- `filterRes`: `none` = error, `some false` = filter disabled. -/
def filterResStatus (rx ry : Int) : Option Bool :=
  if rx < 0 ∨ ry < 0 then none else some (decide (0 < rx ∧ 0 < ry))

theorem filter_res_status : filterResStatus (-1) 5 = none ∧ filterResStatus 0 5 = some false ∧
    filterResStatus 4 5 = some true := by decide

/-- `filter` property: a reference that does not resolve to a `filter` element suppresses
    rendering of the element; `none` renders normally. -/
inductive FilterRef | none | ref (resolvesToFilter : Bool)
  deriving Repr, DecidableEq

def elementRendered : FilterRef → Bool
  | .none => true
  | .ref ok => ok

theorem invalid_filter_reference : elementRendered (.ref false) = false ∧
    elementRendered .none = true := by decide

inductive StdInput | sourceGraphic | sourceAlpha | backgroundImage | backgroundAlpha
  | fillPaint | strokePaint
  deriving Repr, DecidableEq

inductive InRef | std (s : StdInput) | named (n : String) | implicit
  deriving Repr, DecidableEq

/-- What a primitive's input resolves to. -/
inductive Source | std (s : StdInput) | primitive (index : Nat) | error
  deriving Repr, DecidableEq

/-- Index of the closest preceding primitive (among `results[0..i)`) with that result name. -/
def closestPreceding (results : List (Option String)) (i : Nat) (n : String) : Option Nat :=
  ((List.range i).filter (fun j => results[j]? == some (some n))).getLast?

def resolveIn (results : List (Option String)) (i : Nat) : InRef → Source
  | .std s => .std s
  | .implicit => if i = 0 then .std .sourceGraphic else .primitive (i - 1)
  | .named n => match closestPreceding results i n with
    | some j => .primitive j
    | none => .error

/-- Chaining rules: implicit input of the first primitive is `SourceGraphic`, later ones take
    the previous result; duplicate names bind to the closest preceding primitive; forward
    references are errors. -/
theorem in_chaining_rules :
    let rs := [some "a", none, some "a", some "b"]
    resolveIn rs 0 .implicit = .std .sourceGraphic ∧ resolveIn rs 3 .implicit = .primitive 2 ∧
    resolveIn rs 3 (.named "a") = .primitive 2 ∧ resolveIn rs 2 (.named "a") = .primitive 0 ∧
    resolveIn rs 1 (.named "b") = .error := by decide

/-- A resolved named input always refers to an earlier primitive. -/
theorem named_input_is_earlier (rs : List (Option String)) (i j : Nat) (n : String)
    (h : resolveIn rs i (.named n) = .primitive j) : j < i := by
  simp only [resolveIn] at h
  split at h
  · rename_i k hk
    cases h
    have hmem := List.mem_of_getLast? hk
    simp only [List.mem_filter, List.mem_range] at hmem
    exact hmem.1
  · cases h

/-- Default primitive subregion. -/
def defaultSubregion (filterRegion : Rect) (isTile : Bool) (inputs : List (Option Rect)) : Rect :=
  if isTile || inputs.isEmpty || inputs.any Option.isNone then filterRegion
  else (inputs.filterMap id).foldl Rect.union (match inputs.head? with
    | some (some r) => r
    | _ => filterRegion)

theorem default_subregion_rules (fr r1 r2 : Rect) :
    defaultSubregion fr false [] = fr ∧ defaultSubregion fr true [some r1] = fr ∧
    defaultSubregion fr false [some r1, none] = fr ∧
    defaultSubregion fr false [some r1, some r2] = (r1.union r1).union r2 := by
  simp [defaultSubregion]

/-- The union default contains every referenced subregion. -/
theorem union_contains_inputs (r1 r2 : Rect) :
    r1.subset ((r1.union r1).union r2) ∧ r2.subset ((r1.union r1).union r2) := by
  rw [rect_union_idem]
  exact ⟨rect_union_contains_left _ _, rect_union_contains_right _ _⟩

/-- `enable-background` on the ancestor chain (nearest first): `true` = `new`. -/
def backgroundAvailable (chain : List Bool) : Bool := chain.any id

theorem background_needs_new : backgroundAvailable [false, false] = false ∧
    backgroundAvailable [false, true, false] = true := by decide

/-- Content must explicitly opt in: without an `enable-background: new` ancestor the background
  image is never available, and any such ancestor makes it available. -/
theorem background_requires_explicit_new (pre post : List Bool) :
    ((∀ b ∈ pre, b = false) → backgroundAvailable pre = false) ∧
    backgroundAvailable (pre ++ true :: post) = true := by
  refine ⟨fun h => ?_, by simp [backgroundAvailable]⟩
  simp only [backgroundAvailable, List.any_eq_false, id_eq]
  intro b hb; simp [h b hb]

/-- `BackgroundImage` input: the accumulated background if enabled, else transparent black. -/
def backgroundInput {Img : Type} (chain : List Bool) (accumulated transparent : Img) : Img :=
  if backgroundAvailable chain then accumulated else transparent

theorem background_input_rules {Img : Type} (chain : List Bool) (acc tr : Img) :
    ((∀ b ∈ chain, b = false) → backgroundInput chain acc tr = tr) ∧
    (true ∈ chain → backgroundInput chain acc tr = acc) := by
  refine ⟨fun h => ?_, fun h => ?_⟩
  · simp [backgroundInput, (background_requires_explicit_new chain []).1 h]
  · obtain ⟨pre, post, rfl⟩ := List.append_of_mem h
    simp [backgroundInput, (background_requires_explicit_new pre post).2]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  [ ⟨``default_filter_region, .spec, s, "spec:filters.html#FilterEffectsRegion", "-",
      ["filters.FilterEffectsRegion", "filters.FilterElement", "element.filter",
       "attribute.filterUnits", "attribute.primitiveUnits", "attribute.x", "attribute.y",
       "attribute.width", "attribute.height", "filters.InterfaceSVGFilterElement"],
      "Default filter region is -10%/-10%/120%/120% of the bounding box."⟩,
    ⟨``filter_res_status, .spec, s, "spec:filters.html#FilterEffectsRegion", "-",
      ["filters.FilterEffectsRegion", "attribute.filterRes"],
      "filterRes: negative is an error, zero disables the filter."⟩,
    ⟨``invalid_filter_reference, .spec, s, "spec:filters.html#FilterProperty", "-",
      ["filters.FilterProperty", "property.filter", "filters.Introduction", "filters.Chapter"],
      "A filter reference to a non-filter suppresses rendering of the element."⟩,
    ⟨``in_chaining_rules, .spec, s, "spec:filters.html#CommonAttributes", "-",
      ["filters.CommonAttributes", "attribute.in", "attribute.result", "attribute.in2",
       "filters.FilterPrimitivesOverview", "filters.FilterPrimitivesOverviewIntro",
       "filters.AnExample", "filters.InterfaceSVGFilterPrimitiveStandardAttributes"],
      "in/result chaining: SourceGraphic first, previous result later, closest preceding name."⟩,
    ⟨``named_input_is_earlier, .spec, s, "spec:filters.html#CommonAttributes", "-",
      ["filters.CommonAttributes", "attribute.in"],
      "Named inputs only resolve to earlier primitives (no forward references)."⟩,
    ⟨``default_subregion_rules, .spec, s, "spec:filters.html#FilterPrimitiveSubRegion", "-",
      ["filters.FilterPrimitiveSubRegion"],
      "Default subregion: whole filter region for no/standard inputs or feTile, else the union."⟩,
    ⟨``union_contains_inputs, .spec, s, "spec:filters.html#FilterPrimitiveSubRegion", "-",
      ["filters.FilterPrimitiveSubRegion"],
      "The default union subregion contains every referenced subregion."⟩,
    ⟨``background_needs_new, .spec, s, "spec:filters.html#AccessingBackgroundImage", "-",
      ["filters.AccessingBackgroundImage#1", "filters.AccessingBackgroundImage", "property.enable-background"],
      "BackgroundImage is only available below enable-background:new."⟩,
    ⟨``background_requires_explicit_new, .spec, s, "spec:filters.html#AccessingBackgroundImage", "-",
      ["filters.AccessingBackgroundImage#1", "property.enable-background"],
      "For every ancestor chain: background access needs an explicit enable-background:new."⟩,
    ⟨``background_input_rules, .spec, s, "spec:filters.html#AccessingBackgroundImage", "-",
      ["filters.AccessingBackgroundImage#1"],
      "BackgroundImage is the accumulated background only when explicitly enabled."⟩ ]

end SvgSkiaLean.Spec.Filters.Region

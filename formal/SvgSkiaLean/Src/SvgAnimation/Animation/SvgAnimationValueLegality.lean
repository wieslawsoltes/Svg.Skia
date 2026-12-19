import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part10.cs (and Part03/Part05) — legal animation values

  SVG 1.1 19.2.9 (animate.ValueAttributes#10–#12), 19.2.13 (animate.SetElement#1) and 19.2.12
  (animate.AnimateMotionElement#4): animation values must be legal for the target attribute, and
  `animateMotion` values must be x, y pairs; otherwise the animation is in error. Chrome, checked
  over HTTP, then ignores the animation entirely, so the base value shows. Svg.Skia now does the
  same. `AreAuthoredValuesLegal` checks the authored `values` (or `from` and `to`/`by`, or the `to`
  of `set`), and caches the result on the binding. `animate`, `set` and the composed-frame path
  return no value when it fails. `ResolveMotionCoordinatePoints` returns no points when any pair is
  malformed.

  Legality per attribute (`IsLegalAnimationValue`):
  - `inherit` is always legal.
  - Closed keyword properties (`visibility`, `display`) must be one of their keywords.
  - `d` must tokenise and start with a moveto.
  - `<number>` attributes reject anything else, including percentages, as Chrome does.
  - Lengths, paints and enums must parse.
  - Free-form strings and untyped attributes accept any value.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationValueLegality

/-- Abstract values: what the parsers see. -/
inductive Val
  | inherit | number | percentage | length | colour | paintUrl | none | garbage
  | keyword (k : String) | pathData (startsWithMoveto : Bool)
  deriving DecidableEq

inductive AttrType | number | length | paint | enumeration | keywords (ks : List String) | path | freeString
  deriving DecidableEq

/-- `IsLegalAnimationValue`. -/
def legal : AttrType → Val → Bool
  | _, .inherit => true
  | .freeString, _ => true
  | .keywords ks, .keyword k => ks.contains k
  | .keywords _, _ => false
  | .path, .pathData m => m
  | .path, _ => false
  | .number, .number => true
  | .number, _ => false
  | .length, v => v == .number || v == .length || v == .percentage
  | .paint, v => v == .colour || v == .paintUrl || v == .none
  | .enumeration, v => match v with | .keyword _ => true | _ => false

/-- `AreLegalAnimationValues`: every authored value must be legal. -/
def allLegal (t : AttrType) (vs : List Val) : Bool := vs.all (legal t)

/-- The animation's contribution: `none` (base value shows) when any value is illegal. -/
def contribution (t : AttrType) (vs : List Val) (sampled : Val) : Option Val :=
  if allLegal t vs then some sampled else none

/-- One illegal value anywhere in `values` disables the whole animation (Chrome). -/
theorem any_illegal_disables (t : AttrType) (vs : List Val) (v sampled : Val) (hv : v ∈ vs) (hbad : legal t v = false) :
    contribution t vs sampled = none := by
  have : allLegal t vs = false := by
    simp only [allLegal, List.all_eq_false]
    exact ⟨v, hv, by simp [hbad]⟩
  simp [contribution, this]

/-- With all values legal, the sampled value is applied. -/
theorem all_legal_applies (t : AttrType) (vs : List Val) (sampled : Val) (h : allLegal t vs = true) :
    contribution t vs sampled = some sampled := by
  simp [contribution, h]

theorem inherit_always_legal (t : AttrType) : legal t .inherit = true := by cases t <;> rfl

/-- Free-form string attributes accept any value. -/
theorem free_string_accepts_all (v : Val) : legal .freeString v = true := by cases v <;> rfl

/-- `width values="10;foo;100"`: the base value shows. -/
theorem width_foo_disabled : contribution .length [.number, .garbage, .number] .number = none := by decide

/-- `<number>` rejects percentages: Chrome ignores `opacity values="0;50%;1"`. -/
theorem number_rejects_percentage : legal .number .percentage = false := rfl

/-- Lengths accept percentages (`width="50%"`). -/
theorem length_accepts_percentage : legal .length .percentage = true := rfl

def visibilityKeywords : List String := ["visible", "hidden", "collapse"]

theorem visibility_keywords :
    legal (.keywords visibilityKeywords) (.keyword "hidden") = true ∧
    legal (.keywords visibilityKeywords) (.keyword "sideways") = false := by decide

/-- Enumerations accept their keyword names (`IsEnumName`, case-insensitive). -/
theorem enumeration_accepts_names (k : String) : legal .enumeration (.keyword k) = true := rfl

theorem enumeration_rejects_garbage : legal .enumeration .garbage = false := rfl

/-- Path data must start with a moveto. -/
theorem path_needs_moveto : legal .path (.pathData false) = false ∧ legal .path (.pathData true) = true := ⟨rfl, rfl⟩

theorem paint_values :
    legal .paint .colour = true ∧ legal .paint .paintUrl = true ∧ legal .paint .none = true ∧
    legal .paint .garbage = false := by decide

/-- `set` validates its single `to` value. -/
theorem set_illegal_to_disabled (t : AttrType) (v : Val) (h : legal t v = false) : contribution t [v] v = none :=
  any_illegal_disables t [v] v v (by simp) h

/-! ### animateMotion pairs -/

/-- `ResolveMotionCoordinatePoints` over parsed pairs (`none` = malformed). -/
def motionPoints : List (Option (Int × Int)) → List (Int × Int)
  | [] => []
  | ps => if ps.all Option.isSome then ps.filterMap id else []

/-- One malformed pair yields no points, so the motion contributes nothing. -/
theorem malformed_pair_no_points (ps : List (Option (Int × Int))) (h : none ∈ ps) : motionPoints ps = [] := by
  cases ps with
  | nil => rfl
  | cons p ps =>
    have : (p :: ps).all Option.isSome = false := by
      simp only [List.all_eq_false]
      exact ⟨none, h, by simp⟩
    simp [motionPoints, this]

/-- Well-formed pairs are kept in order. -/
theorem well_formed_pairs_kept : motionPoints [some (0, 0), some (50, 0), some (100, 0)] = [(0, 0), (50, 0), (100, 0)] := by
  decide

/-! ### Authored values and caching -/

/-- `AuthoredValues`: `values` wins; otherwise `from` then `to`, else `by`. -/
def authored (values : List Val) (fromV toV byV : Option Val) : List Val :=
  if values.isEmpty then fromV.toList ++ (match toV with | some t => [t] | none => byV.toList) else values

theorem values_win (vs : List Val) (h : vs ≠ []) (f t b : Option Val) : authored vs f t b = vs := by
  cases vs with
  | nil => exact absurd rfl h
  | cons _ _ => rfl

theorem to_over_by (f : Option Val) (t b : Val) : authored [] f (some t) (some b) = f.toList ++ [t] := rfl

/-- `GetAuthoredValuesLegal`: computed once per binding, then reused. -/
def cached (memo : Option Bool) (compute : Bool) : Bool × Option Bool :=
  match memo with
  | some r => (r, some r)
  | none => (compute, some compute)

theorem cache_reused (r c : Bool) : (cached (some r) c).1 = r := rfl
theorem cache_filled (c : Bool) : (cached none c).2 = some c := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part10.cs"
  let r := ["animate.ValueAttributes#10", "animate.ValueAttributes#11", "animate.ValueAttributes#12"]
  [ ⟨``any_illegal_disables, .impl, s, f, "L28-L48", r, "One illegal authored value disables the animation (Chrome)."⟩,
    ⟨``all_legal_applies, .impl, s, f, "L28-L48", r, "With legal values the sampled value applies."⟩,
    ⟨``values_win, .impl, s, f, "L50-L76", r, "values takes precedence over from/to/by."⟩,
    ⟨``to_over_by, .impl, s, f, "L50-L76", r, "Without values: from, then to (else by)."⟩,
    ⟨``width_foo_disabled, .impl, s, f, "L78-L89", r, "values=\"10;foo;100\" on width is ignored."⟩,
    ⟨``inherit_always_legal, .impl, s, f, "L96-L154", r, "inherit is always legal."⟩,
    ⟨``free_string_accepts_all, .impl, s, f, "L96-L154", ["animate.ValueAttributes#11"], "Free-form strings accept any value."⟩,
    ⟨``number_rejects_percentage, .impl, s, f, "L96-L154", r, "<number> rejects percentages, as Chrome."⟩,
    ⟨``length_accepts_percentage, .impl, s, f, "L96-L154", r, "Lengths accept percentages."⟩,
    ⟨``visibility_keywords, .impl, s, f, "L9-L22", r, "visibility/display accept only their keywords."⟩,
    ⟨``path_needs_moveto, .impl, s, f, "L96-L154", r ++ ["paths.PathElement#1"], "Path data values must start with a moveto."⟩,
    ⟨``enumeration_accepts_names, .impl, s, f, "L173-L184", r, "Enumerations accept their keyword names."⟩,
    ⟨``enumeration_rejects_garbage, .impl, s, f, "L96-L154", r, "Enumerations reject other values."⟩,
    ⟨``paint_values, .impl, s, f, "L160-L171", r, "Paints: colour, url(), none legal; garbage illegal."⟩,
    ⟨``set_illegal_to_disabled, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part03.cs", "L127-L141",
      ["animate.SetElement#1"], "set with an illegal to value applies nothing."⟩,
    ⟨``malformed_pair_no_points, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part05.cs", "L458-L518",
      ["animate.AnimateMotionElement#4"], "One malformed animateMotion pair disables the motion."⟩,
    ⟨``well_formed_pairs_kept, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part05.cs", "L458-L518",
      ["animate.AnimateMotionElement#4"], "Well-formed pairs are kept in order."⟩,
    ⟨``cache_reused, .perf, s, "src/Svg.Animation/Animation/SvgAnimationController.cs", "L202-L206", [],
      "Legality is computed once per binding and reused every frame."⟩,
    ⟨``cache_filled, .perf, s, "src/Svg.Animation/Animation/SvgAnimationController.cs", "L202-L206", [],
      "The first frame fills the legality cache."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationValueLegality

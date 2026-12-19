import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part07.cs — paced distances and interpolation

  * `calcMode="paced"` (SVG 1.1 §19.2.9): `TryResolvePacedSegment` maps progress to the segment
    containing `progress · total` of the summed segment lengths; distances are absolute differences
    (scalars, same-unit lengths), Euclidean (number lists, transforms, points) or RGBA-Euclidean (colours).
  * `TryInterpolateValue`: interpolation order — forced colour, typed value, colour, path data
    (`d` only), number list, length, number; `currentColor`/`inherit` resolve before interpolating
    colours; inherited colours come from the nearest ancestor that defines one.
  * Path data interpolates only between structurally identical paths (same commands, same arity).
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerDistances

/-! ## Paced segment -/

def prefixSum : List Nat → Nat → Nat
  | [], _ => 0
  | _, 0 => 0
  | l :: ls, n + 1 => l + prefixSum ls n

/-- The segment containing `target`: the first `i` whose end `prefix(i+1)` reaches it, else the last. -/
def pacedSegment (lengths : List Nat) (target : Nat) : Option Nat :=
  if lengths.isEmpty ∨ lengths.sum = 0 then none
  else some (((List.range lengths.length).find? fun i => target ≤ prefixSum lengths (i + 1)).getD (lengths.length - 1))

theorem paced_zero_total_fails (ls : List Nat) (h : ls.sum = 0) (t : Nat) : pacedSegment ls t = none := by
  simp [pacedSegment, h]

theorem paced_segment_valid (ls : List Nat) (t i : Nat) (h : pacedSegment ls t = some i) : i < ls.length := by
  unfold pacedSegment at h
  split at h
  · simp at h
  · rename_i hne
    simp at h; subst h
    have hl : 0 < ls.length := by
      cases ls with
      | nil => simp at hne
      | cons _ _ => simp
    cases hf : (List.range ls.length).find? (fun i => decide (t ≤ prefixSum ls (i + 1))) with
    | none => simp; omega
    | some j => have := List.mem_of_find?_eq_some hf; simp at this; simpa using this

/-- Equal segment lengths make paced timing linear: half-way is the end of the first of two equal segments. -/
theorem paced_equal_segments_example : pacedSegment [10, 10] 10 = some 0 ∧ pacedSegment [10, 10] 11 = some 1 := by decide

theorem paced_skips_zero_length : pacedSegment [0, 10] 5 = some 1 := by decide

/-! ## Distances -/

def sqDist (a b : List Int) : Int := ((a.zip b).map fun p => (p.2 - p.1) * (p.2 - p.1)).sum

theorem sq_dist_self (a : List Int) : sqDist a a = 0 := by
  unfold sqDist
  induction a with
  | nil => rfl
  | cons x xs ih => simp [List.zip_cons_cons] at ih ⊢; simpa using ih

theorem int_mul_self_nonneg (x : Int) : 0 ≤ x * x := by
  rcases Int.le_total 0 x with h | h
  · exact Int.mul_nonneg h h
  · have := Int.mul_nonneg (Int.neg_nonneg_of_nonpos h) (Int.neg_nonneg_of_nonpos h)
    rwa [Int.neg_mul_neg] at this

theorem sq_dist_nonneg (a b : List Int) : 0 ≤ sqDist a b := by
  unfold sqDist
  generalize a.zip b = ps
  induction ps with
  | nil => simp
  | cons p ps ih => simp only [List.map_cons, List.sum_cons]; have : 0 ≤ (p.2 - p.1) * (p.2 - p.1) := int_mul_self_nonneg (p.2 - p.1); omega

/-- `TryResolveNumberListDistance`: equal, non-zero lengths only. -/
def numberListDistance (a b : List Int) : Option Int := if a.isEmpty ∨ a.length ≠ b.length then none else some (sqDist a b)

theorem number_list_length_mismatch (a b : List Int) (h : a.length ≠ b.length) : numberListDistance a b = none := by
  simp [numberListDistance, h]

/-- `TryResolveTypedPacedDistance` / unit fallback: lengths of different unit types have no distance. -/
def unitDistance (ua ub : Nat) (a b : Int) : Option Nat := if ua = ub then some (b - a).natAbs else none

theorem mixed_units_no_distance (ua ub : Nat) (a b : Int) (h : ua ≠ ub) : unitDistance ua ub a b = none := by
  simp [unitDistance, h]

theorem unit_distance_symmetric (u : Nat) (a b : Int) : unitDistance u u a b = unitDistance u u b a := by
  simp [unitDistance]; omega

/-- `ResolveTransformDistance`: both sides are padded to the expected arity before measuring. -/
def padTo (n : Nat) (dflt : Int) (vs : List Int) : List Int := (List.range n).map fun i => vs.getD i dflt

theorem pad_length (n : Nat) (d : Int) (vs : List Int) : (padTo n d vs).length = n := by simp [padTo]

/-- `TryResolvePacedDistance` priority. -/
inductive Kind | forcedColor | typed | numberList | color | unit | none
  deriving DecidableEq, Repr

def distanceKind (forcedColorOk typedOk listOk colorOk unitOk : Bool) : Kind :=
  if forcedColorOk then .forcedColor else if typedOk then .typed else if listOk then .numberList
  else if colorOk then .color else if unitOk then .unit else .none

theorem forced_color_first (a b c d : Bool) : distanceKind true a b c d = .forcedColor := rfl

theorem no_distance (_x : Unit) : distanceKind false false false false false = .none := rfl

/-! ## keySplines progress -/

/-- `ResolveSplineProgress`: endpoints (and out-of-range values) are clamped, never eased. -/
def splineProgress (ease : Int → Int) (hasSpline : Bool) (p : Int) : Int :=
  if p ≤ 0 ∨ p ≥ 100 then max 0 (min 100 p) else if hasSpline then ease p else p

theorem spline_endpoints_fixed (e : Int → Int) (h : Bool) : splineProgress e h 0 = 0 ∧ splineProgress e h 100 = 100 := by
  simp [splineProgress]; omega

theorem missing_spline_linear (e : Int → Int) (p : Int) (h1 : 0 < p) (h2 : p < 100) : splineProgress e false p = p := by
  simp [splineProgress]; omega

/-! ## Interpolation chain -/

inductive Interp | color | typed | path | numberList | unit | number | none
  deriving DecidableEq, Repr

/-- `TryInterpolateValue`; `isD` = the attribute is `d`. -/
def interpolation (forced colorOk typedOk isD pathOk listOk unitOk numOk : Bool) : Interp :=
  if forced && colorOk then .color else if typedOk then .typed else if colorOk then .color
  else if isD && pathOk then .path else if listOk then .numberList else if unitOk then .unit
  else if numOk then .number else .none

theorem path_only_for_d (c t l u n : Bool) (hc : c = false) (ht : t = false) :
    interpolation false c t false true l u n ≠ .path := by
  subst hc; subst ht; simp [interpolation]; split <;> (try split) <;> (try split) <;> simp

theorem typed_before_number_list (f c l u n p d : Bool) (h : (f && c) = false) :
    interpolation f c true d p l u n = .typed := by
  simp [interpolation, h]

/-- `IsColorKeyword` / `ResolveColorKeywordValue`: `currentColor` and `inherit` are replaced by
    concrete colours when one can be found, otherwise kept. -/
inductive Kw | currentColor | inherit | other
  deriving DecidableEq, Repr

def resolveKeyword (kw : Kw) (current inherited : Option String) (v : String) : String :=
  match kw with
  | .currentColor => current.getD v
  | .inherit => inherited.getD v
  | .other => v

/-- `IsColorKeyword`: exactly `currentColor` and `inherit` (case-insensitive). -/
def isColorKeyword (kw : Kw) : Bool := kw != .other

theorem color_keywords : isColorKeyword .currentColor ∧ isColorKeyword .inherit ∧ !isColorKeyword .other := by decide

theorem plain_value_unchanged (c i : Option String) (v : String) : resolveKeyword .other c i v = v := rfl

theorem unresolved_keyword_kept (v : String) : resolveKeyword .currentColor none none v = v := rfl

/-- `TryGetInheritedColor`: the nearest ancestor with a colour wins. -/
def inheritedColor (ancestors : List (Option String)) : Option String := ancestors.findSome? id

theorem nearest_ancestor_wins (c : String) (rest : List (Option String)) : inheritedColor (some c :: rest) = some c := rfl

theorem skips_undefined_ancestor (rest : List (Option String)) : inheritedColor (none :: rest) = inheritedColor rest := rfl

/-- `TryGetAnimatedFrameColor`: without frame attributes there is no animated colour. -/
def frameColor (frame : Option (String → Option String)) (key : String) : Option String := frame.bind (· key)

theorem no_frame_no_color (k : String) : frameColor none k = none := rfl

/-- `TryGetPaintAttribute`: which attributes are paint-valued for which element kinds. -/
inductive Elem | visual | stop | gradient | dropShadow | other
  deriving DecidableEq, Repr

def paintAttribute (attr : String) (e : Elem) : Bool :=
  attr == "color" || ((attr == "fill" || attr == "stroke") && e == .visual) ||
  (attr == "stop-color" && (e == .stop || e == .gradient)) || (attr == "flood-color" && e == .dropShadow)

theorem color_always_paint (e : Elem) : paintAttribute "color" e = true := by cases e <;> rfl

theorem fill_needs_visual : paintAttribute "fill" .stop = false := by decide

/-! ## Number lists and path data -/

/-- `TryInterpolateNumberList`: element-wise `from + (to − from)·p` (p in percent). -/
def lerpList (a b : List Int) (p : Int) : Option (List Int) :=
  if a.isEmpty ∨ a.length ≠ b.length then none else some ((a.zip b).map fun q => q.1 + (q.2 - q.1) * p / 100)

theorem lerp_list_start (a b : List Int) (h : a ≠ []) (hl : a.length = b.length) : lerpList a b 0 = some a := by
  have : ¬ (a.isEmpty = true ∨ a.length ≠ b.length) := by cases a <;> simp_all
  simp only [lerpList, this, ite_false, Int.mul_zero, Int.zero_ediv, Int.add_zero, Option.some.injEq]
  clear this h
  induction a generalizing b with
  | nil => rfl
  | cons x xs ih =>
    cases b with
    | nil => simp at hl
    | cons y ys => simp at hl; simp [ih ys hl]

theorem lerp_list_mismatch (a b : List Int) (p : Int) (h : a.length ≠ b.length) : lerpList a b p = none := by
  simp [lerpList, h]

/-- `TryInterpolatePathData` over tokens: commands must agree, numbers interpolate. -/
inductive Tok | cmd (c : Char) | num (n : Int)
  deriving DecidableEq, Repr

def lerpTok (p : Int) : Tok → Tok → Option Tok
  | .cmd a, .cmd b => if a = b then some (.cmd a) else none
  | .num a, .num b => some (.num (a + (b - a) * p / 100))
  | _, _ => none

def lerpPath (a b : List Tok) (p : Int) : Option (List Tok) :=
  if a.isEmpty ∨ a.length ≠ b.length then none else (a.zip b).mapM fun q => lerpTok p q.1 q.2

theorem path_command_mismatch (p : Int) : lerpPath [.cmd 'M', .num 0] [.cmd 'L', .num 1] p = none := by
  simp [lerpPath, lerpTok]

theorem path_structure_kept : lerpPath [.cmd 'M', .num 0, .num 10] [.cmd 'M', .num 100, .num 10] 50 =
    some [.cmd 'M', .num 50, .num 10] := by decide

/-- `TryTokenizePathData`: blank input fails. -/
def tokenize (blank : Bool) (tokens : Option (List Tok)) : Option (List Tok) := if blank then none else tokens

theorem blank_path_fails (t : Option (List Tok)) : tokenize true t = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part07.cs"
  [ ⟨``paced_zero_total_fails, .impl, s, f, "L16-L65", ["animate.AnimationAttributesAndProperties"],
      "Paced timing over zero total length falls back."⟩,
    ⟨``paced_segment_valid, .impl, s, f, "L16-L65", ["animate.AnimationAttributesAndProperties"],
      "Paced timing selects a valid segment."⟩,
    ⟨``paced_equal_segments_example, .impl, s, f, "L16-L65", [],
      "Paced timing with equal segments is linear."⟩,
    ⟨``paced_skips_zero_length, .impl, s, f, "L16-L65", [],
      "Zero-length paced segments take no time."⟩,
    ⟨``forced_color_first, .impl, s, f, "L67-L108", ["animate.AnimateColorElement"],
      "Colour animations measure colour distance first."⟩,
    ⟨``no_distance, .impl, s, f, "L67-L108", [],
      "Values without a common measure have no paced distance."⟩,
    ⟨``mixed_units_no_distance, .impl, s, f, "L110-L143", [],
      "Lengths in different units have no paced distance."⟩,
    ⟨``unit_distance_symmetric, .impl, s, f, "L110-L143", [],
      "Same-unit paced distance is symmetric."⟩,
    ⟨``number_list_length_mismatch, .impl, s, f, "L145-L158", [],
      "Number lists of different lengths have no paced distance."⟩,
    ⟨``pad_length, .impl, s, f, "L160-L177", ["animate.AnimateTransformElement"],
      "Transform distances compare lists padded to the expected arity."⟩,
    ⟨``sq_dist_self, .impl, s, f, "L179-L190", [],
      "The Euclidean distance of a value to itself is 0."⟩,
    ⟨``sq_dist_nonneg, .impl, s, f, "L179-L190", [],
      "Squared Euclidean distances are non-negative."⟩,
    ⟨``spline_endpoints_fixed, .impl, s, f, "L212-L222", ["animate.ValueAttributes"],
      "keySplines do not move the endpoints."⟩,
    ⟨``missing_spline_linear, .impl, s, f, "L212-L222", [],
      "A missing keySplines segment is linear."⟩,
    ⟨``path_only_for_d, .impl, s, f, "L298-L356", ["attribute.d"],
      "Path interpolation is used only for the d attribute."⟩,
    ⟨``typed_before_number_list, .impl, s, f, "L298-L356", [],
      "Typed interpolation precedes string fallbacks."⟩,
    ⟨``plain_value_unchanged, .impl, s, f, "L358-L382", [],
      "Values other than currentColor/inherit are not rewritten."⟩,
    ⟨``unresolved_keyword_kept, .impl, s, f, "L358-L382", ["color.ColorProperty"],
      "An unresolvable currentColor is kept as is."⟩,
    ⟨``color_keywords, .impl, s, f, "L384-L389", ["color.ColorProperty"],
      "currentColor and inherit are the colour keywords."⟩,
    ⟨``color_always_paint, .impl, s, f, "L444-L470", ["color.ColorProperty"],
      "color is paint-valued on every element."⟩,
    ⟨``fill_needs_visual, .impl, s, f, "L444-L470", [],
      "fill is paint-valued only on visual elements."⟩,
    ⟨``nearest_ancestor_wins, .impl, s, f, "L391-L425", ["styling.Inheritance"],
      "inherit takes the nearest ancestor's colour."⟩,
    ⟨``skips_undefined_ancestor, .impl, s, f, "L391-L425", ["styling.Inheritance"],
      "Ancestors without a colour are skipped."⟩,
    ⟨``no_frame_no_color, .impl, s, f, "L427-L442", [],
      "Without frame attributes there is no animated colour."⟩,
    ⟨``lerp_list_start, .impl, s, f, "L472-L491", ["animate.ValueAttributes"],
      "Number list interpolation starts at the from list."⟩,
    ⟨``lerp_list_mismatch, .impl, s, f, "L472-L491", [],
      "Number lists of different lengths do not interpolate."⟩,
    ⟨``path_command_mismatch, .impl, s, f, "L493-L531", ["attribute.d"],
      "Paths with different commands do not interpolate."⟩,
    ⟨``path_structure_kept, .impl, s, f, "L493-L531", ["attribute.d"],
      "Path interpolation keeps commands and interpolates numbers."⟩,
    ⟨``blank_path_fails, .impl, s, f, "L533-L576", [],
      "Blank path data does not tokenize."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerDistances

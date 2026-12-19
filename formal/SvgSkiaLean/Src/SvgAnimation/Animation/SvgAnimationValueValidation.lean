import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationValueValidation.cs — keyTimes / keySplines / keyPoints

  SVG 1.1 §19.2.9 (and SMIL): `keyTimes` has exactly one value per animation value, every value
  in `[0,1]`, non-decreasing, starting at 0 (and, for linear/spline, ending at 1); `keySplines`
  has one set of four control values in `[0,1]` per interval; `keyPoints` needs exactly as many
  `keyTimes`, each key point in `[0,1]`. Any error disables the animation: `TryResolveAnimatedValue`
  / `TryResolveMotionValue` return no value, so the base value stays in effect (as in Chrome).
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationValueValidation

inductive CalcMode | discrete | linear | paced | spline
  deriving DecidableEq, Repr

def inUnit (t : Rat) : Bool := decide (0 ≤ t) && decide (t ≤ 1)

def nondecreasing : List Rat → Bool
  | a :: b :: rest => decide (a ≤ b) && nondecreasing (b :: rest)
  | _ => true

/-- `AreKeyTimesValid` (non-empty `keyTimes`). -/
def keyTimesValid (mode : CalcMode) (valueCount : Nat) (kt : List Rat) : Bool :=
  kt.length == valueCount && kt.all inUnit && nondecreasing kt && kt.head? == some 0 &&
    (mode == .discrete || kt.getLast? == some 1)

/-- `AreKeySplinesValid` over parsed sets (`none` = an unparsable set). -/
def keySplinesValid (sets : List (Option (List Rat))) (intervals : Nat) : Bool :=
  decide (1 ≤ intervals) && sets.length == intervals &&
    sets.all (fun s => match s with | some v => v.length == 4 && v.all inUnit | none => false)

/-- `AreKeyTimesAndSplinesValid`. -/
def valid (mode : CalcMode) (valueCount : Nat) (kt : List Rat) (splines : List (Option (List Rat))) : Bool :=
  (kt.isEmpty || mode == .paced || keyTimesValid mode valueCount kt) &&
    (mode != .spline || keySplinesValid splines ((if kt.isEmpty then valueCount else kt.length) - 1))

/-- The animated value: `none` (no contribution, the base value stays) when in error. -/
def resolve (mode : CalcMode) (valueCount : Nat) (kt : List Rat) (splines : List (Option (List Rat)))
    (v : Rat) : Option Rat :=
  if valid mode valueCount kt splines then some v else none

theorem nondecreasing_adjacent : ∀ (l : List Rat), nondecreasing l = true →
    ∀ a b rest pre, l = pre ++ a :: b :: rest → a ≤ b
  | [], _, _, _, _, pre, h => by cases pre <;> simp at h
  | [_], _, _, _, _, pre, h => by
    cases pre with
    | nil => simp at h
    | cons _ t => cases t <;> simp at h
  | x :: y :: rest, hn, a, b, r, pre, h => by
    simp only [nondecreasing, Bool.and_eq_true, decide_eq_true_eq] at hn
    cases pre with
    | nil => simp at h; obtain ⟨rfl, rfl, rfl⟩ := h; exact hn.1
    | cons p ps =>
      simp at h
      exact nondecreasing_adjacent (y :: rest) hn.2 a b r ps h.2

/-- Accepted keyTimes have one value per animation value, all in `[0,1]`, starting at 0. -/
theorem key_times_valid_spec (mode : CalcMode) (n : Nat) (kt : List Rat)
    (h : keyTimesValid mode n kt = true) :
    kt.length = n ∧ (∀ t ∈ kt, 0 ≤ t ∧ t ≤ 1) ∧ kt.head? = some 0 ∧
    (mode ≠ .discrete → kt.getLast? = some 1) := by
  simp only [keyTimesValid, Bool.and_eq_true, beq_iff_eq, List.all_eq_true, Bool.or_eq_true] at h
  obtain ⟨⟨⟨⟨hl, hu⟩, _⟩, hh⟩, hlast⟩ := h
  refine ⟨hl, fun t ht => ?_, hh, fun hm => ?_⟩
  · have := hu t ht; simp [inUnit] at this; exact this
  · rcases hlast with h | h
    · exact absurd h hm
    · exact h

/-- Accepted keyTimes are non-decreasing. -/
theorem key_times_valid_sorted (mode : CalcMode) (n : Nat) (kt : List Rat)
    (h : keyTimesValid mode n kt = true) : ∀ a b rest pre, kt = pre ++ a :: b :: rest → a ≤ b := by
  simp only [keyTimesValid, Bool.and_eq_true] at h
  exact nondecreasing_adjacent kt h.1.1.2

/-- Accepted keySplines have one set of four control values in `[0,1]` per interval. -/
theorem key_splines_valid_spec (sets : List (Option (List Rat))) (k : Nat)
    (h : keySplinesValid sets k = true) :
    sets.length = k ∧ ∀ s ∈ sets, ∃ v, s = some v ∧ v.length = 4 ∧ ∀ x ∈ v, 0 ≤ x ∧ x ≤ 1 := by
  simp only [keySplinesValid, Bool.and_eq_true, beq_iff_eq, List.all_eq_true] at h
  refine ⟨h.1.2, fun s hs => ?_⟩
  have := h.2 s hs
  cases s with
  | none => simp at this
  | some v =>
    simp only [Bool.and_eq_true, beq_iff_eq, List.all_eq_true] at this
    exact ⟨v, rfl, this.1, fun x hx => by have := this.2 x hx; simp [inUnit] at this; exact this⟩

/-- An animation in error contributes nothing (the document fragment's animation is disabled). -/
theorem invalid_disables (mode : CalcMode) (n : Nat) (kt : List Rat) (s : List (Option (List Rat)))
    (v : Rat) (h : valid mode n kt s = false) : resolve mode n kt s v = none := by
  simp [resolve, h]

/-- keyTimes are ignored for paced animations. -/
theorem paced_ignores_key_times (n : Nat) (kt : List Rat) (s : List (Option (List Rat))) :
    valid .paced n kt s = true := by
  simp [valid]

/-- `AreKeyPointsValid` (non-empty `keyPoints`). -/
def keyPointsValid (kp kt : List Rat) : Bool := kt.length == kp.length && kp.all inUnit

theorem key_points_valid_spec (kp kt : List Rat) (h : keyPointsValid kp kt = true) :
    kt.length = kp.length ∧ ∀ p ∈ kp, 0 ≤ p ∧ p ≤ 1 := by
  simp only [keyPointsValid, Bool.and_eq_true, beq_iff_eq, List.all_eq_true] at h
  exact ⟨h.1, fun p hp => by have := h.2 p hp; simp [inUnit] at this; exact this⟩

/-- The Chrome-verified vectors of `SvgAnimationValueValidationTests`. -/
theorem validation_vectors :
    valid .linear 3 [0, 1 / 2] [] = false ∧ valid .linear 3 [0, 4 / 5, 1 / 2] [] = false ∧
    valid .linear 3 [1 / 10, 1 / 2, 1] [] = false ∧ valid .linear 3 [0, 4 / 5, 1] [] = true ∧
    valid .spline 2 [0, 1] [some [0, 0, 2, 1]] = false ∧ valid .spline 3 [0, 1 / 2, 1] [some [0, 0, 1, 1]] = false ∧
    valid .spline 2 [0, 1] [some [0, 0, 1, 1]] = true ∧ valid .discrete 3 [0, 2 / 5, 9 / 10] [] = true := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationValueValidation"
  let file := "src/Svg.Animation/Animation/SvgAnimationValueValidation.cs"
  [ ⟨``key_times_valid_spec, .impl, s, file, "L47-L69",
      ["animate.ValueAttributes#1", "animate.ValueAttributes#2", "animate.ValueAttributes#4", "animate.ValueAttributes#5", "attribute.keyTimes"],
      "AreKeyTimesValid accepts only one keyTime per value, in [0,1], starting at 0 and (linear/spline) ending at 1."⟩,
    ⟨``key_times_valid_sorted, .impl, s, file, "L47-L69", ["animate.ValueAttributes#3"],
      "Accepted keyTimes are non-decreasing."⟩,
    ⟨``key_splines_valid_spec, .impl, s, file, "L74-L116", ["animate.ValueAttributes#7", "animate.ValueAttributes#8", "attribute.keySplines"],
      "AreKeySplinesValid accepts exactly one set of four [0,1] control values per interval."⟩,
    ⟨``invalid_disables, .impl, s, file, "L21-L42",
      ["animate.ValueAttributes#6", "animate.ValueAttributes#9", "animate.AnimateMotionElement#3"],
      "Errors in keyTimes/keySplines/keyPoints disable the animation (no value is applied)."⟩,
    ⟨``paced_ignores_key_times, .impl, s, file, "L21-L42", ["animate.ValueAttributes"],
      "keyTimes are ignored for calcMode=paced."⟩,
    ⟨``key_points_valid_spec, .impl, s, file, "L121-L142", ["animate.AnimateMotionElement#2", "animate.AnimateMotionElement#3", "attribute.keyPoints"],
      "AreKeyPointsValid requires as many keyTimes as keyPoints and key points in [0,1]."⟩,
    ⟨``validation_vectors, .impl, s, file, "L21-L69", ["animate.ValueAttributes#1", "animate.ValueAttributes#8"],
      "Chrome-verified keyTimes/keySplines validation vectors."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationValueValidation

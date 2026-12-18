import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §19.2.12 `animateMotion`: `keyPoints`

  `keyPoints` gives, for each `keyTimes` entry, the fraction of the path length reached at that
  time (linear in between); it must have exactly as many values as `keyTimes`, each in
  `[0, 1]`. `values` must be a list of `x, y` pairs.
-/

namespace SvgSkiaLean.Spec.Animate.AnimateMotionElement

/-- Piecewise-linear map from time fraction to path fraction. -/
def pathFraction : List (Rat × Rat) → Rat → Rat
  | [], _ => 0
  | [(_, p)], _ => p
  | (t0, p0) :: (t1, p1) :: rest, t =>
    if t ≤ t1 then p0 + (p1 - p0) * ((t - t0) / (t1 - t0)) else pathFraction ((t1, p1) :: rest) t

def keyPointsValid (keyTimes keyPoints : List Rat) : Bool :=
  keyPoints.length == keyTimes.length && keyPoints.all (fun p => decide (0 ≤ p ∧ p ≤ 1))

def pairsValid (coords : List Rat) : Bool := coords.length % 2 == 0

theorem key_points_rules :
    pathFraction [(0, 0), (1 / 2, 3 / 4), (1, 1)] (1 / 2) = 3 / 4 ∧
    pathFraction [(0, 0), (1 / 2, 3 / 4), (1, 1)] (1 / 4) = 3 / 8 ∧
    pathFraction [(0, 0), (1 / 2, 3 / 4), (1, 1)] 1 = 1 ∧
    keyPointsValid [0, 1] [0, 1] = true ∧ keyPointsValid [0, 1 / 2, 1] [0, 1] = false ∧
    keyPointsValid [0, 1] [0, 3 / 2] = false ∧ pairsValid [1, 2, 3] = false := by
  decide +kernel

/-- At its own `keyTimes` entries the motion reaches exactly the listed `keyPoints` fraction. -/
theorem path_fraction_hits_key_points (t0 p0 t1 p1 : Rat) (rest : List (Rat × Rat))
    (h : t0 < t1) :
    pathFraction ((t0, p0) :: (t1, p1) :: rest) t0 = p0 ∧
    pathFraction ((t0, p0) :: (t1, p1) :: rest) t1 = p1 := by
  have hne : t1 - t0 ≠ 0 := by grind
  have hle : t0 ≤ t1 := by grind
  simp only [pathFraction, hle, ite_true, Rat.le_refl]
  constructor <;> grind

/-- Between two key times the path fraction stays between the two key points (linear map). -/
theorem path_fraction_between (t0 p0 t1 p1 t : Rat) (rest : List (Rat × Rat))
    (h0 : t0 ≤ t) (h1 : t ≤ t1) (hlt : t0 < t1) (hp : p0 ≤ p1) :
    p0 ≤ pathFraction ((t0, p0) :: (t1, p1) :: rest) t ∧
    pathFraction ((t0, p0) :: (t1, p1) :: rest) t ≤ p1 := by
  simp only [pathFraction, h1, ite_true]
  have hd : 0 < t1 - t0 := by grind
  have hm : (t - t0) / (t1 - t0) * (t1 - t0) = t - t0 := Rat.div_mul_cancel (by grind)
  have hf0 : 0 ≤ (t - t0) / (t1 - t0) := Decidable.byContradiction fun hn => by
    have := Rat.mul_pos (show 0 < -((t - t0) / (t1 - t0)) by grind) hd; grind
  have hf1 : (t - t0) / (t1 - t0) ≤ 1 := Decidable.byContradiction fun hn => by
    have := Rat.mul_pos (show 0 < (t - t0) / (t1 - t0) - 1 by grind) hd; grind
  constructor
  · have := Rat.mul_nonneg (show 0 ≤ p1 - p0 by grind) hf0; grind
  · have := Rat.mul_le_mul_of_nonneg_left hf1 (show 0 ≤ p1 - p0 by grind); grind

/-- `keyPoints` validity: exactly one value per `keyTimes` entry, every value within `[0, 1]`. -/
theorem key_points_valid_iff (keyTimes keyPoints : List Rat) :
    keyPointsValid keyTimes keyPoints = true ↔
      keyPoints.length = keyTimes.length ∧ ∀ p ∈ keyPoints, 0 ≤ p ∧ p ≤ 1 := by
  simp [keyPointsValid]

/-- Processing `keyPoints`: any bad value or count mismatch puts the element in error. -/
def processKeyPoints (keyTimes keyPoints : List Rat) : Except String (List (Rat × Rat)) :=
  if keyPointsValid keyTimes keyPoints then .ok (keyTimes.zip keyPoints)
  else .error "animateMotion: keyPoints in error"

theorem process_key_points_error_iff (keyTimes keyPoints : List Rat) :
    (∃ e, processKeyPoints keyTimes keyPoints = .error e) ↔
      (keyPoints.length ≠ keyTimes.length ∨ ∃ p ∈ keyPoints, ¬(0 ≤ p ∧ p ≤ 1)) := by
  unfold processKeyPoints
  cases h : keyPointsValid keyTimes keyPoints
  · have h' : ¬(keyPoints.length = keyTimes.length ∧ ∀ p ∈ keyPoints, 0 ≤ p ∧ p ≤ 1) := by
      rw [← key_points_valid_iff]; simp [h]
    simp only [ite_false, Bool.false_eq_true, Except.error.injEq, exists_eq', true_iff]
    grind
  · have h' := (key_points_valid_iff _ _).mp h
    simp only [ite_true, reduceCtorEq, exists_false, false_iff]
    grind

/-- `values` is read as `x, y` pairs: an odd coordinate count cannot be paired. -/
def toPairs : List Rat → Option (List (Rat × Rat))
  | [] => some []
  | [_] => none
  | x :: y :: rest => (toPairs rest).map ((x, y) :: ·)

theorem to_pairs_some_iff (coords : List Rat) :
    (toPairs coords).isSome = pairsValid coords := by
  induction coords using toPairs.induct with
  | case1 => rfl
  | case2 => rfl
  | case3 x y rest ih =>
    simp only [toPairs, Option.isSome_map, ih, pairsValid, List.length_cons]
    grind

theorem to_pairs_roundtrip (coords : List Rat) (ps : List (Rat × Rat))
    (h : toPairs coords = some ps) : (ps.flatMap fun p => [p.1, p.2]) = coords := by
  induction coords using toPairs.induct generalizing ps with
  | case1 => simp [toPairs] at h; subst h; rfl
  | case2 => simp [toPairs] at h
  | case3 x y rest ih =>
    simp only [toPairs, Option.map_eq_some_iff] at h
    obtain ⟨qs, hq, rfl⟩ := h
    simp [ih qs hq]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``key_points_rules, .spec, "Spec/Animate", "spec:animate.html#AnimateMotionElement", "-",
      ["animate.AnimateMotionElement#1", "animate.AnimateMotionElement#2",
       "animate.AnimateMotionElement#3", "animate.AnimateMotionElement#4", "attribute.keyPoints"],
      "keyPoints give the path fraction at each keyTime; counts must match, values in [0,1]."⟩,
    ⟨``path_fraction_hits_key_points, .spec, "Spec/Animate", "spec:animate.html#AnimateMotionElement", "-",
      ["animate.AnimateMotionElement#1", "attribute.keyPoints"],
      "At each keyTimes entry the object is exactly at the corresponding keyPoints fraction."⟩,
    ⟨``path_fraction_between, .spec, "Spec/Animate", "spec:animate.html#AnimateMotionElement", "-",
      ["animate.AnimateMotionElement#1"],
      "Between two key times the path fraction is interpolated between the two key points."⟩,
    ⟨``key_points_valid_iff, .spec, "Spec/Animate", "spec:animate.html#AnimateMotionElement", "-",
      ["animate.AnimateMotionElement#1", "animate.AnimateMotionElement#2"],
      "keyPoints valid iff one value per keyTimes entry, each value in [0,1]."⟩,
    ⟨``process_key_points_error_iff, .spec, "Spec/Animate", "spec:animate.html#AnimateMotionElement", "-",
      ["animate.AnimateMotionElement#3"],
      "keyPoints processing errors exactly on bad values or too many/too few values."⟩,
    ⟨``to_pairs_some_iff, .spec, "Spec/Animate", "spec:animate.html#AnimateMotionElement", "-",
      ["animate.AnimateMotionElement#4"],
      "animateMotion values pair up into x,y coordinates iff the coordinate count is even."⟩,
    ⟨``to_pairs_roundtrip, .spec, "Spec/Animate", "spec:animate.html#AnimateMotionElement", "-",
      ["animate.AnimateMotionElement#4"],
      "The x,y pairs read from animateMotion values flatten back to the original coordinate list."⟩ ]

end SvgSkiaLean.Spec.Animate.AnimateMotionElement

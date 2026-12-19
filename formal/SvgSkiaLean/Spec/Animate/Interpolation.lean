import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §19.2.9 Animation value attributes: `calcMode`, `values`, `keyTimes`, `keySplines`,
  # `from`/`to`/`by`

  Animation functions over the simple time fraction `t ∈ [0, 1]`, given `(keyTime, value)`
  pairs:
  * `linear`: piecewise linear between key times (default key times `i/(n-1)`);
  * `discrete`: step function (default key times `i/n`), last value at `t = 1`;
  * `paced`: key times proportional to the cumulative distance between values;
  * `spline`: each interval is remapped by a cubic Bézier `(0,0) (x1,y1) (x2,y2) (1,1)` with all
    control values in `[0, 1]`;
  * `from-to` ≡ `values="from;to"`, `from-by` ≡ `values="from;from+by"`, `by` ≡ additive `0;by`.
-/

namespace SvgSkiaLean.Spec.Animate.Interpolation
open SvgSkiaLean.Spec.Types.Numbers

def linearAt : List (Rat × Rat) → Rat → Rat
  | [], _ => 0
  | [(_, v)], _ => v
  | (k1, v1) :: (k2, v2) :: rest, t =>
    if t < k2 then v1 + (v2 - v1) * ((t - k1) / (k2 - k1)) else linearAt ((k2, v2) :: rest) t

def discreteAt : List (Rat × Rat) → Rat → Rat
  | [], _ => 0
  | [(_, v)], _ => v
  | (_, v1) :: (k2, v2) :: rest, t => if t < k2 then v1 else discreteAt ((k2, v2) :: rest) t

/-- Linear animation hits the first value at `t = 0`, the last at `t = 1`, the mean halfway. -/
theorem linear_endpoints (a b : Rat) :
    linearAt [(0, a), (1, b)] 0 = a ∧ linearAt [(0, a), (1, b)] 1 = b ∧
    linearAt [(0, a), (1, b)] (1 / 2) = (a + b) / 2 := by
  simp only [linearAt]
  refine ⟨?_, ?_, ?_⟩
  · rw [ite_pos_of (by grind)]; grind
  · rw [ite_neg_of (by grind)]
  · rw [ite_pos_of (by grind)]; grind

/-- Three values with default linear key times `0, 1/2, 1`. -/
theorem linear_three_values (a b c : Rat) :
    linearAt [(0, a), (1 / 2, b), (1, c)] (1 / 2) = b ∧
    linearAt [(0, a), (1 / 2, b), (1, c)] (3 / 4) = (b + c) / 2 := by
  simp only [linearAt]
  constructor
  · rw [ite_neg_of (by grind), ite_pos_of (by grind)]; grind
  · rw [ite_neg_of (by grind), ite_pos_of (by grind)]; grind

/-- Discrete animation with default key times `0, 1/3, 2/3` steps through the values and ends
    on the last one. -/
theorem discrete_steps (a b c : Rat) :
    discreteAt [(0, a), (1 / 3, b), (2 / 3, c)] 0 = a ∧
    discreteAt [(0, a), (1 / 3, b), (2 / 3, c)] (1 / 2) = b ∧
    discreteAt [(0, a), (1 / 3, b), (2 / 3, c)] 1 = c := by
  simp only [discreteAt]
  refine ⟨?_, ?_, ?_⟩
  · rw [ite_pos_of (by grind)]
  · rw [ite_neg_of (by grind), ite_pos_of (by grind)]
  · rw [ite_neg_of (by grind), ite_neg_of (by grind)]

/-- Default key times: `discrete` uses `i/n`, `linear`/`spline` use `i/(n-1)`. -/
def defaultKeyTimes (discrete : Bool) (n : Nat) : List Rat :=
  (List.range n).map (fun (i : Nat) => (i : Rat) / ((if discrete then n else n - 1 : Nat) : Rat))

theorem default_key_times_examples :
    defaultKeyTimes false 3 = [0, 1 / 2, 1] ∧ defaultKeyTimes true 3 = [0, 1 / 3, 2 / 3] := by
  simp only [defaultKeyTimes, List.range, List.range.loop, List.map_cons, List.map_nil]
  simp
  refine ⟨⟨?_, ?_⟩, ?_⟩ <;> grind

/-- `paced`: key times from cumulative distances (`d₁ … dₙ₋₁` between consecutive values). -/
def pacedKeyTimes (ds : List Rat) : List Rat :=
  let total := ds.sum
  (List.range (ds.length + 1)).map (fun i => (ds.take i).sum / total)

theorem paced_key_times (d1 d2 : Rat) (h : d1 + d2 ≠ 0) :
    pacedKeyTimes [d1, d2] = [0, d1 / (d1 + d2), 1] := by
  simp only [pacedKeyTimes, List.range, List.range.loop, List.map_cons, List.map_nil,
    List.length_cons, List.length_nil]
  simp; refine ⟨?_, ?_⟩ <;> grind

/-- Cubic Bézier component with endpoints 0 and 1. -/
def bez (c1 c2 s : Rat) : Rat := 3 * (1 - s) * (1 - s) * s * c1 + 3 * (1 - s) * s * s * c2 + s * s * s

/-- `keySplines` timing curves start at (0,0), end at (1,1), and stay in `[0, 1]` when the
    control values are in `[0, 1]`; `0 0 1 1` is the identity timing. -/
theorem key_spline_rules (c1 c2 s : Rat) (h1 : 0 ≤ c1) (h2 : c1 ≤ 1) (h3 : 0 ≤ c2) (h4 : c2 ≤ 1)
    (hs0 : 0 ≤ s) (hs1 : s ≤ 1) :
    bez c1 c2 0 = 0 ∧ bez c1 c2 1 = 1 ∧ 0 ≤ bez c1 c2 s ∧ bez c1 c2 s ≤ 1 := by
  have u0 : 0 ≤ 1 - s := by grind
  have p1 := Rat.mul_nonneg (Rat.mul_nonneg (Rat.mul_nonneg u0 u0) hs0) h1
  have p2 := Rat.mul_nonneg (Rat.mul_nonneg (Rat.mul_nonneg u0 hs0) hs0) h3
  have p3 := Rat.mul_nonneg (Rat.mul_nonneg hs0 hs0) hs0
  have q1 := Rat.mul_le_mul_of_nonneg_left h2 (Rat.mul_nonneg (Rat.mul_nonneg u0 u0) hs0)
  have q2 := Rat.mul_le_mul_of_nonneg_left h4 (Rat.mul_nonneg (Rat.mul_nonneg u0 hs0) hs0)
  have total : 3 * (1 - s) * (1 - s) * s + 3 * (1 - s) * s * s + s * s * s ≤ 1 := by
    have := Rat.mul_nonneg (Rat.mul_nonneg u0 u0) u0
    have e : 3 * (1 - s) * (1 - s) * s + 3 * (1 - s) * s * s + s * s * s + (1 - s) * (1 - s) * (1 - s) = 1 := by grind
    grind
  simp only [bez]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- The spline `1/3 1/3 2/3 2/3` is exactly linear pacing: `bez(s) = s` on both axes. -/
theorem key_spline_identity (s : Rat) : bez (1 / 3) (2 / 3) s = s := by
  simp only [bez]; grind

/-- `from`/`to`/`by` as `values` lists (`additive` flag for pure `by`). -/
def fromToBy (frm to by_ : Option Rat) : Option (List Rat × Bool) :=
  match frm, to, by_ with
  | some f, some t, _ => some ([f, t], false)
  | some f, none, some b => some ([f, f + b], false)
  | none, none, some b => some ([0, b], true)
  | _, _, _ => none

theorem from_to_by_rules (f t b : Rat) :
    fromToBy (some f) (some t) none = some ([f, t], false) ∧
    fromToBy (some f) (some t) (some b) = some ([f, t], false) ∧
    fromToBy (some f) none (some b) = some ([f, f + b], false) ∧
    fromToBy none none (some b) = some ([0, b], true) := by
  simp [fromToBy]

/-- `calcMode` keywords and defaults (`linear`; `paced` for `animateMotion`). -/
def calcModes : List String := ["discrete", "linear", "paced", "spline"]
def defaultCalcMode (isMotion : Bool) : String := if isMotion then "paced" else "linear"

theorem calc_mode_defaults :
    calcModes.contains (defaultCalcMode true) = true ∧ defaultCalcMode false = "linear" := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  let a := "spec:animate.html#ValueAttributes"
  let ids := ["animate.ValueAttributes", "attribute.calcMode", "attribute.values", "attribute.keyTimes"]
  [ ⟨``linear_endpoints, .spec, s, a, "-", ids, "Linear interpolation hits the end values exactly."⟩,
    ⟨``linear_three_values, .spec, s, a, "-", ids, "Linear interpolation is piecewise by key times."⟩,
    ⟨``discrete_steps, .spec, s, a, "-", ids, "Discrete mode steps through values, ending on the last."⟩,
    ⟨``default_key_times_examples, .spec, s, a, "-", ids,
      "Default key times: i/(n-1) for linear/spline, i/n for discrete."⟩,
    ⟨``paced_key_times, .spec, s, a, "-", ids ++ ["animate.complexDistances"],
      "Paced key times are proportional to cumulative distances."⟩,
    ⟨``key_spline_rules, .spec, s, a, "-", ["attribute.keySplines", "animate.ValueAttributes"],
      "keySplines curves run from (0,0) to (1,1) and stay within [0,1]."⟩,
    ⟨``key_spline_identity, .spec, s, a, "-", ["attribute.keySplines"],
      "The keySpline 1/3 1/3 2/3 2/3 is exactly linear timing."⟩,
    ⟨``from_to_by_rules, .spec, s, a, "-",
      ["animate.ValueAttributes", "attribute.from", "attribute.to", "attribute.by"],
      "from-to, from-by and by animations as values lists."⟩,
    ⟨``calc_mode_defaults, .spec, s, a, "-", ["attribute.calcMode", "animate.AnimateMotionElement"],
      "calcMode defaults to linear (paced for animateMotion)."⟩ ]

end SvgSkiaLean.Spec.Animate.Interpolation

import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §13.2.4 Gradient stops

  * offsets are clamped into `[0, 1]`, then each offset is raised to the largest previous one
    (so the adjusted list is non-decreasing);
  * no stops ⇒ paint as `none`; one stop ⇒ solid color;
  * colors are linearly interpolated between neighbouring stops (per channel, here one
    channel); before the first / after the last stop the end colors are used; at equal
    offsets the *latter* stop controls the color.
-/

namespace SvgSkiaLean.Spec.Pservers.Stops
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Spec.Types.Numbers

def clampOffset (o : Rat) : Rat := clamp 0 1 o

/-- Clamp, then enforce monotonicity with a running maximum. -/
def adjustAux : Rat → List Rat → List Rat
  | _, [] => []
  | m, o :: os => let v := rmax m (clampOffset o); v :: adjustAux v os

def adjustOffsets (os : List Rat) : List Rat := adjustAux 0 os

theorem adjust_aux_spec (m : Rat) (hm0 : 0 ≤ m) (hm1 : m ≤ 1) (os : List Rat) :
    (∀ v ∈ adjustAux m os, m ≤ v ∧ v ≤ 1) ∧ (adjustAux m os).Pairwise (· ≤ ·) ∧
    (adjustAux m os).length = os.length := by
  induction os generalizing m with
  | nil => simp [adjustAux]
  | cons o os ih =>
    have hc0 := clamp_ge 0 1 o
    have hc1 := clamp_le (show (0:Rat) ≤ 1 by grind) o
    have hv0 := le_rmax_left m (clampOffset o)
    have hv1 : rmax m (clampOffset o) ≤ 1 := by
      simp only [rmax, clampOffset] at *; grind
    obtain ⟨h1, h2, h3⟩ := ih (rmax m (clampOffset o)) (Rat.le_trans hm0 hv0) hv1
    simp only [adjustAux, List.mem_cons, List.pairwise_cons, List.length_cons]
    refine ⟨?_, ⟨fun v hv => (h1 v hv).1, h2⟩, by rw [h3]⟩
    intro v hv
    rcases hv with rfl | hv
    · exact ⟨hv0, hv1⟩
    · exact ⟨Rat.le_trans hv0 (h1 v hv).1, (h1 v hv).2⟩

/-- Adjusted offsets lie in `[0, 1]` and are non-decreasing. -/
theorem adjusted_offsets_valid (os : List Rat) :
    (∀ v ∈ adjustOffsets os, 0 ≤ v ∧ v ≤ 1) ∧ (adjustOffsets os).Pairwise (· ≤ ·) ∧
    (adjustOffsets os).length = os.length :=
  adjust_aux_spec 0 (by grind) (by grind) os

/-- The specification's rule in action: `-0.5, 0.6, 0.3, 2` becomes `0, 0.6, 0.6, 1`. -/
theorem adjust_example : adjustOffsets [-1 / 2, 3 / 5, 3 / 10, 2] = [0, 3 / 5, 3 / 5, 1] := by
  have c1 : clampOffset (-1 / 2) = 0 := by simp only [clampOffset, clamp, rmax, rmin]; grind
  have c2 : clampOffset (3 / 5) = 3 / 5 := by simp only [clampOffset, clamp, rmax, rmin]; grind
  have c3 : clampOffset (3 / 10) = 3 / 10 := by simp only [clampOffset, clamp, rmax, rmin]; grind
  have c4 : clampOffset 2 = 1 := by simp only [clampOffset, clamp, rmax, rmin]; grind
  have m1 : rmax 0 0 = 0 := rmax_self 0
  have m2 : rmax 0 (3 / 5) = 3 / 5 := by simp only [rmax]; grind
  have m3 : rmax (3 / 5) (3 / 10) = 3 / 5 := by simp only [rmax]; grind
  have m4 : rmax (3 / 5) 1 = 1 := by simp only [rmax]; grind
  simp only [adjustOffsets, adjustAux, c1, c2, c3, c4, m1, m2, m3, m4]

/-- Color (one channel) at gradient parameter `t` for adjusted stops. -/
def colorAt : List (Rat × Rat) → Rat → Rat
  | [], _ => 0
  | [(_, c)], _ => c
  | (o1, c1) :: (o2, c2) :: rest, t =>
    if t < o1 then c1
    else if t < o2 then c1 + (c2 - c1) * ((t - o1) / (o2 - o1))
    else colorAt ((o2, c2) :: rest) t

/-- Paint outcome by number of stops. -/
inductive GradientPaint | none | solid (c : Rat) | gradient
  deriving Repr, DecidableEq

def gradientPaint : List (Rat × Rat) → GradientPaint
  | [] => .none
  | [(_, c)] => .solid c
  | _ => .gradient

theorem stop_count_rules (o c t : Rat) :
    gradientPaint [] = .none ∧ gradientPaint [(o, c)] = .solid c ∧ colorAt [(o, c)] t = c := by
  simp [gradientPaint, colorAt]

/-- The first stop's color is used up to and at its offset (pad behaviour before the vector);
    interpolation hits the second stop's color exactly at its offset. -/
theorem color_at_stops (o1 c1 o2 c2 : Rat) (h : o1 < o2) :
    colorAt [(o1, c1), (o2, c2)] o1 = c1 ∧ colorAt [(o1, c1), (o2, c2)] o2 = c2 ∧
    (∀ t, t < o1 → colorAt [(o1, c1), (o2, c2)] t = c1) ∧
    (∀ t, o2 ≤ t → colorAt [(o1, c1), (o2, c2)] t = c2) := by
  refine ⟨?_, ?_, fun t ht => by simp [colorAt, ht], fun t ht => ?_⟩
  · simp only [colorAt]; rw [ite_neg_of (by grind), ite_pos_of h]; grind
  · simp only [colorAt]; rw [ite_neg_of (by grind), ite_neg_of (by grind)]
  · simp only [colorAt]; rw [ite_neg_of (by grind), ite_neg_of (by grind)]

/-- Interpolated values stay between the two stop colors. -/
theorem interpolation_between (o1 c1 o2 c2 t : Rat) (h1 : o1 ≤ t) (h2 : t < o2) (hc : c1 ≤ c2) :
    c1 ≤ colorAt [(o1, c1), (o2, c2)] t ∧ colorAt [(o1, c1), (o2, c2)] t ≤ c2 := by
  simp only [colorAt]
  rw [ite_neg_of (by grind), ite_pos_of h2]
  have hd : 0 < o2 - o1 := by grind
  have hf0 : 0 ≤ (t - o1) / (o2 - o1) := by
    rw [Rat.div_def]; exact Rat.mul_nonneg (by grind) (Rat.le_of_lt (Rat.inv_pos.mpr hd))
  have hf1 : (t - o1) / (o2 - o1) ≤ 1 := by
    have := (Rat.div_lt_iff hd (a := t - o1) (c := 1))
    apply Classical.byContradiction; intro hn
    have := Rat.not_le.mp hn
    have e := Rat.div_mul_cancel (a := t - o1) (Rat.ne_of_gt hd)
    have := Rat.mul_lt_mul_of_pos_right this hd
    grind
  have := Rat.mul_nonneg (show 0 ≤ c2 - c1 by grind) hf0
  have := Rat.mul_le_mul_of_nonneg_left hf1 (show 0 ≤ c2 - c1 by grind)
  constructor <;> grind

/-- Coincident offsets: the latter stop controls the color at the overlap point
    (white, red@.2, blue@.2, black: at .2 the color is blue). -/
theorem latter_stop_wins (a r b k : Rat) :
    colorAt [(0, a), (1 / 5, r), (1 / 5, b), (1, k)] (1 / 5) = b := by
  simp only [colorAt]
  rw [ite_neg_of (by grind), ite_neg_of (by grind), ite_neg_of (by grind), ite_neg_of (by grind),
    ite_neg_of (by grind), ite_pos_of (by grind)]
  grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Pservers"
  let a := "spec:pservers.html#GradientStops"
  let ids := ["pservers.GradientStops", "element.stop", "attribute.offset",
    "pservers.InterfaceSVGStopElement"]
  [ ⟨``adjusted_offsets_valid, .spec, s, a, "-", ids ++ ["pservers.GradientStops#2"],
      "Stop offsets are clamped to [0,1] and raised to the largest previous offset."⟩,
    ⟨``adjust_example, .spec, s, a, "-", ids ++ ["pservers.GradientStops#2"],
      "Offset adjustment example."⟩,
    ⟨``stop_count_rules, .spec, s, a, "-", ids ++ ["pservers.GradientStops#1", "property.stop-color"],
      "No stops paints none; one stop paints a solid color."⟩,
    ⟨``color_at_stops, .spec, s, a, "-", ids ++ ["property.stop-color", "property.stop-opacity"],
      "Stop colors are reached exactly at their offsets and padded beyond the ends."⟩,
    ⟨``interpolation_between, .spec, s, a, "-", ids,
      "Interpolated colors lie between neighbouring stop colors."⟩,
    ⟨``latter_stop_wins, .spec, s, a, "-", ids,
      "At coincident offsets the latter stop controls the color."⟩ ]

end SvgSkiaLean.Spec.Pservers.Stops

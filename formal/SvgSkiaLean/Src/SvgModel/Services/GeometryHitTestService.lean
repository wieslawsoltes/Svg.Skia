import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # src/Svg.Model/Services/GeometryHitTestService.cs — fill-rule hit testing

  `CrossingCount` (even-odd ray casting) and `WindingNumber` (Sunday's signed crossings with
  `IsLeft`) are evaluated per edge of each flattened contour. We prove, exactly over ℚ, that for
  every edge the absolute winding contribution equals the crossing contribution, hence the
  winding number and crossing count have equal parity: every point inside under `evenodd` is
  inside under `nonzero` (SVG `fill-rule` containment).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestService
open SvgSkiaLean.Core.Models.Geometry

/-- `IsLeft(a, b, p)`. -/
def isLeft (a b p : Point) : Rat := (b.x - a.x) * (p.y - a.y) - (p.x - a.x) * (b.y - a.y)

/-- One edge's contribution to `CrossingCount`. -/
def crossing (a b p : Point) : Int :=
  if (decide (a.y > p.y) != decide (b.y > p.y)) && decide (p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x)
  then 1 else 0

/-- One edge's contribution to `WindingNumber`. -/
def winding (a b p : Point) : Int :=
  if a.y ≤ p.y then (if b.y > p.y ∧ isLeft a b p > 0 then 1 else 0)
  else (if b.y ≤ p.y ∧ isLeft a b p < 0 then -1 else 0)

private theorem lt_div_iff_pos {x c d : Rat} (hd : 0 < d) : x < c / d ↔ x * d < c := Rat.lt_div_iff hd

private theorem div_neg_neg (X D : Rat) (hD : D ≠ 0) : X / D = (-X) / (-D) := by
  have hinv : (-D)⁻¹ = -(D⁻¹) :=
    Rat.inv_eq_of_mul_eq_one (by have := Rat.mul_inv_cancel D hD; grind)
  rw [Rat.div_def, Rat.div_def, hinv]; grind

private theorem lt_div_iff_neg {x c d : Rat} (hd : d < 0) : x < c / d ↔ c < x * d := by
  have hne : d ≠ 0 := by grind
  rw [div_neg_neg c d hne, Rat.lt_div_iff (by grind)]
  constructor <;> intro h <;> grind

/-- Per edge: `|winding contribution| = crossing contribution`. -/
theorem edge_winding_abs_eq_crossing (a b p : Point) :
    (winding a b p).natAbs = (crossing a b p).natAbs := by
  unfold winding crossing isLeft
  by_cases h1 : a.y ≤ p.y
  · by_cases h2 : b.y > p.y
    · have hd : 0 < b.y - a.y := by grind
      have key := lt_div_iff_pos (x := p.x - a.x) (c := (b.x - a.x) * (p.y - a.y)) hd
      have e : (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x - a.x = (b.x - a.x) * (p.y - a.y) / (b.y - a.y) := by grind
      simp only [h1, h2, ite_true, true_and]
      have hna : ¬ (a.y > p.y) := by grind
      simp only [hna, decide_false, decide_true]
      by_cases hl : (b.x - a.x) * (p.y - a.y) - (p.x - a.x) * (b.y - a.y) > 0
      · have : p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x := by
          have := key.mpr (by grind); grind
        simp [hl, this]
      · have : ¬ p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x := by
          intro hc; have := key.mp (by grind); grind
        simp [hl, this]
    · have hna : ¬ (a.y > p.y) := by grind
      simp [h1, h2, hna]
  · by_cases h2 : b.y ≤ p.y
    · have hd : b.y - a.y < 0 := by grind
      have key := lt_div_iff_neg (x := p.x - a.x) (c := (b.x - a.x) * (p.y - a.y)) hd
      have ha : a.y > p.y := by grind
      have hnb : ¬ (b.y > p.y) := by grind
      simp only [h1, h2, ite_false, true_and]
      simp only [ha, hnb, decide_true, decide_false]
      by_cases hl : (b.x - a.x) * (p.y - a.y) - (p.x - a.x) * (b.y - a.y) < 0
      · have : p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x := by
          have := key.mpr (by grind); grind
        simp [hl, this]
      · have : ¬ p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x := by
          intro hc; have := key.mp (by grind); grind
        simp [hl, this]
    · have ha : a.y > p.y := by grind
      have hb : b.y > p.y := by grind
      simp [h1, h2, ha, hb]

/-- Contour sums over consecutive edge pairs. -/
def windingSum (es : List (Point × Point)) (p : Point) : Int := (es.map fun e => winding e.1 e.2 p).sum
def crossingSum (es : List (Point × Point)) (p : Point) : Int := (es.map fun e => crossing e.1 e.2 p).sum

private theorem int_mod_two_nat_abs (x : Int) : x % 2 = (x.natAbs : Int) % 2 := by omega

/-- Winding number and crossing count have the same parity. -/
theorem winding_crossing_same_parity (es : List (Point × Point)) (p : Point) :
    windingSum es p % 2 = crossingSum es p % 2 := by
  induction es with
  | nil => rfl
  | cons e es ih =>
      simp only [windingSum, crossingSum, List.map_cons, List.sum_cons] at ih ⊢
      have h := edge_winding_abs_eq_crossing e.1 e.2 p
      have h1 := int_mod_two_nat_abs (winding e.1 e.2 p)
      have h2 := int_mod_two_nat_abs (crossing e.1 e.2 p)
      rw [h] at h1
      omega

/-- `evenodd`-inside implies `nonzero`-inside (fill-rule containment). -/
theorem even_odd_inside_implies_nonzero_inside (es : List (Point × Point)) (p : Point)
    (h : crossingSum es p % 2 = 1) : windingSum es p ≠ 0 := by
  have := winding_crossing_same_parity es p
  intro h0; rw [h0] at this; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/GeometryHitTestService"
  [ ⟨``edge_winding_abs_eq_crossing, .impl, s, "src/Svg.Model/Services/GeometryHitTestService.cs", "L365-L409", ["property.fill-rule", "property.fill-rule"],
      "Per edge, |winding contribution| equals the even-odd crossing contribution."⟩,
    ⟨``winding_crossing_same_parity, .impl, s, "src/Svg.Model/Services/GeometryHitTestService.cs", "L330-L404", ["property.fill-rule", "property.clip-rule"],
      "Winding number and crossing count always have equal parity."⟩,
    ⟨``even_odd_inside_implies_nonzero_inside, .impl, s, "src/Svg.Model/Services/GeometryHitTestService.cs", "L330-L363", ["property.fill-rule", "interact.PointerEventsProperty"],
      "Hit testing: every evenodd-inside point is nonzero-inside."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestService

import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §13.2.2 linear gradients and `spreadMethod`

  The gradient parameter of a point is the exact projection
  `t = ((p - p1)·(p2 - p1)) / |p2 - p1|²` onto the gradient vector; `spreadMethod` maps any
  `t` into `[0, 1]`: `pad` clamps, `repeat` takes `t - ⌊t⌋`, `reflect` folds with period 2.
-/

namespace SvgSkiaLean.Spec.Pservers.Spread
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Spec.Types.Numbers

inductive SpreadMethod | pad | reflect | repeat
  deriving Repr, DecidableEq

/-- `SVG_SPREADMETHOD_*` codes. -/
def SpreadMethod.code : SpreadMethod → Nat | .pad => 1 | .reflect => 2 | .repeat => 3

def frac (t : Rat) : Rat := t - (t.floor : Rat)

def spreadPad (t : Rat) : Rat := if t < 0 then 0 else if 1 < t then 1 else t
def spreadRepeat (t : Rat) : Rat := frac t
/-- Triangle wave with period 2. -/
def spreadReflect (t : Rat) : Rat := let u := 2 * frac (t / 2); if u ≤ 1 then u else 2 - u

def applySpread : SpreadMethod → Rat → Rat
  | .pad, t => spreadPad t
  | .reflect, t => spreadReflect t
  | .repeat, t => spreadRepeat t

theorem frac_range (t : Rat) : 0 ≤ frac t ∧ frac t < 1 := by
  simp only [frac]
  have h1 := Rat.floor_le t
  have h2 := Rat.lt_floor_add_one t
  simp only [Rat.intCast_add, Rat.intCast_one] at h2
  constructor <;> grind

theorem frac_add_one (t : Rat) : frac (t + 1) = frac t := by
  simp only [frac, Rat.floor_add_one, Rat.intCast_add, Rat.intCast_one]; grind

theorem frac_of_mem (t : Rat) (h0 : 0 ≤ t) (h1 : t < 1) : frac t = t := by
  have : t.floor = 0 := by
    have a := (Rat.le_floor_iff (x := 0) (a := t)).mpr (by simpa using h0)
    have b := (Rat.floor_lt_iff (a := t) (x := 1)).mpr (by simpa using h1)
    omega
  simp only [frac, this]; grind

/-- Every spread method yields a value in `[0, 1]`. -/
theorem spread_range (m : SpreadMethod) (t : Rat) : 0 ≤ applySpread m t ∧ applySpread m t ≤ 1 := by
  cases m
  · simp only [applySpread, spreadPad]; (repeat' split) <;> grind
  · simp only [applySpread, spreadReflect]
    have := frac_range (t / 2); split <;> grind
  · simp only [applySpread, spreadRepeat]; have := frac_range t; grind

/-- All methods agree on `[0, 1)` (inside the gradient vector). -/
theorem spread_identity_inside (m : SpreadMethod) (t : Rat) (h0 : 0 ≤ t) (h1 : t < 1) :
    applySpread m t = t := by
  cases m
  · simp only [applySpread, spreadPad]; grind
  · simp only [applySpread, spreadReflect]
    rw [frac_of_mem (t / 2) (by grind) (by grind)]; grind
  · simp only [applySpread, spreadRepeat]; exact frac_of_mem t h0 h1

/-- `repeat` has period 1; `reflect` has period 2; `pad` is constant outside `[0,1]`. -/
theorem spread_periodicity (t : Rat) :
    spreadRepeat (t + 1) = spreadRepeat t ∧ spreadReflect (t + 2) = spreadReflect t ∧
    (t < 0 → spreadPad t = 0) ∧ (1 < t → spreadPad t = 1) := by
  refine ⟨frac_add_one t, ?_, fun h => by simp [spreadPad, h], fun h => ?_⟩
  · simp only [spreadReflect]
    have : (t + 2) / 2 = t / 2 + 1 := by grind
    rw [this, frac_add_one]
  · have : ¬ t < 0 := by grind
    simp [spreadPad, this, h]

/-- `reflect` mirrors: the pattern runs start-to-end then end-to-start. -/
theorem reflect_symmetry (t : Rat) (h0 : 0 ≤ t) (h1 : t ≤ 1) :
    spreadReflect (2 - t) = t ∧ spreadReflect (-t) = t := by
  constructor
  · simp only [spreadReflect]
    rcases Classical.em (0 < t) with h | h
    · have hf : frac ((2 - t) / 2) = (2 - t) / 2 := frac_of_mem _ (by grind) (by grind)
      rw [hf]; split <;> grind
    · have ht : t = 0 := by grind
      subst ht
      have hf : frac ((2 - 0) / 2) = 0 := by
        rw [show ((2:Rat) - 0) / 2 = 0 + 1 by grind, frac_add_one]
        exact frac_of_mem _ (by grind) (by grind)
      rw [hf]; grind
  · have e : -t = (2 - t) + (-2) := by grind
    have p := (spread_periodicity ((2 - t) + (-2))).2.1
    have e2 : (2 - t) + -2 + 2 = 2 - t := by grind
    rw [e2] at p
    rw [e, ← p]
    simp only [spreadReflect]
    rcases Classical.em (0 < t) with h | h
    · have hf : frac ((2 - t) / 2) = (2 - t) / 2 := frac_of_mem _ (by grind) (by grind)
      rw [hf]; split <;> grind
    · have ht : t = 0 := by grind
      subst ht
      have hf : frac ((2 - 0) / 2) = 0 := by
        rw [show ((2:Rat) - 0) / 2 = 0 + 1 by grind, frac_add_one]
        exact frac_of_mem _ (by grind) (by grind)
      rw [hf]; grind

/-- Gradient parameter of `p` for the vector `p1 → p2`. -/
def linearT (p1 p2 p : Point) : Rat :=
  ((p.x - p1.x) * (p2.x - p1.x) + (p.y - p1.y) * (p2.y - p1.y)) /
    ((p2.x - p1.x) * (p2.x - p1.x) + (p2.y - p1.y) * (p2.y - p1.y))

/-- `p1` is the 0% point, `p2` the 100% point, and lines perpendicular to the vector are
    iso-lines of `t`. -/
theorem linear_t_spec (p1 p2 p : Point) (h : p1 ≠ p2) (k : Rat) :
    linearT p1 p2 p1 = 0 ∧ linearT p1 p2 p2 = 1 ∧
    linearT p1 p2 ⟨p.x - k * (p2.y - p1.y), p.y + k * (p2.x - p1.x)⟩ = linearT p1 p2 p := by
  have hd : (p2.x - p1.x) * (p2.x - p1.x) + (p2.y - p1.y) * (p2.y - p1.y) ≠ 0 := by
    intro h0
    have a := sq_nonneg (p2.x - p1.x); have b := sq_nonneg (p2.y - p1.y)
    have hx : (p2.x - p1.x) * (p2.x - p1.x) = 0 := by grind
    have hy : (p2.y - p1.y) * (p2.y - p1.y) = 0 := by grind
    have hx' : p2.x - p1.x = 0 := by
      rcases Rat.mul_eq_zero.mp hx with h | h <;> exact h
    have hy' : p2.y - p1.y = 0 := by
      rcases Rat.mul_eq_zero.mp hy with h | h <;> exact h
    exact h (by cases p1; cases p2; simp only [Point.mk.injEq] at *; constructor <;> grind)
  refine ⟨?_, ?_, ?_⟩ <;> simp only [linearT]
  · grind
  · grind
  · congr 1; grind

/-- `x1 = x2 ∧ y1 = y2`: the area is painted with the last stop (no gradient vector). -/
def degenerateVector (p1 p2 : Point) : Bool := p1 == p2

theorem spread_codes :
    [SpreadMethod.pad, .reflect, .repeat].map SpreadMethod.code = [1, 2, 3] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Pservers"
  let a := "spec:pservers.html#LinearGradients"
  let ids := ["pservers.LinearGradients", "attribute.spreadMethod", "element.linearGradient"]
  [ ⟨``spread_range, .spec, s, a, "-", ids ++ ["pservers.RadialGradients"],
      "pad / reflect / repeat map every t into [0,1]."⟩,
    ⟨``spread_identity_inside, .spec, s, a, "-", ids,
      "All spread methods are the identity on [0,1)."⟩,
    ⟨``spread_periodicity, .spec, s, a, "-", ids,
      "repeat has period 1, reflect period 2, pad is constant outside [0,1]."⟩,
    ⟨``reflect_symmetry, .spec, s, a, "-", ids,
      "reflect mirrors start-to-end / end-to-start around 1 and 0."⟩,
    ⟨``linear_t_spec, .spec, s, a, "-",
      ["pservers.GradientsIntroduction#1", "pservers.LinearGradients", "attribute.x1", "attribute.y1", "attribute.x2", "attribute.y2",
       "pservers.Gradients", "pservers.GradientsIntroduction"],
      "The gradient vector maps (x1,y1) to 0% and (x2,y2) to 100%; normals are iso-lines."⟩,
    ⟨``spread_codes, .spec, s, "spec:pservers.html#InterfaceSVGGradientElement", "-",
      ["pservers.InterfaceSVGGradientElement", "pservers.InterfaceSVGLinearGradientElement",
       "pservers.DOMInterfaces"],
      "SVG_SPREADMETHOD_PAD/REFLECT/REPEAT = 1/2/3."⟩ ]

end SvgSkiaLean.Spec.Pservers.Spread

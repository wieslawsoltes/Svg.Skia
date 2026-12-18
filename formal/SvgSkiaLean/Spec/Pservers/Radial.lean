import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §13.2.3 Radial gradients and `xlink:href` gradient templates

  * defaults `cx = cy = r = 50%`, `fx = cx`, `fy = cy`;
  * `r < 0` is an error, `r = 0` paints the last stop color;
  * a focal point outside the circle is moved to the intersection of the line from the centre
    to the focus with the circle: `f' = c + (r/d)(f - c)` with `d = |f - c|` (`d` a parameter
    with `d² = |f - c|²`);
  * with the focus at the centre the gradient parameter satisfies `t² = |p - c|² / r²`;
  * `xlink:href`: attributes not defined on the element are taken from the referenced
    gradient (transitively); stops are inherited only when the element has none.
-/

namespace SvgSkiaLean.Spec.Pservers.Radial
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Spec.Types.Numbers

def distSq (p q : Point) : Rat := (p.x - q.x) * (p.x - q.x) + (p.y - q.y) * (p.y - q.y)

/-- Focal point adjustment (`d = |f - c|`, supplied as an exact parameter). -/
def clampFocus (c f : Point) (r d : Rat) : Point :=
  if distSq f c ≤ r * r then f
  else ⟨c.x + r / d * (f.x - c.x), c.y + r / d * (f.y - c.y)⟩

/-- An outside focus is moved onto the circle, along the ray from the centre. -/
theorem clamp_focus_on_circle (c f : Point) (r d : Rat) (hd : 0 < d) (hd2 : d * d = distSq f c)
    (hout : r * r < distSq f c) :
    distSq (clampFocus c f r d) c = r * r ∧
    ∃ k, k * d = r ∧ (clampFocus c f r d).x - c.x = k * (f.x - c.x) ∧
      (clampFocus c f r d).y - c.y = k * (f.y - c.y) := by
  have hn : ¬ distSq f c ≤ r * r := by grind
  have e : d * d⁻¹ = 1 := Rat.mul_inv_cancel _ (Rat.ne_of_gt hd)
  simp only [clampFocus, hn, ite_false]
  refine ⟨?_, r / d, by grind, by grind, by grind⟩
  simp only [distSq] at *
  grind

/-- A focus inside (or on) the circle is unchanged. -/
theorem clamp_focus_inside (c f : Point) (r d : Rat) (h : distSq f c ≤ r * r) :
    clampFocus c f r d = f := by simp [clampFocus, h]

/-- Radial gradient parameter (focus at the centre), squared: `t² = |p - c|² / r²`. -/
def radialTSq (c p : Point) (r : Rat) : Rat := distSq p c / (r * r)

theorem radial_t_spec (c p : Point) (r : Rat) (hr : r ≠ 0) (hp : distSq p c = r * r) :
    radialTSq c c r = 0 ∧ radialTSq c p r = 1 := by
  simp only [radialTSq, distSq] at *
  constructor
  · grind
  · rw [hp]; have : r * r ≠ 0 := by intro h0; rcases Rat.mul_eq_zero.mp h0 with h | h <;> exact hr h
    grind

/-- Radial gradient attributes after defaulting (values in the gradient's unit space). -/
structure RadialAttrs where
  cx : Rat
  cy : Rat
  r : Rat
  fx : Rat
  fy : Rat
  deriving Repr, DecidableEq

/-- Defaults in `objectBoundingBox` units: `50%` = `1/2`; `fx`/`fy` follow `cx`/`cy`. -/
def radialDefaults (cx cy r fx fy : Option Rat) : RadialAttrs :=
  let cx' := cx.getD (1 / 2)
  let cy' := cy.getD (1 / 2)
  ⟨cx', cy', r.getD (1 / 2), fx.getD cx', fy.getD cy'⟩

theorem radial_defaults_spec (a b : Rat) :
    radialDefaults none none none none none = ⟨1 / 2, 1 / 2, 1 / 2, 1 / 2, 1 / 2⟩ ∧
    (radialDefaults (some a) (some b) none none none).fx = a ∧
    (radialDefaults (some a) (some b) none none none).fy = b := ⟨rfl, rfl, rfl⟩

/-- `r`: negative = error (`none`), zero = paint the last stop color (`some false`). -/
def radiusStatus (r : Rat) : Option Bool := if r < 0 then none else some (decide (0 < r))

theorem radius_status_spec :
    radiusStatus (-1) = none ∧ radiusStatus 0 = some false ∧ radiusStatus 1 = some true := by
  simp only [radiusStatus]; refine ⟨?_, ?_, ?_⟩ <;> (repeat' split) <;> simp_all <;> grind

/-- Template resolution along an `xlink:href` chain (self first): first defined value. -/
def inheritAttr {α : Type} : List (Option α) → Option α
  | [] => none
  | some v :: _ => some v
  | none :: rest => inheritAttr rest

/-- Stops: the element's own if any, else the first referenced gradient that has stops. -/
def inheritStops {α : Type} : List (List α) → List α
  | [] => []
  | s :: rest => if s.isEmpty then inheritStops rest else s

theorem template_inheritance {α : Type} (v : α) (rest : List (Option α)) (s : List α)
    (srest : List (List α)) (hs : s ≠ []) :
    inheritAttr (some v :: rest) = some v ∧ inheritAttr (none :: some v :: rest) = some v ∧
    inheritStops (s :: srest) = s ∧ inheritStops ([] :: s :: srest) = s := by
  simp [inheritAttr, inheritStops, hs]

/-- For every radius: negative is an error, zero disables painting (single last-stop colour
  area), positive renders the gradient. -/
theorem radius_status_iff (r : Rat) :
    (radiusStatus r = none ↔ r < 0) ∧ (radiusStatus r = some true ↔ 0 < r) ∧
    (radiusStatus r = some false ↔ r = 0) := by
  unfold radiusStatus
  by_cases hn : r < 0
  · simp only [hn, ite_true, reduceCtorEq, false_iff]; refine ⟨trivial, ?_, ?_⟩ <;> grind
  · simp only [hn, ite_false, reduceCtorEq, Option.some.injEq, decide_eq_true_eq,
      decide_eq_false_iff_not]
    refine ⟨trivial, trivial, ?_⟩; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Pservers"
  let a := "spec:pservers.html#RadialGradients"
  let ids := ["pservers.RadialGradients", "element.radialGradient", "attribute.fx", "attribute.fy",
    "pservers.InterfaceSVGRadialGradientElement"]
  [ ⟨``clamp_focus_on_circle, .spec, s, a, "-", ids ++ ["pservers.RadialGradients#2"],
      "A focal point outside the circle is moved onto the circle along the centre ray."⟩,
    ⟨``clamp_focus_inside, .spec, s, a, "-", ids ++ ["pservers.RadialGradients#2"],
      "A focal point inside the circle is kept."⟩,
    ⟨``radial_t_spec, .spec, s, a, "-", ids ++ ["attribute.cx", "attribute.cy", "attribute.r"],
      "The 0% stop maps to the centre/focus and the 100% stop to the circle."⟩,
    ⟨``radial_defaults_spec, .spec, s, a, "-", ids ++ ["attribute.r"],
      "cx=cy=r=50% by default; fx/fy default to cx/cy."⟩,
    ⟨``radius_status_iff, .spec, s, a, "-", ["pservers.RadialGradients#1", "attribute.r"],
      "For every r: negative is an error, zero disables the gradient, positive renders."⟩,
    ⟨``radius_status_spec, .spec, s, a, "-", ["pservers.RadialGradients#1", "pservers.RadialGradients", "attribute.r"],
      "Negative r is an error; r=0 paints the last stop color."⟩,
    ⟨``template_inheritance, .spec, s, "spec:pservers.html#LinearGradients", "-",
      ["pservers.LinearGradients", "pservers.RadialGradients", "pservers.Patterns",
       "attribute.xlink:href", "attribute.gradientTransform", "attribute.gradientUnits"],
      "xlink:href templates: own attributes win, missing ones and stops are inherited."⟩ ]

end SvgSkiaLean.Spec.Pservers.Radial

import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.Model/Services/SvgGeometryService.cs — equivalent shape paths & path length

  * `CreateRectanglePath` resolves `rx/ry` (`auto` copying, zero disables rounding, clamping to
    half extents). A negative radius is an error and is ignored (treated as `auto`, as in SVG 2
    and browsers); the resolution then matches the specification for every input.
  * Perimeters and `pathLength` normalisation.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgGeometryService
open SvgSkiaLean.Core.Models.Rat

/-- `none` = `auto`. A specified negative radius sets the `auto` flag (`!rxAuto && deviceRx < 0`). -/
def autoIfNegative (o : Option Rat) : Option Rat :=
  match o with | some x => if x < 0 then none else some x | none => none

/-- Implementation of the radius resolution (before clamping). -/
def implRadii (rx ry : Option Rat) : Rat × Rat :=
  let (a, b) : Rat × Rat :=
    match autoIfNegative rx, autoIfNegative ry with
    | none, none => (0, 0)
    | none, some y => (y, y)
    | some x, none => (x, x)
    | some x, some y => (x, y)
  if a = 0 ∨ b = 0 then (0, 0) else (a, b)

/-- SVG 2 / browsers: a negative radius is invalid and behaves as `auto`. -/
def specRadii (rx ry : Option Rat) : Rat × Rat :=
  let valid (o : Option Rat) : Option Rat := match o with | some x => if x < 0 then none else some x | none => none
  match valid rx, valid ry with
  | none, none => (0, 0)
  | none, some y => (y, y)
  | some x, none => (x, x)
  | some x, some y => if x = 0 ∨ y = 0 then (0, 0) else (x, y)

/-- Clamping step (`Math.Min(r, extent/2)`). -/
def clampRadius (r extent : Rat) : Rat := if 0 < r then rmin r (extent / 2) else r

theorem clamped_radius_le_half {r e : Rat} (hr : 0 < r) : clampRadius r e ≤ e / 2 := by
  unfold clampRadius; simp only [hr, ite_true]; exact rmin_le_right _ _

/-- The implementation agrees with the specification for every pair of radii, negative ones
    included (formerly a counterexample: `rx = -5, ry = 10` gave `(5, 10)`). -/
theorem impl_radii_eq_spec (rx ry : Option Rat) : implRadii rx ry = specRadii rx ry := by
  cases rx <;> cases ry <;> simp only [implRadii, specRadii, autoIfNegative] <;> (repeat' split) <;>
    simp_all <;> grind

/-- For non-negative (valid) radii the implementation agrees with the specification. -/
theorem radii_agree_nonneg (x y : Rat) (_hx : 0 ≤ x) (_hy : 0 ≤ y) :
    implRadii (some x) (some y) = specRadii (some x) (some y) ∧
    implRadii none (some y) = specRadii none (some y) ∧
    implRadii (some x) none = specRadii (some x) none ∧
    implRadii none none = specRadii none none :=
  ⟨impl_radii_eq_spec _ _, impl_radii_eq_spec _ _, impl_radii_eq_spec _ _, impl_radii_eq_spec _ _⟩

/-- A negative radius behaves as `auto`: `rx = -5, ry = 10` rounds with `(10, 10)`. -/
theorem negative_radius_is_auto : implRadii (some (-5)) (some 10) = (10, 10) := by
  decide +kernel

/-- Zero in either radius disables rounding (square corners), as the spec requires. -/
theorem zero_radius_square_corners (y : Rat) : implRadii (some 0) (some y) = (0, 0) := by
  rw [impl_radii_eq_spec]; unfold specRadii; by_cases h : y < 0 <;> simp [h]

/-- `GetRectPerimeter`. -/
def rectPerimeter (w h : Rat) : Rat := if w ≤ 0 ∨ h ≤ 0 then 0 else 2 * (w + h)

/-- `GetRoundRectPerimeter` = straight segments + ellipse circumference `C(rx, ry)`. -/
def roundRectPerimeter (w h rx ry circ : Rat) : Rat := 2 * (w - 2 * rx) + 2 * (h - 2 * ry) + circ

/-- With zero radii the round-rect formula degenerates to the plain perimeter (`circ = 0`). -/
theorem round_rect_perimeter_zero_radii {w h : Rat} (hw : 0 < w) (hh : 0 < h) :
    roundRectPerimeter w h 0 0 0 = rectPerimeter w h := by
  unfold roundRectPerimeter rectPerimeter
  have : ¬ (w ≤ 0 ∨ h ≤ 0) := by grind
  simp only [this, ite_false]; grind

/-- `PathLengthNormalization.ToActualDistance(d) = d · actual / specified` (when `pathLength > 0`). -/
def toActual (actual specified d : Rat) : Rat := if 0 < specified then d * actual / specified else d

theorem to_actual_linear (actual specified a b : Rat) :
    toActual actual specified (a + b) = toActual actual specified a + toActual actual specified b := by
  unfold toActual; split <;> grind

/-- `pathLength` maps the author's full length onto the actual length. -/
theorem to_actual_full_length {actual specified : Rat} (h : 0 < specified) :
    toActual actual specified specified = actual := by
  unfold toActual; simp only [h, ite_true]
  have : specified ≠ 0 := by grind
  rw [Rat.div_def]; have := Rat.mul_inv_cancel specified this; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgGeometryService"
  let f := "src/Svg.Model/Services/SvgGeometryService.cs"
  [ ⟨``radii_agree_nonneg, .impl, s, f, "L211-L322", ["shapes.RectElement", "element.rect", "attribute.rx", "attribute.ry"],
      "Rect corner radius resolution matches the spec for valid radii."⟩,
    ⟨``impl_radii_eq_spec, .impl, s, f, "L256-L291", ["shapes.RectElement#1", "shapes.RectElement", "attribute.rx"],
      "Rect corner radius resolution equals the specification for all inputs; negative radii act as auto."⟩,
    ⟨``negative_radius_is_auto, .impl, s, f, "L260-L270", ["shapes.RectElement#1"],
      "A negative rx is ignored and behaves as auto (rx = ry)."⟩,
    ⟨``zero_radius_square_corners, .impl, s, f, "L272-L278", ["shapes.RectElement"],
      "A zero rx or ry yields square corners."⟩,
    ⟨``clamped_radius_le_half, .impl, s, f, "L288-L296", ["shapes.RectElement"],
      "Corner radii are clamped to half the width/height."⟩,
    ⟨``round_rect_perimeter_zero_radii, .impl, s, f, "L641-L664", ["paths.DistanceAlongAPath"],
      "Round-rect perimeter degenerates to the rectangle perimeter for zero radii."⟩,
    ⟨``to_actual_linear, .impl, s, f, "L517-L525", ["paths.DistanceAlongAPath", "attribute.pathLength"],
      "pathLength normalisation is linear in distances."⟩,
    ⟨``to_actual_full_length, .impl, s, f, "L517-L525", ["paths.DistanceAlongAPath"],
      "pathLength maps the author length onto the computed length."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgGeometryService

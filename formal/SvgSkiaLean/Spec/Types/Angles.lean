import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §4.2 `<angle>` and §4.5.15–4.5.16 `SVGAngle` / `SVGAnimatedAngle`

  `angle ::= number ("deg" | "grad" | "rad")?` — a missing unit means degrees.
  Angles are modelled exactly as *fractions of a full turn*; radians need `2π`, which is
  irrational, so it is a positive rational parameter `twoPi` (any approximation the
  implementation uses). Degree and grad conversions are then exact.
-/

namespace SvgSkiaLean.Spec.Types.Angles

/-- `SVGAngle.SVG_ANGLETYPE_*` (`UNKNOWN` = 0 is not a value). -/
inductive AngleUnit | unspecified | deg | rad | grad
  deriving Repr, DecidableEq, Inhabited

def AngleUnit.code : AngleUnit → Nat
  | .unspecified => 1 | .deg => 2 | .rad => 3 | .grad => 4

/-- Turns per one unit (`twoPi` is the radians-per-turn parameter). -/
def turnsPerUnit (twoPi : Rat) : AngleUnit → Rat
  | .unspecified => 1 / 360
  | .deg => 1 / 360
  | .grad => 1 / 400
  | .rad => 1 / twoPi

structure Angle where
  value : Rat
  unit : AngleUnit
  deriving Repr, DecidableEq

/-- Angle as a fraction of a full turn. -/
def Angle.turns (twoPi : Rat) (a : Angle) : Rat := a.value * turnsPerUnit twoPi a.unit

/-- `SVGAngle.value`: the angle in degrees. -/
def Angle.degrees (twoPi : Rat) (a : Angle) : Rat := 360 * a.turns twoPi

/-- `SVGAngle.convertToSpecifiedUnits`. -/
def Angle.convert (twoPi : Rat) (a : Angle) (u : AngleUnit) : Angle :=
  ⟨a.turns twoPi / turnsPerUnit twoPi u, u⟩

/-- A full turn is `360deg = 400grad = 2π rad`, and a unitless angle is in degrees. -/
theorem full_turn {twoPi : Rat} (h : twoPi ≠ 0) :
    Angle.turns twoPi ⟨360, .deg⟩ = 1 ∧ Angle.turns twoPi ⟨400, .grad⟩ = 1 ∧
    Angle.turns twoPi ⟨twoPi, .rad⟩ = 1 ∧ Angle.turns twoPi ⟨360, .unspecified⟩ = 1 := by
  simp only [Angle.turns, turnsPerUnit]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- Unitless angles equal degree angles. -/
theorem unspecified_is_degrees (twoPi v : Rat) :
    Angle.degrees twoPi ⟨v, .unspecified⟩ = Angle.degrees twoPi ⟨v, .deg⟩ ∧
    Angle.degrees twoPi ⟨v, .deg⟩ = v := by
  simp only [Angle.degrees, Angle.turns, turnsPerUnit]; constructor <;> grind

/-- `1grad = 0.9deg` exactly. -/
theorem grad_to_deg (twoPi v : Rat) : Angle.degrees twoPi ⟨v, .grad⟩ = v * (9 / 10) := by
  simp only [Angle.degrees, Angle.turns, turnsPerUnit]; grind

theorem turns_per_unit_ne_zero {twoPi : Rat} (h : twoPi ≠ 0) (u : AngleUnit) :
    turnsPerUnit twoPi u ≠ 0 := by
  cases u <;> simp only [turnsPerUnit] <;> grind

/-- `convertToSpecifiedUnits` preserves the angle and sets the unit type. -/
theorem convert_preserves {twoPi : Rat} (h : twoPi ≠ 0) (a : Angle) (u : AngleUnit) :
    (a.convert twoPi u).turns twoPi = a.turns twoPi ∧ (a.convert twoPi u).unit = u := by
  have hu := turns_per_unit_ne_zero h u
  simp only [Angle.convert, Angle.turns]
  exact ⟨Rat.div_mul_cancel hu, trivial⟩

/-- Converting there and back returns the original value. -/
theorem convert_roundtrip {twoPi : Rat} (h : twoPi ≠ 0) (a : Angle) (u : AngleUnit) :
    (a.convert twoPi u).convert twoPi a.unit = a := by
  have hu := turns_per_unit_ne_zero h u
  have ha := turns_per_unit_ne_zero h a.unit
  obtain ⟨v, w⟩ := a
  simp only [Angle.convert, Angle.turns, Angle.mk.injEq, and_true]
  rw [Rat.div_mul_cancel hu]
  exact Rat.mul_div_cancel ha

/-- Angle-type DOM codes are `1..4` and pairwise distinct. -/
theorem angle_unit_codes :
    [AngleUnit.unspecified, .deg, .rad, .grad].map AngleUnit.code = [1, 2, 3, 4] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Types"
  [ ⟨``full_turn, .spec, s, "spec:types.html#BasicDataTypes", "-", ["types.BasicDataTypes"],
      "A full turn is 360deg = 400grad = 2π rad; a unitless angle is in degrees."⟩,
    ⟨``unspecified_is_degrees, .spec, s, "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes", "types.InterfaceSVGAngle"],
      "SVG_ANGLETYPE_UNSPECIFIED values are degrees."⟩,
    ⟨``grad_to_deg, .spec, s, "spec:types.html#BasicDataTypes", "-", ["types.BasicDataTypes"],
      "1grad = 0.9deg exactly."⟩,
    ⟨``convert_preserves, .spec, s, "spec:types.html#InterfaceSVGAngle", "-",
      ["types.InterfaceSVGAngle", "types.InterfaceSVGAnimatedAngle"],
      "SVGAngle.convertToSpecifiedUnits preserves the angle and sets unitType."⟩,
    ⟨``convert_roundtrip, .spec, s, "spec:types.html#InterfaceSVGAngle", "-",
      ["types.InterfaceSVGAngle"], "Angle unit conversion round-trips exactly."⟩,
    ⟨``angle_unit_codes, .spec, s, "spec:types.html#InterfaceSVGAngle", "-",
      ["types.InterfaceSVGAngle"], "SVG_ANGLETYPE_* codes are 1..4."⟩ ]

end SvgSkiaLean.Spec.Types.Angles

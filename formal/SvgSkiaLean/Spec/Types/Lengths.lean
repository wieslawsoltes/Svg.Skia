import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §4.2 `<length>`, §7.10 Units, §4.5.11–4.5.14 `SVGLength`

  Exact model of length resolution to user units (`px`). The user-agent resolution is a
  parameter `pxPerIn` (SVG 1.1 prose uses 90 dpi, CSS 2.1 and the spec's own example use 96);
  every other absolute unit is an *exact* multiple: `1in = 2.54cm = 25.4mm = 72pt = 6pc`.
  Percentages resolve against a reference length; the "other" (diagonal) reference
  `sqrt(w² + h²)/sqrt(2)` is modelled through its exact square `(w² + h²)/2`.
-/

namespace SvgSkiaLean.Spec.Types.Lengths
open SvgSkiaLean.Spec.Types.Numbers

/-- `SVGLength.SVG_LENGTHTYPE_*` unit kinds (`UNKNOWN` = 0 is not a value). -/
inductive LengthUnit
  | number | percentage | ems | exs | px | cm | mm | inch | pt | pc
  deriving Repr, DecidableEq, Inhabited

/-- DOM constant of each unit type. -/
def LengthUnit.code : LengthUnit → Nat
  | .number => 1 | .percentage => 2 | .ems => 3 | .exs => 4 | .px => 5
  | .cm => 6 | .mm => 7 | .inch => 8 | .pt => 9 | .pc => 10

/-- Attribute-syntax unit suffix (lower case only in presentation attributes). -/
def LengthUnit.suffix : LengthUnit → String
  | .number => "" | .percentage => "%" | .ems => "em" | .exs => "ex" | .px => "px"
  | .cm => "cm" | .mm => "mm" | .inch => "in" | .pt => "pt" | .pc => "pc"

def allUnits : List LengthUnit :=
  [.number, .percentage, .ems, .exs, .px, .cm, .mm, .inch, .pt, .pc]

/-- Context needed to resolve a length to user units. -/
structure LengthCtx where
  /-- Size of one inch in px as determined by the user agent (90 or 96 dpi). -/
  pxPerIn : Rat
  /-- Computed `font-size` (for `em`). -/
  fontSize : Rat
  /-- x-height of the current font (for `ex`). -/
  xHeight : Rat
  /-- Reference length a percentage is relative to (axis dependent). -/
  pctRef : Rat

/-- User units per one unit of `u`. -/
def unitFactor (c : LengthCtx) : LengthUnit → Rat
  | .number => 1
  | .px => 1
  | .inch => c.pxPerIn
  | .cm => c.pxPerIn * (50 / 127)
  | .mm => c.pxPerIn * (5 / 127)
  | .pt => c.pxPerIn / 72
  | .pc => c.pxPerIn / 6
  | .ems => c.fontSize
  | .exs => c.xHeight
  | .percentage => c.pctRef / 100

structure Length where
  value : Rat
  unit : LengthUnit
  deriving Repr, DecidableEq

/-- Resolve a `<length>` to user units (`SVGLength.value`). -/
def lengthToPx (c : LengthCtx) (l : Length) : Rat := l.value * unitFactor c l.unit

/-- Absolute units are exact multiples of each other, independent of the dpi:
    `1in = 2.54cm`, `1cm = 10mm`, `1in = 72pt`, `1pc = 12pt`, `1px = 1` user unit. -/
theorem absolute_unit_relations (c : LengthCtx) :
    unitFactor c .inch = (254 / 100) * unitFactor c .cm ∧
    unitFactor c .cm = 10 * unitFactor c .mm ∧
    unitFactor c .inch = 72 * unitFactor c .pt ∧
    unitFactor c .pc = 12 * unitFactor c .pt ∧
    unitFactor c .px = 1 ∧ unitFactor c .number = 1 := by
  simp only [unitFactor]; refine ⟨?_, ?_, ?_, ?_, trivial, trivial⟩ <;> grind

/-- The §7.10 table at 90 dpi: `1pt = 1.25px`, `1pc = 15px`, `1in = 90px`, and the printed
    `1mm = 3.543307px`, `1cm = 35.43307px` are 7-digit roundings of the exact `90/25.4`. -/
theorem units_at_90dpi (c : LengthCtx) (h : c.pxPerIn = 90) :
    unitFactor c .pt = 5 / 4 ∧ unitFactor c .pc = 15 ∧ unitFactor c .inch = 90 ∧
    unitFactor c .mm - 3543307 / 1000000 < 1 / 1000000 ∧
    3543307 / 1000000 - unitFactor c .mm < 1 / 1000000 ∧
    unitFactor c .cm - 3543307 / 100000 < 1 / 100000 := by
  simp only [unitFactor, h]; refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> grind

/-- The Units example (`width="4in"` ≡ `width="384"`, `stroke-width=".4in"` ≡ `38.4`) assumes
    96 dpi; with 96 dpi `1pt = 4/3 px`. -/
theorem units_example_at_96dpi (c : LengthCtx) (h : c.pxPerIn = 96) :
    lengthToPx c ⟨4, .inch⟩ = 384 ∧ lengthToPx c ⟨2 / 5, .inch⟩ = 192 / 5 ∧
    unitFactor c .pt = 4 / 3 := by
  simp only [lengthToPx, unitFactor, h]; refine ⟨?_, ?_, ?_⟩ <;> grind

/-- `em` / `ex` are relative to font-size / x-height: `2.5em` at `font-size=150` is `375`. -/
theorem relative_units_example (c : LengthCtx) (h : c.fontSize = 150) :
    lengthToPx c ⟨5 / 2, .ems⟩ = 375 ∧ lengthToPx c ⟨1, .ems⟩ = c.fontSize ∧
    lengthToPx c ⟨1, .exs⟩ = c.xHeight := by
  simp only [lengthToPx, unitFactor, h]; refine ⟨?_, ?_, ?_⟩ <;> grind

/-- Unitless numbers and `px` are both user units ("5px" is the same as "5"). -/
theorem px_is_user_unit (c : LengthCtx) (v : Rat) :
    lengthToPx c ⟨v, .px⟩ = v ∧ lengthToPx c ⟨v, .number⟩ = v := by
  simp only [lengthToPx, unitFactor]; constructor <;> grind

/-- Length resolution is linear in the numeric value. -/
theorem length_to_px_linear (c : LengthCtx) (u : LengthUnit) (a b k : Rat) :
    lengthToPx c ⟨a + b, u⟩ = lengthToPx c ⟨a, u⟩ + lengthToPx c ⟨b, u⟩ ∧
    lengthToPx c ⟨k * a, u⟩ = k * lengthToPx c ⟨a, u⟩ := by
  simp only [lengthToPx]; constructor <;> grind

/-- `SVGLength.convertToSpecifiedUnits(u)`: re-express the same length in unit `u`. -/
def convertToSpecifiedUnits (c : LengthCtx) (l : Length) (u : LengthUnit) : Length :=
  ⟨lengthToPx c l / unitFactor c u, u⟩

/-- Conversion preserves `value` whenever the target unit has a non-zero factor. -/
theorem convert_preserves_value (c : LengthCtx) (l : Length) (u : LengthUnit)
    (h : unitFactor c u ≠ 0) :
    lengthToPx c (convertToSpecifiedUnits c l u) = lengthToPx c l ∧
    (convertToSpecifiedUnits c l u).unit = u := by
  simp only [convertToSpecifiedUnits, lengthToPx]
  constructor
  · have := Rat.div_mul_cancel (a := l.value * unitFactor c l.unit) h; grind
  · trivial

/-- Unit-type DOM codes are `1..10`, pairwise distinct, and suffixes are distinct. -/
theorem length_unit_codes :
    allUnits.map LengthUnit.code = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10] ∧
    (allUnits.map LengthUnit.suffix).Nodup := by decide

/-- Axis of a percentage resolved against the nearest viewport. -/
inductive PctAxis | x | y | other
  deriving Repr, DecidableEq

/-- Square of the viewport percentage reference: `w²`, `h²`, or `(w² + h²)/2` for "other"
    lengths (the square of `sqrt(w²+h²)/sqrt(2)`). -/
def viewportRefSq (w h : Rat) : PctAxis → Rat
  | .x => w * w
  | .y => h * h
  | .other => (w * w + h * h) / 2

/-- `r` is the (nonnegative) percentage reference for an axis. -/
def IsViewportRef (w h : Rat) (a : PctAxis) (r : Rat) : Prop := 0 ≤ r ∧ r * r = viewportRefSq w h a

/-- `x`/`y` percentages use the viewport width/height directly. -/
theorem viewport_ref_axes {w h : Rat} (hw : 0 ≤ w) (hh : 0 ≤ h) :
    IsViewportRef w h .x w ∧ IsViewportRef w h .y h := ⟨⟨hw, rfl⟩, ⟨hh, rfl⟩⟩

/-- For a square viewport the diagonal reference equals the side. -/
theorem viewport_ref_other_square {w : Rat} (hw : 0 ≤ w) : IsViewportRef w w .other w := by
  refine ⟨hw, ?_⟩; simp only [viewportRefSq]; grind

/-- The diagonal reference lies between the smaller and larger side (on squares). -/
theorem viewport_ref_other_between {w h : Rat} (hwh : w ≤ h) (hw : 0 ≤ w) :
    w * w ≤ viewportRefSq w h .other ∧ viewportRefSq w h .other ≤ h * h := by
  simp only [viewportRefSq]
  have h1 : w * w ≤ h * h := by
    have := Rat.mul_le_mul_of_nonneg_left hwh hw
    have := Rat.mul_le_mul_of_nonneg_right hwh (Rat.le_trans hw hwh)
    grind
  constructor <;> grind

/-- A percentage of the reference, squared, is the squared percentage times `refSq`. -/
theorem percentage_of_ref_sq (w h p r : Rat) (a : PctAxis) (hr : IsViewportRef w h a r) :
    (p / 100 * r) * (p / 100 * r) = (p / 100) * (p / 100) * viewportRefSq w h a := by
  rw [← hr.2]; grind

/-- A percentage length with `pctRef = r` resolves to `p% · r`. -/
theorem percentage_resolution (c : LengthCtx) (p : Rat) :
    lengthToPx c ⟨p, .percentage⟩ = p / 100 * c.pctRef := by
  simp only [lengthToPx, unitFactor]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Types"
  [ ⟨``absolute_unit_relations, .spec, s, "spec:coords.html#Units", "-",
      ["coords.InitialCoordinateSystem#2", "coords.InitialCoordinateSystem#1", "coords.Units", "types.BasicDataTypes"],
      "Absolute units are exact multiples: 1in=2.54cm=25.4mm=72pt=6pc; px is the user unit."⟩,
    ⟨``units_at_90dpi, .spec, s, "spec:coords.html#Units", "-", ["coords.Units"],
      "At 90 dpi 1pt=1.25px, 1pc=15px, 1in=90px; printed mm/cm values are 7-digit roundings."⟩,
    ⟨``units_example_at_96dpi, .spec, s, "spec:coords.html#Units", "-", ["coords.InitialCoordinateSystem#1", "coords.Units"],
      "The Units example equates 4in with 384 user units, i.e. it assumes 96 dpi."⟩,
    ⟨``relative_units_example, .spec, s, "spec:coords.html#Units", "-",
      ["coords.Units", "property.font-size"],
      "em/ex resolve against font-size/x-height (2.5em at font-size 150 = 375)."⟩,
    ⟨``px_is_user_unit, .spec, s, "spec:coords.html#Units", "-", ["coords.Units"],
      "\"5px\" is the same as \"5\": px equals one user unit."⟩,
    ⟨``length_to_px_linear, .spec, s, "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes"], "Length resolution is linear in the numeric value."⟩,
    ⟨``convert_preserves_value, .spec, s, "spec:types.html#InterfaceSVGLength", "-",
      ["types.InterfaceSVGLength", "types.InterfaceSVGAnimatedLength"],
      "SVGLength.convertToSpecifiedUnits preserves value and switches unitType."⟩,
    ⟨``length_unit_codes, .spec, s, "spec:types.html#InterfaceSVGLength", "-",
      ["types.InterfaceSVGLength", "types.InterfaceSVGLengthList"],
      "SVG_LENGTHTYPE_* codes are 1..10 and unit suffixes are distinct."⟩,
    ⟨``viewport_ref_axes, .spec, s, "spec:coords.html#Units", "-", ["coords.Units"],
      "x/width percentages use actual-width, y/height use actual-height."⟩,
    ⟨``viewport_ref_other_square, .spec, s, "spec:coords.html#Units", "-", ["coords.Units"],
      "sqrt((w²+h²)/2) equals the side length for a square viewport."⟩,
    ⟨``viewport_ref_other_between, .spec, s, "spec:coords.html#Units", "-", ["coords.Units"],
      "The diagonal percentage reference lies between min and max viewport side."⟩,
    ⟨``percentage_of_ref_sq, .spec, s, "spec:coords.html#Units", "-",
      ["coords.Units", "types.BasicDataTypes"],
      "Squared form of p% of the diagonal reference."⟩,
    ⟨``percentage_resolution, .spec, s, "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes"], "A <percentage> length resolves to p/100 of its reference."⟩ ]

end SvgSkiaLean.Spec.Types.Lengths

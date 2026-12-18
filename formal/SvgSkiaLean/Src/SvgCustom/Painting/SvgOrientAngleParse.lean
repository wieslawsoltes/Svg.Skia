import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Painting/SvgOrientConverter.cs — marker `orient` as an SVG `<angle>`

  SVG 1.1 §4.2: an `<angle>` is a `<number>` optionally followed by a lower-case unit identifier
  (`deg`, `grad`, `rad`; `turn` as in CSS Values 3); without a unit it is in degrees.
  `TryParseAngle` strips the unit suffix — testing `grad` before `rad`, since `grad` ends in
  `rad` — and scales the invariant-culture number to degrees. The model reads the text reversed,
  so suffix dispatch is a prefix match. Radians are kept symbolic (factor `180/π`).
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgOrientAngleParse

inductive Unit | none | deg | grad | rad | turn
  deriving DecidableEq, Repr

/-- Suffix dispatch of `TryParseAngle` on the reversed text: `(unit, reversed number)`. -/
def dispatchRev : List Char → Unit × List Char
  | 'd' :: 'a' :: 'r' :: 'g' :: rest => (.grad, rest)
  | 'g' :: 'e' :: 'd' :: rest => (.deg, rest)
  | 'd' :: 'a' :: 'r' :: rest => (.rad, rest)
  | 'n' :: 'r' :: 'u' :: 't' :: rest => (.turn, rest)
  | l => (.none, l)

def dispatch (s : List Char) : Unit × List Char :=
  let r := dispatchRev s.reverse
  (r.1, r.2.reverse)

/-- `grad` is recognised as gradians, not as `g` followed by radians. -/
theorem grad_suffix (s : List Char) : dispatch (s ++ ['g', 'r', 'a', 'd']) = (.grad, s) := by
  simp [dispatch, dispatchRev]

theorem deg_suffix (s : List Char) : dispatch (s ++ ['d', 'e', 'g']) = (.deg, s) := by
  simp [dispatch, dispatchRev]

theorem turn_suffix (s : List Char) : dispatch (s ++ ['t', 'u', 'r', 'n']) = (.turn, s) := by
  simp [dispatch, dispatchRev]

/-- Rational unit factors to degrees (`rad` handled symbolically in C#). -/
def scale : Unit → Option Rat
  | .none => some 1
  | .deg => some 1
  | .grad => some (9 / 10)
  | .turn => some 360
  | .rad => none

def toDegrees (u : Unit) (x : Rat) : Option Rat := (scale u).map (· * x)

/-- A unit-less angle and the same number in `deg` denote the same angle. -/
theorem unitless_is_degrees (x : Rat) : toDegrees .none x = toDegrees .deg x := rfl

/-- `100grad` = `90deg` = `0.25turn`; units scale linearly. -/
theorem unit_conversions :
    toDegrees .grad 100 = some 90 ∧ toDegrees .turn (1 / 4) = some 90 ∧ toDegrees .deg 90 = some 90 := by
  decide +kernel

theorem to_degrees_linear (u : Unit) (a b : Rat) :
    toDegrees u (a + b) = (do let x ← toDegrees u a; let y ← toDegrees u b; pure (x + y)) := by
  cases u <;> simp [toDegrees, scale] <;> grind

/-- Upper-case units are not unit identifiers (SVG 1.1 requires lower case): `45DEG` keeps the
    whole text as the number, which then fails to parse. -/
theorem upper_case_unit_not_recognised : dispatch "45DEG".toList = (.none, "45DEG".toList) := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgOrientConverter"
  let file := "src/Svg.Custom/Painting/SvgOrientConverter.cs"
  [ ⟨``grad_suffix, .impl, s, file, "L43-L68", ["types.BasicDataTypes#3", "types.BasicDataTypes#4"],
      "TryParseAngle tests grad before rad, so gradians are never misread as radians."⟩,
    ⟨``deg_suffix, .impl, s, file, "L43-L68", ["types.BasicDataTypes#3"],
      "A deg suffix is stripped and the number is read in degrees."⟩,
    ⟨``turn_suffix, .impl, s, file, "L43-L68", ["types.BasicDataTypes"],
      "A turn suffix is stripped (CSS Values 3 extension)."⟩,
    ⟨``unitless_is_degrees, .impl, s, file, "L68-L76", ["types.BasicDataTypes#4"],
      "A unit-less angle is in degrees."⟩,
    ⟨``unit_conversions, .impl, s, file, "L43-L76", ["types.BasicDataTypes#3", "attribute.orient"],
      "Angle units convert to degrees: 100grad = 0.25turn = 90deg."⟩,
    ⟨``to_degrees_linear, .impl, s, file, "L68-L76", ["types.BasicDataTypes"],
      "Unit conversion to degrees is linear."⟩,
    ⟨``upper_case_unit_not_recognised, .impl, s, file, "L43-L68", ["types.BasicDataTypes#4"],
      "Unit identifiers must be lower case; 45DEG is rejected."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgOrientAngleParse

import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §4.2 `<length>` syntax in presentation attributes and style sheets

  Presentation attribute: `length ::= number ("em"|"ex"|"px"|"in"|"cm"|"mm"|"pt"|"pc"|"%")?`
  with lower-case unit identifiers; without a unit the value is in user units. In style
  sheets (CSS2) unit identifiers are matched case-insensitively and a unit is required for
  non-zero values of CSS2-defined properties. Only the unit suffix is modelled here; the number
  grammar is `Types.Numbers`.
-/

namespace SvgSkiaLean.Spec.Types.BasicDataTypes

def units : List (List Char) :=
  ["em", "ex", "px", "in", "cm", "mm", "pt", "pc", "%"].map String.toList

def lowerAscii (c : Char) : Char := if 'A' ≤ c ∧ c ≤ 'Z' then Char.ofNat (c.toNat + 32) else c

inductive LengthUnit | user | unit (u : List Char)
  deriving DecidableEq, Repr

/-- Presentation-attribute unit suffix (case-sensitive). -/
def attrUnit (suffix : List Char) : Option LengthUnit :=
  if suffix = [] then some .user else if units.contains suffix then some (.unit suffix) else none

/-- CSS unit suffix: case-insensitive; a unitless non-zero value is invalid for CSS2 properties. -/
def cssUnit (suffix : List Char) (isZero : Bool) : Option LengthUnit :=
  if suffix = [] then (if isZero then some .user else none)
  else if units.contains (suffix.map lowerAscii) then some (.unit (suffix.map lowerAscii)) else none

theorem length_syntax :
    attrUnit [] = some .user ∧ attrUnit "px".toList = some (.unit "px".toList) ∧
    attrUnit ['%'] = some (.unit ['%']) ∧ attrUnit "PX".toList = none ∧ attrUnit "pt ".toList = none ∧
    cssUnit "PX".toList false = some (.unit "px".toList) ∧ cssUnit [] false = none ∧
    cssUnit [] true = some .user := by
  decide

inductive AngleUnit | deg | grad | rad
  deriving DecidableEq, Repr

def angleOfSuffix (s : List Char) : Option AngleUnit :=
  if s = "deg".toList then some .deg else if s = "grad".toList then some .grad
  else if s = "rad".toList then some .rad else none

/-- Presentation attribute `angle ::= number ("deg" | "grad" | "rad")?`, lower case; no unit
  means degrees. -/
def attrAngleUnit (suffix : List Char) : Option AngleUnit :=
  if suffix = [] then some .deg else angleOfSuffix suffix

/-- Style sheet `angle ::= number (~"deg" | ~"grad" | ~"rad")?` (case-insensitive); a unit is
  required for non-zero values of CSS2 properties, optional (degrees) for SVG properties. -/
def cssAngleUnit (suffix : List Char) (css2Property isZero : Bool) : Option AngleUnit :=
  if suffix = [] then (if css2Property && !isZero then none else some .deg)
  else angleOfSuffix (suffix.map lowerAscii)

theorem css_angle_syntax (suffix : List Char) (c z : Bool) (h : suffix ≠ []) :
    cssAngleUnit suffix c z = angleOfSuffix (suffix.map lowerAscii) ∧
    cssAngleUnit [] true false = none ∧ cssAngleUnit [] false false = some .deg ∧
    cssAngleUnit "DEG".toList true false = some .deg ∧ cssAngleUnit "Rad".toList true false = some .rad := by
  refine ⟨by simp [cssAngleUnit, h], by decide, by decide, by decide, by decide⟩

theorem attr_angle_syntax (suffix : List Char) (u : AngleUnit) (h : attrAngleUnit suffix = some u) :
    (suffix = [] ∧ u = .deg) ∨ suffix.map lowerAscii = suffix := by
  unfold attrAngleUnit angleOfSuffix at h
  by_cases h0 : suffix = []
  · simp_all
  · right
    simp only [h0, ite_false] at h
    split at h
    · rename_i hs; subst hs; decide
    · split at h
      · rename_i hs; subst hs; decide
      · split at h
        · rename_i hs; subst hs; decide
        · cases h

theorem attr_angle_examples :
    attrAngleUnit [] = some .deg ∧ attrAngleUnit "grad".toList = some .grad ∧
    attrAngleUnit "DEG".toList = none := by decide

private theorem units_lower (u : List Char) (h : u ∈ units) : u.map lowerAscii = u := by
  simp only [units, List.map_cons, List.map_nil, List.mem_cons, List.not_mem_nil, or_false] at h
  rcases h with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> decide

/-- Presentation attribute `<length>`: the suffix is absent (user units) or one of the listed
  unit identifiers, which are all lower case; every listed identifier is accepted. -/
theorem attr_length_pattern (suffix : List Char) (u : LengthUnit) :
    (attrUnit suffix = some u →
      (suffix = [] ∧ u = .user) ∨ (suffix ∈ units ∧ u = .unit suffix ∧ suffix.map lowerAscii = suffix)) ∧
    (suffix ∈ units → attrUnit suffix = some (.unit suffix)) := by
  constructor
  · intro h
    unfold attrUnit at h
    by_cases h0 : suffix = []
    · simp_all
    · right
      by_cases hm : units.contains suffix = true
      · simp only [h0, hm, ite_true, ite_false, Option.some.injEq] at h
        have hm' : suffix ∈ units := by simpa using hm
        exact ⟨hm', h.symm, units_lower _ hm'⟩
      · have hm' : suffix ∉ units := by simpa using hm
        simp [h0, hm'] at h
  · intro hm
    have h0 : suffix ≠ [] := by intro e; subst e; simp [units] at hm
    simp [attrUnit, h0, hm]

/-- Style-sheet `<length>`: a unit is required for every non-zero value; given units are matched
  case-insensitively against the listed identifiers. -/
theorem css_length_pattern (suffix : List Char) (isZero : Bool) (u : List Char) :
    (cssUnit [] isZero = some .user ↔ isZero = true) ∧
    (cssUnit suffix isZero = some (.unit u) → u ∈ units ∧ suffix.map lowerAscii = u) := by
  refine ⟨by cases isZero <;> simp [cssUnit], fun h => ?_⟩
  unfold cssUnit at h
  by_cases h0 : suffix = []
  · subst h0; cases isZero <;> simp at h
  · by_cases hm : units.contains (suffix.map lowerAscii) = true
    · simp only [h0, hm, ite_true, ite_false, Option.some.injEq, LengthUnit.unit.injEq] at h
      subst h; exact ⟨by simpa using hm, rfl⟩
    · have hm' : suffix.map lowerAscii ∉ units := by simpa using hm
      simp [h0, hm'] at h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``attr_length_pattern, .spec, "Spec/Types", "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes#7", "types.BasicDataTypes#8"],
      "For every suffix: attribute lengths take no unit (user units) or a lower-case identifier."⟩,
    ⟨``css_length_pattern, .spec, "Spec/Types", "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes#5", "types.BasicDataTypes#6"],
      "For every suffix: CSS lengths need a unit unless zero; units match case-insensitively."⟩,
    ⟨``length_syntax, .spec, "Spec/Types", "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes#5", "types.BasicDataTypes#6", "types.BasicDataTypes#7",
       "types.BasicDataTypes#8"],
      "Length units: lower-case in presentation attributes (none = user units); CSS needs a unit."⟩,
    ⟨``css_angle_syntax, .spec, "Spec/Types", "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes#1", "types.BasicDataTypes#2"],
      "Style sheet angles: case-insensitive units; CSS2 properties need a unit when non-zero."⟩,
    ⟨``attr_angle_syntax, .spec, "Spec/Types", "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes#3", "types.BasicDataTypes#4"],
      "Presentation-attribute angle units are lower case; no unit means degrees."⟩,
    ⟨``attr_angle_examples, .spec, "Spec/Types", "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes#3", "types.BasicDataTypes#4"],
      "deg/grad/rad in lower case are accepted; upper case is rejected in attributes."⟩ ]

end SvgSkiaLean.Spec.Types.BasicDataTypes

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

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``length_syntax, .spec, "Spec/Types", "spec:types.html#BasicDataTypes", "-",
      ["types.BasicDataTypes#5", "types.BasicDataTypes#6", "types.BasicDataTypes#7",
       "types.BasicDataTypes#8"],
      "Length units: lower-case in presentation attributes (none = user units); CSS needs a unit."⟩ ]

end SvgSkiaLean.Spec.Types.BasicDataTypes

import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/DataTypes/SvgViewBox.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.DataTypes.SvgViewBoxDepth

inductive Ty | string | other deriving DecidableEq

def canConvertFrom (t : Ty) (base : Bool) : Bool := if t = .string then true else base

theorem view_box_can_convert_from (t : Ty) (base : Bool) :
    canConvertFrom t base = false ↔ t = .other ∧ base = false := by
  cases t <;> cases base <;> decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``view_box_can_convert_from, .impl, "Svg.Custom/SvgViewBox", "src/Svg.Custom/DataTypes/SvgViewBox.cs", "L155-L161", [],
      "viewBox converts from strings, else the base converter decides."⟩ ]

end SvgSkiaLean.Src.SvgCustom.DataTypes.SvgViewBoxDepth

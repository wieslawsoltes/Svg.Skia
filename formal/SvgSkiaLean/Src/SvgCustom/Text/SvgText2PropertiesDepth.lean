import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Text/SvgText2Properties.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Text.SvgText2PropertiesDepth

inductive WhiteSpace | normal | pre | noWrap | preWrap | breakSpaces | preLine deriving DecidableEq

theorem white_space_default (computed : Option WhiteSpace) (w : WhiteSpace) :
    computed.getD .normal = w ↔ computed = some w ∨ (computed = none ∧ w = .normal) := by
  cases computed <;> simp [eq_comm]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``white_space_default, .impl, "Svg.Custom/SvgText2Properties", "src/Svg.Custom/Text/SvgText2Properties.cs", "L55-L60", [],
      "white-space is the computed value, else normal."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Text.SvgText2PropertiesDepth

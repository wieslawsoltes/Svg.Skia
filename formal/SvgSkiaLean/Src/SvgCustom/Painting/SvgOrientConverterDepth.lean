import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Painting/SvgOrientConverter.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgOrientConverterDepth

inductive Ty | string | other deriving DecidableEq

def canConvert (t : Ty) (base : Bool) : Bool := if t = .string then true else base

theorem orient_can_convert_from (t : Ty) (base : Bool) : canConvert t base = false ↔ t = .other ∧ base = false := by
  cases t <;> cases base <;> decide

theorem orient_can_convert_to (base : Bool) : canConvert .string base = true := by simp [canConvert]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgOrientConverter"
  let f := "src/Svg.Custom/Painting/SvgOrientConverter.cs"
  [ ⟨``orient_can_convert_from, .impl, s, f, "L90-L96", [], "orient converts from strings, else defers to the base converter."⟩,
    ⟨``orient_can_convert_to, .impl, s, f, "L98-L104", [], "orient always converts to strings."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgOrientConverterDepth

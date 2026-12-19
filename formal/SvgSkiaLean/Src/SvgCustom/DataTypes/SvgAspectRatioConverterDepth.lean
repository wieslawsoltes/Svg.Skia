import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/DataTypes/SvgAspectRatioConverter.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.DataTypes.SvgAspectRatioConverterDepth

inductive Ty | string | other deriving DecidableEq

def canConvert (t : Ty) (base : Bool) : Bool := if t = .string then true else base

theorem par_can_convert_from (t : Ty) (base : Bool) : canConvert t base = (t == .string || base) := by
  cases t <;> simp [canConvert]

theorem par_can_convert_to (t : Ty) (base : Bool) (h : t = .string) : canConvert t base = true := by
  simp [canConvert, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgAspectRatioConverter"
  let f := "src/Svg.Custom/DataTypes/SvgAspectRatioConverter.cs"
  [ ⟨``par_can_convert_from, .impl, s, f, "L108-L116", [], "preserveAspectRatio converts from strings, else the base converter decides."⟩,
    ⟨``par_can_convert_to, .impl, s, f, "L118-L126", [], "preserveAspectRatio always converts to strings."⟩ ]

end SvgSkiaLean.Src.SvgCustom.DataTypes.SvgAspectRatioConverterDepth

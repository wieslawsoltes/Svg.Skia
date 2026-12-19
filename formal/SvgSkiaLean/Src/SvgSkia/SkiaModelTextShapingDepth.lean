import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SkiaModel.TextShaping.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelTextShapingDepth

/-- `TextAdvanceCacheKey.Equals(object)`: only keys compare, by value. -/
def equalsObj {K : Type} [DecidableEq K] (self : K) (obj : Option K) : Bool :=
  match obj with
  | some o => decide (self = o)
  | none => false

theorem equals_obj_spec {K : Type} [DecidableEq K] (k j : K) :
    equalsObj k (some k) = true ∧ equalsObj k none = false ∧ (equalsObj k (some j) = equalsObj j (some k)) := by
  by_cases h : k = j <;> simp [equalsObj, h, eq_comm]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``equals_obj_spec, .impl, "Svg.Skia/SkiaModel.TextShaping", "src/Svg.Skia/SkiaModel.TextShaping.cs", "L95-L98", [],
      "Text advance keys are equal only to keys, reflexively and symmetrically."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelTextShapingDepth

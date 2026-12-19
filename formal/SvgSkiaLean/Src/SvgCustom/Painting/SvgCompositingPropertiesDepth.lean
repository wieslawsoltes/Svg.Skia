import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Painting/SvgCompositingProperties.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgCompositingPropertiesDepth

inductive Isolation | auto | isolate deriving DecidableEq
inductive Blend | normal | other (n : Nat) deriving DecidableEq

theorem isolation_default (computed : Option Isolation) :
    computed.getD .auto = .isolate ↔ computed = some .isolate := by
  cases computed with
  | none => simp
  | some i => cases i <;> simp

theorem mix_blend_default (computed : Option Blend) : computed = none → computed.getD .normal = .normal := by
  intro h; simp [h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCompositingProperties"
  let f := "src/Svg.Custom/Painting/SvgCompositingProperties.cs"
  [ ⟨``isolation_default, .impl, s, f, "L52-L57", [], "isolation is isolate only when computed so; otherwise auto."⟩,
    ⟨``mix_blend_default, .impl, s, f, "L64-L69", [], "mix-blend-mode defaults to normal."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgCompositingPropertiesDepth

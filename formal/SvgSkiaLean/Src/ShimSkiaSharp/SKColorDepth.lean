import SvgSkiaLean.Core.LawEntry

/-! # src/ShimSkiaSharp/SKColor.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKColorDepth

/-- `SKColor.Equals(object)`: equal only to another `SKColor` with the same four channels. -/
def equalsObj (c : Nat × Nat × Nat × Nat) (obj : Option (Nat × Nat × Nat × Nat)) : Bool :=
  match obj with
  | some o => o == c
  | none => false

theorem equals_obj_spec (c o : Nat × Nat × Nat × Nat) :
    equalsObj c (some o) = true ↔ o = c := by
  simp [equalsObj]

theorem equals_obj_reflexive_and_other_types (c : Nat × Nat × Nat × Nat) :
    equalsObj c (some c) = true ∧ equalsObj c none = false := by
  simp [equalsObj]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKColor"
  let f := "src/ShimSkiaSharp/SKColor.cs"
  [ ⟨``equals_obj_spec, .impl, s, f, "L44-L45", [], "Equals(object) holds exactly for an SKColor with the same channels; other types never match."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKColorDepth

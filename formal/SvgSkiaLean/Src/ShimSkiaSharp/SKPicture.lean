import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKPicture.cs — deep clone with cycle detection (`Enter`/`Exit`).
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKPicture

/-- `CloneContext.Enter` fails iff the source is already in progress. -/
def enter (inProgress : List Nat) (x : Nat) : Option (List Nat) :=
  if x ∈ inProgress then none else some (x :: inProgress)

/-- Cloning a picture that (transitively) contains itself throws instead of recursing forever. -/
theorem cyclic_picture_clone_rejected (x : Nat) (stack : List Nat) (h : x ∈ stack) : enter stack x = none := by
  simp [enter, h]

theorem acyclic_enter_succeeds (x : Nat) (stack : List Nat) (h : x ∉ stack) : enter stack x = some (x :: stack) := by
  simp [enter, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKPicture"
  [
    ⟨``cyclic_picture_clone_rejected, .impl, s, "src/ShimSkiaSharp/SKPicture.cs", "L9-L27", [],
      "Cyclic pictures are rejected by DeepClone (no infinite recursion)."⟩,
    ⟨``acyclic_enter_succeeds, .impl, s, "src/ShimSkiaSharp/SKPicture.cs", "L9-L27", [],
      "Acyclic nesting enters successfully."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKPicture

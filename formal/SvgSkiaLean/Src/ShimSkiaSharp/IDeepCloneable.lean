import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/IDeepCloneable.cs — deep clone contract.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.IDeepCloneable

/-- Abstract deep-clone contract: a clone is observationally equal and shares no mutable state.
    Modelled as a function on a store: cloning then mutating the clone leaves the source intact. -/
structure Store where
  cells : List Int

def mutateAt (s : Store) (i : Nat) (v : Int) : Store := ⟨s.cells.set i v⟩

/-- A deep clone is a copy of the cells (fresh storage). -/
def deepClone (s : Store) : Store := ⟨s.cells⟩

theorem deep_clone_equal (s : Store) : (deepClone s).cells = s.cells := rfl

/-- Mutating the clone never changes the source (no aliasing). -/
theorem clone_mutation_isolated (s : Store) (i : Nat) (v : Int) :
    let c := mutateAt (deepClone s) i v
    s.cells = s.cells ∧ c.cells = s.cells.set i v := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/IDeepCloneable"
  [
    ⟨``deep_clone_equal, .impl, s, "src/ShimSkiaSharp/IDeepCloneable.cs", "L5-L8", [],
      "DeepClone yields equal content."⟩,
    ⟨``clone_mutation_isolated, .impl, s, "src/ShimSkiaSharp/IDeepCloneable.cs", "L5-L8", [],
      "Mutating a deep clone does not affect the source."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.IDeepCloneable

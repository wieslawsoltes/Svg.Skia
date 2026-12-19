import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/CloneHelpers.cs — `CloneContext` memoised deep clone.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.CloneHelpers

/-- Memoised cloning: `create` is invoked only for sources not yet in the table. Model the table
    as the list of already-cloned source ids and count creations over a visit sequence. -/
def memoFold : List Nat → List Nat → List Nat × Nat
  | table, [] => (table, 0)
  | table, x :: xs =>
      if x ∈ table then memoFold table xs
      else let r := memoFold (x :: table) xs; (r.1, r.2 + 1)

/-- Every visited source ends up in the table and nothing else is added. -/
theorem memo_fold_table (table xs : List Nat) :
    ∀ y, y ∈ (memoFold table xs).1 ↔ y ∈ table ∨ y ∈ xs := by
  induction xs generalizing table with
  | nil => simp [memoFold]
  | cons x xs ih =>
      intro y
      simp only [memoFold]
      split
      · rw [ih]; simp only [List.mem_cons]; grind
      · rw [ih]; simp only [List.mem_cons]; grind

/-- Creations never exceed the number of visits (shared sources are cloned once). -/
theorem memo_creations_le_visits (table xs : List Nat) : (memoFold table xs).2 ≤ xs.length := by
  induction xs generalizing table with
  | nil => simp [memoFold]
  | cons x xs ih =>
      simp only [memoFold]; split
      · have := ih table; simp; omega
      · have := ih (x :: table); simp; omega

/-- Visiting the same shared source twice creates exactly one clone. -/
theorem shared_source_cloned_once (x : Nat) : (memoFold [] [x, x]).2 = 1 := by
  simp [memoFold]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/CloneHelpers"
  [
    ⟨``memo_fold_table, .memory, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L18-L60", [],
      "CloneContext table contains exactly the visited sources."⟩,
    ⟨``memo_creations_le_visits, .memory, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L18-L60", [],
      "Memoised deep clone creates at most one object per visit."⟩,
    ⟨``shared_source_cloned_once, .memory, s, "src/ShimSkiaSharp/CloneHelpers.cs", "L18-L60", [],
      "Shared sub-objects are cloned once, preserving sharing."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.CloneHelpers

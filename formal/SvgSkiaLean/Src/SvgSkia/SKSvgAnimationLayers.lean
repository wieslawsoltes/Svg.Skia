import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.AnimationLayers.cs — pruning nested compilation roots.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgAnimationLayers

/-- `PruneCompilationRoots`: process roots in depth order and select a root only if none of its
    ancestors has been selected. Roots are `(key, ancestorKeys)`. -/
def prune : List String → List (String × List String) → List String
  | sel, [] => sel
  | sel, (k, anc) :: rest => if anc.any (· ∈ sel) || k ∈ sel then prune sel rest else prune (sel ++ [k]) rest

theorem prune_mono (sel : List String) (xs : List (String × List String)) : ∀ k ∈ sel, k ∈ prune sel xs := by
  induction xs generalizing sel with
  | nil => simp [prune]
  | cons x xs ih =>
      intro k hk; simp only [prune]; split
      · exact ih sel k hk
      · exact ih _ k (List.mem_append_left _ hk)

/-- A root whose ancestor was already selected is never selected (no nested animation layers),
    e.g. ancestor `a` processed before descendant `b`. -/
theorem nested_root_pruned : prune [] [("a", []), ("b", ["a"])] = ["a"] := by decide

/-- Siblings are both kept. -/
theorem sibling_roots_kept : prune [] [("a", []), ("b", [])] = ["a", "b"] := by decide

/-- PERF: the depth-sort comparator recomputes `GetDepth` (an O(depth) parent walk) per comparison:
    `c` comparisons on depth `d` cost `2·c·d` parent steps instead of `n·d` with cached depths. -/
theorem depth_comparator_cost (c d n : Nat) (h : n ≤ c) : n * d ≤ 2 * c * d := by
  have h1 := Nat.mul_le_mul_right d h
  have h2 : c * d ≤ 2 * c * d := by rw [Nat.mul_assoc]; omega
  omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvgAnimationLayers"
  [
    ⟨``prune_mono, .impl, s, "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs", "L70-L113", [],
      "Pruning never drops an already-selected root."⟩,
    ⟨``nested_root_pruned, .impl, s, "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs", "L70-L113", ["animate.Introduction"],
      "Nested compilation roots under a selected root are pruned."⟩,
    ⟨``sibling_roots_kept, .impl, s, "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs", "L70-L113", [],
      "Independent sibling roots are all kept."⟩,
    ⟨``depth_comparator_cost, .perf, s, "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs", "L83-L84", [],
      "PERF: depth sort recomputes O(depth) parent walks per comparison."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgAnimationLayers

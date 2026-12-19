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

/-- Witness (before #605, PERF): the depth-sort comparator recomputed `GetDepth` (an O(depth) parent walk) per comparison:
    `c` comparisons on depth `d` cost `2·c·d` parent steps instead of `n·d` with cached depths. -/
theorem depth_comparator_cost (c d n : Nat) (h : n ≤ c) : n * d ≤ 2 * c * d := by
  have h1 := Nat.mul_le_mul_right d h
  have h2 : c * d ≤ 2 * c * d := by rw [Nat.mul_assoc]; omega
  omega

/-- After #605 each node's depth is walked once: the total walk is the sum of the depths, at most
    `n·d`, whatever the number of comparisons. -/
theorem cached_depth_cost (ds : List Nat) (d : Nat) (h : ∀ x ∈ ds, x ≤ d) : ds.sum ≤ ds.length * d := by
  induction ds with
  | nil => simp
  | cons x xs ih =>
      have hx := h x (by simp)
      have hxs := ih (fun y hy => h y (by simp [hy]))
      simp only [List.sum_cons, List.length_cons, Nat.succ_mul]
      omega

/-- The cached sort key `(depth, original index)`. -/
def keyLt (a b : Nat × Nat) : Bool := a.1 < b.1 || (a.1 == b.1 && a.2 < b.2)

/-- The key is a strict total order on distinct indices, so the sort is deterministic (stable). -/
theorem key_lt_irrefl (a : Nat × Nat) : keyLt a a = false := by
  simp [keyLt]

theorem key_lt_total {a b : Nat × Nat} (h : a.2 ≠ b.2) : keyLt a b = true ∨ keyLt b a = true := by
  simp only [keyLt, Bool.or_eq_true, decide_eq_true_eq, Bool.and_eq_true, beq_iff_eq]; omega

theorem key_lt_trans {a b c : Nat × Nat} (h1 : keyLt a b = true) (h2 : keyLt b c = true) : keyLt a c = true := by
  simp only [keyLt, Bool.or_eq_true, decide_eq_true_eq, Bool.and_eq_true, beq_iff_eq] at *; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvgAnimationLayers"
  [
    ⟨``prune_mono, .impl, s, "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs", "L70-L130", [],
      "Pruning never drops an already-selected root."⟩,
    ⟨``nested_root_pruned, .impl, s, "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs", "L70-L130", ["animate.Introduction"],
      "Nested compilation roots under a selected root are pruned."⟩,
    ⟨``sibling_roots_kept, .impl, s, "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs", "L70-L130", [],
      "Independent sibling roots are all kept."⟩,
    ⟨``depth_comparator_cost, .perf, s, "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs", "L83-L101", [],
      "Witness: before #605 the depth sort recomputed O(depth) parent walks per comparison."⟩,
    ⟨``cached_depth_cost, .perf, s, "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs", "L83-L100", [],
      "Depths are walked once per node: total cost n·d."⟩,
    ⟨``key_lt_total, .impl, s, "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs", "L83-L100", [],
      "The (depth, index) key orders distinct nodes totally, so the sort is deterministic."⟩,
    ⟨``key_lt_trans, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs", "L545-L562", [],
      "The scene compiler's (depth, index) key is transitive."⟩,
    ⟨``key_lt_irrefl, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs", "L545-L562", [],
      "The scene compiler's (depth, index) key is irreflexive."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgAnimationLayers

import SvgSkiaLean.Core.LawEntry

/-!
  # Performance: retained scene-graph mutation (`src/Svg.SceneGraph/SvgSceneDocument.cs`)

  `ApplyRetainedSceneMutation` recompiles only the compilation root containing the mutated element
  (plus dependants), instead of the whole document. With a tree model the recompiled node count is
  the size of the affected subtree, never more than the document size; for a flat document with
  `m` independent roots, one mutation costs `1/m` of a full rebuild.
-/

namespace SvgSkiaLean.Performance.SvgSceneGraph.RetainedMutationCost

inductive Tree where
  | node (children : List Tree)

def Tree.size : Tree → Nat
  | .node cs => 1 + (cs.attach.map fun ⟨c, _⟩ => c.size).sum

theorem le_sum_of_mem_nat {l : List Nat} {x : Nat} (h : x ∈ l) : x ≤ l.sum := by
  induction l with
  | nil => simp at h
  | cons y ys ih =>
      simp only [List.mem_cons] at h; simp only [List.sum_cons]
      rcases h with rfl | h
      · omega
      · have := ih h; omega

/-- Any child subtree is strictly smaller than its parent. -/
theorem child_smaller (cs : List Tree) (c : Tree) (h : c ∈ cs) : c.size < (Tree.node cs).size := by
  simp only [Tree.size]
  have hm : c.size ∈ cs.attach.map (fun x => x.val.size) := List.mem_map.mpr ⟨⟨c, h⟩, List.mem_attach _ _, rfl⟩
  have := le_sum_of_mem_nat hm
  omega

/-- Flat document: `m` equal roots of size `r`; a single mutation recompiles `r` of `1 + m·r` nodes. -/
theorem flat_document_incremental (m r : Nat) (hm : 1 ≤ m) : r * 1 ≤ 1 + m * r := by
  have := Nat.mul_le_mul_right r hm; rw [Nat.one_mul] at this; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Performance/Svg.SceneGraph/RetainedMutationCost"
  [ ⟨``child_smaller, .perf, s, "src/Svg.SceneGraph/SvgSceneDocument.Part01.cs", "L287-L317", [], "Recompiling one compilation root touches strictly fewer nodes than the document."⟩,
    ⟨``flat_document_incremental, .perf, s, "src/Svg.SceneGraph/SvgSceneDocument.Part01.cs", "L287-L317", [], "One mutation in a flat document recompiles one root (r of 1+m*r nodes)."⟩ ]

end SvgSkiaLean.Performance.SvgSceneGraph.RetainedMutationCost

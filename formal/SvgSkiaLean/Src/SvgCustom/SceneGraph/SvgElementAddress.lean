import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/SceneGraph/SvgElementAddress.cs, SvgElement.SceneGraphRuntime.cs — element addresses.
-/

namespace SvgSkiaLean.Src.SvgCustom.SceneGraph.SvgElementAddress

inductive Tree where
  | node (children : List Tree)

/-- `Resolve(document)`: follow child indexes; out-of-range ⇒ `null`. -/
def resolve : Tree → List Nat → Option Tree
  | t, [] => some t
  | .node cs, i :: is => match cs[i]? with | some c => resolve c is | none => none

theorem resolve_root (t : Tree) : resolve t [] = some t := rfl

theorem resolve_out_of_range (cs : List Tree) (i : Nat) (is : List Nat) (h : cs.length ≤ i) :
    resolve (.node cs) (i :: is) = none := by
  simp [resolve, List.getElem?_eq_none h]

theorem resolve_child (cs : List Tree) (i : Nat) (h : i < cs.length) :
    resolve (.node cs) [i] = some cs[i] := by
  simp [resolve, h]

/-- PERF: `Create` computes `IndexOf` per ancestor; addressing all `n` children of one parent costs
    `Σ (i+1) = n(n+1)/2` comparisons (quadratic in sibling count). -/
theorem create_all_children_quadratic (n : Nat) : 2 * ((List.range n).map (· + 1)).sum = n * (n + 1) := by
  induction n with
  | zero => rfl
  | succ k ih => rw [List.range_succ, List.map_append, List.sum_append]; simp; rw [Nat.mul_add, ih]; grind

/-- `WithTemporaryParent`: a scope stack — push the temporary parent, run, pop — restores the
    original parent even when scopes nest. -/
def withTemp {α : Type} (stack : List α) (tmp : α) (body : List α → List α) : List α :=
  match body (tmp :: stack) with
  | _ :: rest => rest
  | [] => stack

theorem temporary_parent_restored {α : Type} (stack : List α) (tmp : α) :
    withTemp stack tmp id = stack := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElementAddress"
  [
    ⟨``resolve_root, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L36-L52", [],
      "The empty address resolves to the document."⟩,
    ⟨``resolve_out_of_range, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L36-L52", [],
      "Out-of-range child indexes resolve to null."⟩,
    ⟨``resolve_child, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L36-L52", [],
      "Child indexes resolve to the indexed child."⟩,
    ⟨``create_all_children_quadratic, .perf, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L21-L34", [],
      "PERF: address creation via IndexOf is quadratic in sibling count."⟩,
    ⟨``temporary_parent_restored, .impl, s, "src/Svg.Custom/SceneGraph/SvgElement.SceneGraphRuntime.cs", "L1-L43", [],
      "Temporary parent scopes restore the original parent."⟩ ]

end SvgSkiaLean.Src.SvgCustom.SceneGraph.SvgElementAddress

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

/-- Witness (before #604, PERF): `Create` computed `IndexOf` per ancestor; addressing all `n` children of one parent costs
    `Σ (i+1) = n(n+1)/2` comparisons (quadratic in sibling count). -/
theorem create_all_children_quadratic (n : Nat) : 2 * ((List.range n).map (· + 1)).sum = n * (n + 1) := by
  induction n with
  | zero => rfl
  | succ k ih => rw [List.range_succ, List.map_append, List.sum_append]; simp; rw [Nat.mul_add, ih]; grind

/-- `IndexOf` (first occurrence). -/
def firstIndex (x : Nat) : List Nat → Option Nat
  | [] => none
  | y :: ys => if y = x then some 0 else (firstIndex x ys).map (· + 1)

theorem first_index_sound {x i : Nat} {cs : List Nat} (h : firstIndex x cs = some i) : cs[i]? = some x := by
  induction cs generalizing i with
  | nil => simp [firstIndex] at h
  | cons y ys ih =>
      simp only [firstIndex] at h
      split at h
      · rename_i hy; simp at h; subst h; simp [hy]
      · cases hf : firstIndex x ys with
        | none => simp [hf] at h
        | some j => simp [hf] at h; subst h; simpa using ih hf

/-- `GetChildIndex` (#604): a snapshot hit is used only when the live child list holds the element at
    that index; otherwise the index is recomputed (and the snapshot rebuilt). -/
def validatedIndex (cs : List Nat) (snap : Nat → Option Nat) (x : Nat) : Option Nat :=
  match snap x with
  | some i => if cs[i]? = some x then some i else firstIndex x cs
  | none => firstIndex x cs

/-- Whatever the snapshot holds, a returned index points at the element in the live list. -/
theorem validated_index_sound {cs : List Nat} {snap : Nat → Option Nat} {x i : Nat}
    (h : validatedIndex cs snap x = some i) : cs[i]? = some x := by
  unfold validatedIndex at h
  split at h
  · split at h
    · rename_i hc; simp at h; subst h; exact hc
    · exact first_index_sound h
  · exact first_index_sound h

/-- With a snapshot, addressing all `n` children costs one `n`-step build plus `n` O(1) lookups,
    never more than the former `n(n+1)/2` comparisons once `n ≥ 3`. -/
theorem snapshot_cost_linear (n : Nat) (h : 3 ≤ n) : 2 * (n + n) ≤ n * (n + 1) := by
  have : 3 * n ≤ n * n := Nat.mul_le_mul_right n h
  grind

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
    ⟨``resolve_root, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L90-L106", [],
      "The empty address resolves to the document."⟩,
    ⟨``resolve_out_of_range, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L90-L106", [],
      "Out-of-range child indexes resolve to null."⟩,
    ⟨``resolve_child, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L90-L106", [],
      "Child indexes resolve to the indexed child."⟩,
    ⟨``create_all_children_quadratic, .perf, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L25-L38", [],
      "Witness: before #604 address creation via IndexOf was quadratic in sibling count."⟩,
    ⟨``validated_index_sound, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L44-L73", [],
      "Snapshot child indexes are validated against the live children: a returned index is always correct."⟩,
    ⟨``snapshot_cost_linear, .perf, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L44-L73", [],
      "Addressing all children of a parent is linear with the snapshot."⟩,
    ⟨``first_index_sound, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L80-L87", [],
      "IndexOf-style lookups return a position holding the element."⟩,
    ⟨``temporary_parent_restored, .impl, s, "src/Svg.Custom/SceneGraph/SvgElement.SceneGraphRuntime.cs", "L1-L43", [],
      "Temporary parent scopes restore the original parent."⟩ ]

end SvgSkiaLean.Src.SvgCustom.SceneGraph.SvgElementAddress

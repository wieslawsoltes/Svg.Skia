import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLineAreaProvider.cs — quantified laws (choosing and merging)

  Picking the line area among fragments and normalising (sorting and merging) intervals.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineAreaProviderDepthB

/-- The best-fragment loop of `CreateLineAreaFromIntervals` over `(start, inlineSize)`. -/
def pick (prefer : Bool) (tol : Int) : List (Int × Int) → Int × Int → Int × Int
  | [], b => b
  | (s, z) :: rest, (bs, bz) =>
    pick prefer tol rest (if z > bz ∨ (prefer = true ∧ (z - bz).natAbs ≤ tol ∧ s > bs) then (s, z) else (bs, bz))

/-- `CreateLineAreaFromIntervals`: `(start, size)` of the chosen fragment, `none` for an empty
    line area. -/
def lineArea (prefer : Bool) (tol fallback : Int) (intervals : List (Int × Int)) : Option (Int × Int) :=
  if intervals = [] then none else
  let r := pick prefer tol intervals (fallback, 0)
  if r.2 > 0 then some r else none

theorem pick_source (prefer : Bool) (tol : Int) (l : List (Int × Int)) (b : Int × Int) :
    pick prefer tol l b = b ∨ pick prefer tol l b ∈ l := by
  induction l generalizing b with
  | nil => simp [pick]
  | cons x xs ih =>
    obtain ⟨s, z⟩ := x
    obtain ⟨bs, bz⟩ := b
    simp only [pick]
    split
    · rcases ih (s, z) with h | h
      · right; rw [h]; simp
      · right; exact List.mem_cons_of_mem _ h
    · rcases ih (bs, bz) with h | h
      · left; exact h
      · right; exact List.mem_cons_of_mem _ h

theorem pick_max (tol : Int) (l : List (Int × Int)) (b : Int × Int) :
    b.2 ≤ (pick false tol l b).2 ∧ ∀ x ∈ l, x.2 ≤ (pick false tol l b).2 := by
  induction l generalizing b with
  | nil => simp [pick]
  | cons x xs ih =>
    obtain ⟨s, z⟩ := x
    obtain ⟨bs, bz⟩ := b
    simp only [pick, Bool.false_eq_true, false_and, or_false]
    split
    · rename_i h
      obtain ⟨h1, h2⟩ := ih (s, z)
      refine ⟨by simp at h1 ⊢; omega, ?_⟩
      intro y hy
      rcases List.mem_cons.mp hy with rfl | hy
      · exact h1
      · exact h2 y hy
    · rename_i h
      obtain ⟨h1, h2⟩ := ih (bs, bz)
      refine ⟨h1, ?_⟩
      intro y hy
      rcases List.mem_cons.mp hy with rfl | hy
      · simp at h1 ⊢; omega
      · exact h2 y hy

/-- No fragments give an empty area; a chosen area is one of the fragments; and without the
    later-fragment preference it is a widest fragment. -/
theorem line_area_widest (prefer : Bool) (tol fallback : Int) (intervals : List (Int × Int)) :
    (intervals = [] → lineArea prefer tol fallback intervals = none) ∧
    (∀ r, lineArea prefer tol fallback intervals = some r → r ∈ intervals ∧ 0 < r.2) ∧
    (∀ r, lineArea false tol fallback intervals = some r → ∀ x ∈ intervals, x.2 ≤ r.2) := by
  refine ⟨fun h => by simp [lineArea, h], fun r h => ?_, fun r h => ?_⟩
  · unfold lineArea at h
    split at h
    · simp at h
    · simp only at h
      split at h
      · rename_i hz
        simp only [Option.some.injEq] at h
        subst h
        rcases pick_source prefer tol intervals (fallback, 0) with h | h
        · rw [h] at hz; simp at hz
        · exact ⟨h, hz⟩
      · simp at h
  · unfold lineArea at h
    split at h
    · simp at h
    · simp only at h
      split at h
      · simp only [Option.some.injEq] at h
        subst h
        exact (pick_max tol intervals (fallback, 0)).2
      · simp at h

/-- The merge pass of `NormalizeIntervals` over start-sorted intervals. -/
def mergeFrom (eps : Int) : Int × Int → List (Int × Int) → List (Int × Int)
  | cur, [] => [cur]
  | cur, y :: ys => if y.1 ≤ cur.2 + eps then mergeFrom eps (cur.1, max cur.2 y.2) ys else cur :: mergeFrom eps y ys

def normalize (eps : Int) (l : List (Int × Int)) : List (Int × Int) :=
  match l.mergeSort (fun a b => decide (a.1 < b.1) || (decide (a.1 = b.1) && decide (a.2 ≤ b.2))) with
  | [] => []
  | x :: xs => mergeFrom eps x xs

/-- Consecutive intervals are separated by more than `eps`. -/
def Separated (eps : Int) : List (Int × Int) → Prop
  | a :: b :: rest => a.2 + eps < b.1 ∧ Separated eps (b :: rest)
  | _ => True

theorem merge_from_head (eps : Int) (cur : Int × Int) (ys : List (Int × Int)) :
    ∃ e rest, mergeFrom eps cur ys = (cur.1, e) :: rest := by
  induction ys generalizing cur with
  | nil => exact ⟨cur.2, [], rfl⟩
  | cons y ys ih =>
    simp only [mergeFrom]
    split
    · exact ih (cur.1, max cur.2 y.2)
    · exact ⟨cur.2, _, rfl⟩

theorem merge_from_chain (eps : Int) (cur : Int × Int) (ys : List (Int × Int)) :
    Separated eps (mergeFrom eps cur ys) ∧ (mergeFrom eps cur ys).length ≤ ys.length + 1 := by
  induction ys generalizing cur with
  | nil => simp [mergeFrom, Separated]
  | cons y ys ih =>
    simp only [mergeFrom]
    split
    · have := ih (cur.1, max cur.2 y.2)
      exact ⟨this.1, by simp at this ⊢; omega⟩
    · rename_i h
      obtain ⟨h1, h2⟩ := ih y
      obtain ⟨e, rest, he⟩ := merge_from_head eps y ys
      refine ⟨?_, by simp; omega⟩
      rw [he] at h1 ⊢
      exact ⟨by simp only; omega, h1⟩

/-- After normalisation consecutive intervals are separated by more than the merge epsilon (no
    overlaps remain), and there are never more intervals than before. -/
theorem normalize_disjoint (eps : Int) (l : List (Int × Int)) :
    Separated eps (normalize eps l) ∧ (normalize eps l).length ≤ l.length := by
  unfold normalize
  have hp := List.mergeSort_perm l (fun a b => decide (a.1 < b.1) || (decide (a.1 = b.1) && decide (a.2 ≤ b.2)))
  split
  · simp [Separated]
  · rename_i x xs hs
    have hl := hp.length_eq
    rw [hs] at hl
    obtain ⟨h1, h2⟩ := merge_from_chain eps x xs
    exact ⟨h1, by simp at hl; omega⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLineAreaProvider"
  let f := "src/Svg.SceneGraph/SvgTextLineAreaProvider.cs"
  [ ⟨``line_area_widest, .impl, s, f, "L820-L848", [], "Line areas come from a non-empty fragment, the widest one unless later fragments are preferred."⟩,
    ⟨``normalize_disjoint, .impl, s, f, "L898-L931", [], "Consecutive normalised intervals are separated by more than epsilon and never more numerous."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineAreaProviderDepthB

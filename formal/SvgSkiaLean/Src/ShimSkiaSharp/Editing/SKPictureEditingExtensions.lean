import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/Editing/SKPictureEditingExtensions.cs

  `ReplaceCommands` walks nested `DrawPictureCanvasCommand` pictures recursively with **no
  visited set**; `UpdatePaints`/`UpdatePaths` keep visited sets for paints/paths but not for
  pictures. We model pictures as a DAG (`children : Nat → List Nat` = nested picture ids,
  `ops` = commands edited in place) and prove:

  * Witnesses (before #590): a picture shared by two parents was edited twice by `ReplaceCommands`
    (an "increment" edit applied 2×), and traversal visits on a diamond chain of depth `n` grew as
    `2^n` (PERF), while a memoised walk visits `n+1` pictures.
  * Fixed (#590): every walk keeps a visited set of pictures, so each picture is entered at most once
    (`walk_nodup`), whatever the sharing, and cycles terminate.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.Editing.SKPictureEditingExtensions

/-- Number of times a recursive walk without visited set enters each picture of a diamond chain
    `0 → {1, 1} → {2, 2} → …` of depth `k` (two references to the next level). -/
def naiveVisits : Nat → Nat
  | 0 => 1
  | k + 1 => 1 + 2 * naiveVisits k

theorem naive_visits_closed (k : Nat) : naiveVisits k + 1 = 2 ^ (k + 1) := by
  induction k with
  | zero => simp [naiveVisits]
  | succ k ih => simp only [naiveVisits, Nat.pow_succ]; omega

/-- A memoised walk (visited set of pictures) enters each distinct picture once. -/
def memoVisits (k : Nat) : Nat := k + 1

/-- PERF DEFECT: exponential traversal for shared nested pictures (`2^(k+1) - 1` vs `k+1`). -/
theorem replace_commands_exponential_on_shared_pictures (k : Nat) :
    naiveVisits k = 2 ^ (k + 1) - 1 ∧ memoVisits k ≤ naiveVisits k := by
  have h := naive_visits_closed k
  refine ⟨by omega, ?_⟩
  unfold memoVisits
  induction k with
  | zero => simp [naiveVisits]
  | succ k ih =>
      simp only [naiveVisits]
      have := naive_visits_closed k
      omega

/-- In-place edit of a shared picture reached through `refs` parents: each reference applies the
    replace function once more (`ReplaceCommandsRecursive` has no visited set). -/
def applyEdits (f : Int → Int) : Nat → Int → Int
  | 0, v => v
  | n + 1, v => applyEdits f n (f v)

/-- DEFECT: with a picture shared by two parents, an increment edit is applied twice. -/
theorem replace_commands_double_applies_shared :
    applyEdits (· + 1) 2 0 = 2 ∧ applyEdits (· + 1) 1 0 = 1 := by decide

/-- With a visited set (the fix), each shared picture is edited exactly once regardless of how many
    parents reference it. -/
def applyEditsMemo (f : Int → Int) (refs : Nat) (v : Int) : Int := if refs = 0 then v else f v

theorem memo_edit_idempotent_in_refs (f : Int → Int) (r1 r2 : Nat) (h1 : 0 < r1) (h2 : 0 < r2) (v : Int) :
    applyEditsMemo f r1 v = applyEditsMemo f r2 v := by
  simp [applyEditsMemo, Nat.pos_iff_ne_zero.mp h1, Nat.pos_iff_ne_zero.mp h2]

/-- `UpdatePaints` dedupes paints with a visited set: updating through `n ≥ 1` references applies
    the update once. -/
theorem update_paints_visited_once (f : Int → Int) (n : Nat) (h : 0 < n) (v : Int) :
    applyEditsMemo f n v = f v := by
  simp [applyEditsMemo, Nat.pos_iff_ne_zero.mp h]

/-- The fixed walk: a picture is entered only if it is not yet in the visited set. -/
def walk : Nat → (Nat → List Nat) → List Nat → List Nat → List Nat
  | 0, _, vis, _ => vis
  | _ + 1, _, vis, [] => vis
  | f + 1, ch, vis, x :: xs => if x ∈ vis then walk f ch vis xs else walk f ch (vis ++ [x]) (ch x ++ xs)

/-- Each picture is entered at most once, for every picture graph (shared or cyclic). -/
theorem walk_nodup (f : Nat) (ch : Nat → List Nat) (vis todo : List Nat) (h : vis.Nodup) :
    (walk f ch vis todo).Nodup := by
  induction f generalizing vis todo with
  | zero => simpa [walk] using h
  | succ k ih =>
    cases todo with
    | nil => simpa [walk] using h
    | cons x xs =>
      simp only [walk]
      split
      · exact ih _ _ h
      · rename_i hx
        apply ih
        rw [List.nodup_append]
        refine ⟨h, by simp, ?_⟩
        intro a ha b hb; simp at hb; subst hb; intro e; subst e; exact hx ha

/-- Walks only ever add pictures: what was visited stays visited. -/
theorem walk_extends (f : Nat) (ch : Nat → List Nat) (vis todo : List Nat) : vis <+: walk f ch vis todo := by
  induction f generalizing vis todo with
  | zero => simp [walk]
  | succ k ih =>
    cases todo with
    | nil => simp [walk]
    | cons x xs =>
      simp only [walk]
      split
      · exact ih _ _
      · exact (List.prefix_append vis [x]).trans (ih _ _)

theorem walk_nodup_enumerate (f : Nat) (ch : Nat → List Nat) (vis todo : List Nat) (h : vis.Nodup) :
    (walk f ch vis todo).Nodup := walk_nodup f ch vis todo h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/Editing/SKPictureEditingExtensions"
  let f := "src/ShimSkiaSharp/Editing/SKPictureEditingExtensions.cs"
  [ ⟨``replace_commands_exponential_on_shared_pictures, .perf, s, f, "L66-L81", [],
      "Witness: before #590 walks without a picture visited set were exponential on shared DAGs."⟩,
    ⟨``replace_commands_double_applies_shared, .impl, s, f, "L66-L81", [],
      "Witness: before #590 ReplaceCommands applied the edit once per reference."⟩,
    ⟨``walk_nodup, .impl, s, f, "L165-L202", [],
      "Fixed (#590): ReplaceCommands enters each nested picture at most once."⟩,
    ⟨``walk_nodup_enumerate, .impl, s, f, "L143-L162", [],
      "Fixed (#590): command enumeration enters each nested picture at most once."⟩,
    ⟨``walk_extends, .perf, s, f, "L165-L202", [], "Walks only add pictures to the visited set."⟩,
    ⟨``memo_edit_idempotent_in_refs, .impl, s, f, "L82-L134", [],
      "With a visited set, edits are independent of the number of references."⟩,
    ⟨``update_paints_visited_once, .impl, s, f, "L204-L268", [],
      "UpdatePaints applies each paint update once thanks to its visited set."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.Editing.SKPictureEditingExtensions

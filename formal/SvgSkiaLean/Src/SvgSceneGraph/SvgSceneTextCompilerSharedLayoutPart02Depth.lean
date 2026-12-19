import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part02.cs — quantified laws

  Mapping a line's logical runs to the shared engine's visual order.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSharedLayoutPart02Depth

/-- The position dictionary loop: adding a source index that is already present fails. -/
def buildPositions : List Nat → Nat → List (Nat × Nat) → Option (List (Nat × Nat))
  | [], _, m => some m
  | s :: rest, i, m => if m.any (·.1 == s) then none else buildPositions rest (i + 1) (m ++ [(s, i)])

theorem build_positions_nodup (l : List Nat) (i : Nat) (m : List (Nat × Nat)) (hm : (m.map (·.1)).Nodup) :
    (buildPositions l i m).isSome = true ↔ (m.map (·.1) ++ l).Nodup := by
  induction l generalizing i m with
  | nil => simpa [buildPositions] using hm
  | cons s rest ih =>
    simp only [buildPositions]
    split
    · rename_i h
      simp only [List.any_eq_true, beq_iff_eq] at h
      obtain ⟨p, hp, hs⟩ := h
      simp only [Option.isSome_none, Bool.false_eq_true, false_iff]
      intro hn
      have := List.nodup_append.mp hn
      exact this.2.2 _ (List.mem_map.mpr ⟨p, hp, rfl⟩) s (by simp) hs
    · rename_i h
      simp only [List.any_eq_true, beq_iff_eq, not_exists, not_and] at h
      have hm' : ((m ++ [(s, i)]).map (·.1)).Nodup := by
        rw [List.map_append]
        refine List.nodup_append.mpr ⟨hm, by simp, ?_⟩
        intro a ha b hb
        simp only [List.map_cons, List.map_nil, List.mem_singleton] at hb
        subst hb
        obtain ⟨p, hp, rfl⟩ := List.mem_map.mp ha
        exact h p hp
      rw [ih _ _ hm']
      simp only [List.map_append, List.map_cons, List.map_nil, List.append_assoc, List.singleton_append]

/-- `TryCreateSharedVisualLineOrder`: per-visual-run step advances (`step` gives the unclamped
    advance of a source index), or `none` when the visual order cannot be used. -/
def visualLineOrder (logical visual : List Nat) (step : Nat → Int) : Option (List Int) :=
  if logical.length ≤ 1 then none
  else if visual.length ≠ logical.length ∨ visual = logical then none
  else match buildPositions logical 0 [] with
    | none => none
    | some _ => if visual.all (· ∈ logical) then some (visual.map (fun s => max 0 (step s))) else none

/-- A visual order is produced only for at least two runs with distinct source indexes, when the
    engine actually reordered them and every visual run maps back to a logical one; every step
    advance is non-negative and there is one per run. -/
theorem visual_line_order_valid (logical visual : List Nat) (step : Nat → Int) (steps : List Int)
    (h : visualLineOrder logical visual step = some steps) :
    2 ≤ logical.length ∧ logical.Nodup ∧ visual ≠ logical ∧ (∀ s ∈ visual, s ∈ logical) ∧
    steps.length = logical.length ∧ ∀ x ∈ steps, 0 ≤ x := by
  unfold visualLineOrder at h
  split at h
  · simp at h
  · split at h
    · simp at h
    · rename_i h1 h2
      simp only [not_or] at h2
      split at h
      · simp at h
      · rename_i m hm
        have hnd : logical.Nodup := by
          have := (build_positions_nodup logical 0 [] (by simp)).mp (by simp [hm])
          simpa using this
        split at h
        · rename_i hall
          simp only [Option.some.injEq] at h
          subst h
          simp only [List.all_eq_true, decide_eq_true_eq] at hall
          refine ⟨by omega, hnd, h2.2, hall, by simp; omega, ?_⟩
          intro x hx
          simp only [List.mem_map] at hx
          obtain ⟨s, _, rfl⟩ := hx
          omega
        · simp at h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part02"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.Part02.cs"
  [ ⟨``visual_line_order_valid, .impl, s, f, "L15-L101", [], "Shared visual line orders need distinct, reordered source runs and give non-negative steps."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSharedLayoutPart02Depth

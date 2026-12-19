import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Implnote.PathElementImplementationNotes

/-!
  # SVG 1.1 §F.5 path data error handling, quantified

  For every command list: rendering is compositional over correct commands, stops at the
  first erroneous command (whatever follows it), still draws the complete segments of that
  command (the last correctly defined segment), and draws nothing for unrecognised content.
-/

namespace SvgSkiaLean.Spec.Implnote.PathElementImplementationNotesPart2
open SvgSkiaLean.Spec.Implnote.PathElementImplementationNotes

abbrev Cmd := Char × List Rat

private theorem groups_flag (n : Nat) :
    ∀ (fuel : Nat) (args : List Rat), args.length ≤ fuel * n →
      (groups n fuel args).2 = (args.length % n != 0) := by
  intro fuel
  induction fuel with
  | zero =>
    intro args h
    have : args = [] := List.eq_nil_of_length_eq_zero (by simpa using h)
    subst this; simp [groups]
  | succ f ih =>
    intro args h
    unfold groups
    by_cases he : args.isEmpty = true
    · have : args = [] := List.isEmpty_iff.mp he
      subst this; simp
    · simp only [he, Bool.false_eq_true, ite_false]
      have hl : 0 < args.length := by
        cases args with
        | nil => simp at he
        | cons => simp
      by_cases hs : args.length < n
      · have hm : args.length % n = args.length := Nat.mod_eq_of_lt hs
        simp only [hs, ite_true]
        rw [hm]; simpa using List.ne_nil_of_length_pos hl
      · simp only [hs, ite_false]
        rw [ih _ (by simp; rw [Nat.succ_mul] at h; omega), List.length_drop,
          ← Nat.mod_eq_sub_mod (by omega)]

private theorem groups_count (n : Nat) (hn : 0 < n) :
    ∀ (fuel : Nat) (args : List Rat), args.length ≤ fuel * n →
      (groups n fuel args).1.length = args.length / n ∧ ∀ g ∈ (groups n fuel args).1, g.length = n := by
  intro fuel
  induction fuel with
  | zero =>
    intro args h
    have : args = [] := List.eq_nil_of_length_eq_zero (by simpa using h)
    subst this; simp [groups]
  | succ f ih =>
    intro args h
    unfold groups
    by_cases he : args.isEmpty = true
    · have : args = [] := List.isEmpty_iff.mp he
      subst this; simp
    · simp only [he, Bool.false_eq_true, ite_false]
      by_cases hs : args.length < n
      · simp [hs, Nat.div_eq_of_lt hs]
      · simp only [hs, ite_false, List.length_cons, List.mem_cons]
        have ⟨h1, h2⟩ := ih (args.drop n) (by simp; rw [Nat.succ_mul] at h; omega)
        refine ⟨?_, ?_⟩
        · rw [h1, List.length_drop]; exact (Nat.div_eq_sub_div hn (by omega)).symm
        · rintro g (rfl | hg)
          · simp; omega
          · exact h2 g hg

private theorem fuel_ok (n : Nat) (hn : 0 < n) (args : List Rat) : args.length ≤ args.length * n :=
  Nat.le_mul_of_pos_right _ hn

/-- After a correct command, rendering continues with the rest of the path data. -/
theorem render_cons_valid (cmd : Cmd) (rest : List Cmd) (h : cmdValid cmd = true) :
    render (cmd :: rest) = render [cmd] ++ render rest := by
  obtain ⟨c, args⟩ := cmd
  unfold cmdValid at h
  cases ha : arity c with
  | none => simp [ha] at h
  | some n =>
    cases n with
    | zero =>
      simp only [ha] at h
      simp [render, ha, h]
    | succ m =>
      simp only [ha] at h
      have hn : 0 < m + 1 := by omega
      have hf := groups_flag (m + 1) args.length args (fuel_ok _ hn args)
      have hne : args ≠ [] := by intro e; subst e; simp at h
      have hc := (groups_count (m + 1) hn args.length args (fuel_ok _ hn args)).1
      have hmod : args.length % (m + 1) = 0 := by
        simp only [Bool.and_eq_true, beq_iff_eq] at h; exact h.2
      have hpos : 0 < args.length / (m + 1) := by
        have : 0 < args.length := List.length_pos_iff.mpr hne
        apply Nat.div_pos _ hn
        have := Nat.div_add_mod args.length (m + 1); rw [hmod] at this
        cases hq : args.length / (m + 1) with
        | zero => rw [hq] at this; omega
        | succ q => rw [hq] at this; rw [← this]; exact Nat.le_mul_of_pos_right _ (by omega)
      have hg : (groups (m + 1) args.length args).1.isEmpty = false := by
        cases hgs : (groups (m + 1) args.length args).1 with
        | nil => rw [hgs] at hc; simp at hc; omega
        | cons => rfl
      simp [render, ha, hf, hmod, hg]

/-- An erroneous command ends rendering: nothing after it is ever drawn. -/
theorem render_cons_invalid (cmd : Cmd) (rest : List Cmd) (h : cmdValid cmd = false) :
    render (cmd :: rest) = render [cmd] := by
  obtain ⟨c, args⟩ := cmd
  unfold cmdValid at h
  cases ha : arity c with
  | none => simp [render, ha]
  | some n =>
    cases n with
    | zero =>
      simp only [ha] at h
      simp [render, ha, h]
    | succ m =>
      simp only [ha] at h
      have hn : 0 < m + 1 := by omega
      have hf := groups_flag (m + 1) args.length args (fuel_ok _ hn args)
      by_cases he : args = []
      · subst he; simp [render, ha, groups]
      · have hmod : args.length % (m + 1) ≠ 0 := by
          intro e; simp [e] at h; exact he h
        have : (groups (m + 1) args.length args).2 = true := by rw [hf]; simpa using hmod
        simp [render, ha, this]

theorem render_append_valid (pre rest : List Cmd) (hpre : ∀ c ∈ pre, cmdValid c = true) :
    render (pre ++ rest) = render pre ++ render rest := by
  induction pre with
  | nil => rfl
  | cons c cs ih =>
    have hc := hpre c (by simp)
    rw [List.cons_append, render_cons_valid _ _ hc, ih (fun x hx => hpre x (by simp [hx])),
      render_cons_valid c cs hc, List.append_assoc]

/-- §F.5 general rule: render up to (not including anything after) the command containing the
  first error, whatever follows it. -/
theorem render_up_to_first_error (pre : List Cmd) (bad : Cmd) (rest : List Cmd)
    (hpre : ∀ c ∈ pre, cmdValid c = true) (hbad : cmdValid bad = false) :
    render (pre ++ bad :: rest) = render pre ++ render [bad] := by
  rw [render_append_valid _ _ hpre, render_cons_invalid _ _ hbad]

/-- The erroneous command still draws its complete segments (e.g. `L 20 20` of `L 20 20 30`):
  exactly `⌊#args / arity⌋` segments of `arity` numbers each. -/
theorem render_erroneous_command_segments (c : Char) (m : Nat) (args : List Rat)
    (ha : arity c = some (m + 1)) :
    (render [(c, args)]).length = args.length / (m + 1) ∧
    ∀ s ∈ render [(c, args)], s.1 = c ∧ s.2.length = m + 1 := by
  have hn : 0 < m + 1 := by omega
  have ⟨h1, h2⟩ := groups_count (m + 1) hn args.length args (fuel_ok _ hn args)
  simp only [render, ha, ite_self, List.append_nil, List.length_map, h1, List.mem_map]
  refine ⟨trivial, ?_⟩
  rintro s ⟨g, hg, rfl⟩
  exact ⟨rfl, h2 g hg⟩

/-- Unrecognised content is an error: nothing from it or after it is rendered. -/
theorem render_unrecognised_stops (pre : List Cmd) (c : Char) (args : List Rat) (rest : List Cmd)
    (hpre : ∀ x ∈ pre, cmdValid x = true) (hc : arity c = none) :
    cmdValid (c, args) = false ∧ render (pre ++ (c, args) :: rest) = render pre := by
  have hv : cmdValid (c, args) = false := by simp [cmdValid, hc]
  refine ⟨hv, ?_⟩
  rw [render_up_to_first_error _ _ _ hpre hv]
  simp [render, hc]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Implnote"
  let a := "spec:implnote.html#PathElementImplementationNotes"
  [ ⟨``render_up_to_first_error, .spec, s, a, "-", ["implnote.PathElementImplementationNotes#2"],
      "For all path data: render up to the command containing the first error, nothing after it."⟩,
    ⟨``render_append_valid, .spec, s, a, "-", ["implnote.PathElementImplementationNotes#2"],
      "Correct commands render compositionally."⟩,
    ⟨``render_erroneous_command_segments, .spec, s, a, "-",
      ["implnote.PathElementImplementationNotes#3"],
      "An erroneous command still draws its complete segments (the last correct segment)."⟩,
    ⟨``render_unrecognised_stops, .spec, s, a, "-", ["implnote.PathElementImplementationNotes#7"],
      "Unrecognised path data content is an error; nothing from it onwards is rendered."⟩ ]

end SvgSkiaLean.Spec.Implnote.PathElementImplementationNotesPart2

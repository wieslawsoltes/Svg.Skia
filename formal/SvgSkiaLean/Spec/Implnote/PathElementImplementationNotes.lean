import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §F.5 `path` element implementation notes: error handling in path data

  Path data is rendered up to (not including) the command containing the first error, but
  including the last correctly defined segment of a compound command: `M 10,10 L 20,20,30`
  draws the line to (20,20) only. Unrecognised content is an error and stops rendering there.
  Commands are modelled with their (already tokenised) numeric arguments; `arity` is the number
  of numbers per segment.
-/

namespace SvgSkiaLean.Spec.Implnote.PathElementImplementationNotes

def arity : Char → Option Nat
  | 'M' | 'm' | 'L' | 'l' | 'T' | 't' => some 2
  | 'H' | 'h' | 'V' | 'v' => some 1
  | 'C' | 'c' => some 6
  | 'S' | 's' | 'Q' | 'q' => some 4
  | 'A' | 'a' => some 7
  | 'Z' | 'z' => some 0
  | _ => none

/-- Complete argument groups of size `n` and whether arguments were left over (an error). -/
def groups (n : Nat) : Nat → List Rat → List (List Rat) × Bool
  | 0, args => ([], !args.isEmpty)
  | fuel + 1, args =>
    if args.isEmpty then ([], false)
    else if args.length < n then ([], true)
    else
      let r := groups n fuel (args.drop n)
      (args.take n :: r.1, r.2)

/-- Segments rendered from a command list, stopping at the first error. -/
def render : List (Char × List Rat) → List (Char × List Rat)
  | [] => []
  | (c, args) :: rest =>
    match arity c with
    | none => []
    | some 0 => if args.isEmpty then (c, []) :: render rest else [(c, [])]
    | some n =>
      let r := groups n args.length args
      r.1.map (fun g => (c, g)) ++ (if r.2 || r.1.isEmpty then [] else render rest)

theorem render_until_first_error :
    render [('M', [10, 10]), ('L', [20, 20, 30])] = [('M', [10, 10]), ('L', [20, 20])] ∧
    render [('M', [10, 10]), ('L', [20, 20]), ('X', []), ('L', [50, 50])] =
      [('M', [10, 10]), ('L', [20, 20])] ∧
    render [('M', [10, 10]), ('L', [20, 20, 30, 30]), ('Z', [])] =
      [('M', [10, 10]), ('L', [20, 20]), ('L', [30, 30]), ('Z', [])] ∧
    render [('M', [10, 10]), ('L', []), ('L', [50, 50])] = [('M', [10, 10])] := by
  decide +kernel

/-- Rendering never emits a segment for an unrecognised command letter. -/
theorem render_recognised : ∀ (cmds : List (Char × List Rat)), ∀ x ∈ render cmds, (arity x.1).isSome
  | [] => by simp [render]
  | (c, args) :: rest => by
    intro x hx
    have ih := render_recognised rest
    cases hc : arity c with
    | none => simp [render, hc] at hx
    | some n =>
      cases n with
      | zero =>
        simp only [render, hc] at hx
        split at hx
        · rcases List.mem_cons.mp hx with rfl | hx
          · simp [hc]
          · exact ih x hx
        · simp at hx; subst hx; simp [hc]
      | succ m =>
        simp only [render, hc, List.mem_append, List.mem_map] at hx
        rcases hx with ⟨g, -, rfl⟩ | hx
        · simp [hc]
        · split at hx
          · simp at hx
          · exact ih x hx

/-- Per-command validity (recognised letter, complete argument groups). -/
def cmdValid (cmd : Char × List Rat) : Bool :=
  match arity cmd.1 with
  | none => false
  | some 0 => cmd.2.isEmpty
  | some n => !cmd.2.isEmpty && cmd.2.length % n == 0

/-- Every erroneous command, for reporting all errors to the user. -/
def allErrors (cmds : List (Char × List Rat)) : List Nat :=
  (List.range cmds.length).filter fun i => cmds[i]?.map cmdValid == some false

theorem all_errors_reported (cmds : List (Char × List Rat)) (i : Nat) :
    i ∈ allErrors cmds ↔ cmds[i]?.map cmdValid = some false := by
  simp only [allErrors, List.mem_filter, List.mem_range, beq_iff_eq]
  constructor
  · exact fun h => h.2
  · intro h
    refine ⟨?_, h⟩
    by_cases hl : i < cmds.length
    · exact hl
    · rw [List.getElem?_eq_none (by omega)] at h
      simp at h

theorem errors_example :
    allErrors [('M', [10, 10]), ('L', [20, 20, 30]), ('X', []), ('L', [1, 1])] = [1, 2] := by
  decide +kernel

/-- A radius parameter is valid only when positive; rendering stops at the first invalid one. -/
def radiusValid (r : Rat) : Bool := decide (0 < r)

def renderRadii (rs : List Rat) : List Rat := rs.takeWhile radiusValid

theorem non_positive_radius_error (r : Rat) (pre post : List Rat)
    (hpre : ∀ x ∈ pre, 0 < x) (hr : r ≤ 0) :
    radiusValid r = false ∧ renderRadii (pre ++ r :: post) = pre := by
  have hv : radiusValid r = false := by simp [radiusValid]; grind
  refine ⟨hv, ?_⟩
  unfold renderRadii
  rw [List.takeWhile_append_of_pos (by intro x hx; simpa [radiusValid] using hpre x hx)]
  simp [hv]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``render_until_first_error, .spec, "Spec/Implnote",
      "spec:implnote.html#PathElementImplementationNotes", "-",
      ["implnote.PathElementImplementationNotes#2", "implnote.PathElementImplementationNotes#3",
       "implnote.PathElementImplementationNotes#7"],
      "Path data renders up to the last correct segment before the first error."⟩,
    ⟨``render_recognised, .spec, "Spec/Implnote", "spec:implnote.html#PathElementImplementationNotes",
      "-", ["implnote.PathElementImplementationNotes#1"],
      "Path rendering only ever emits segments of recognised commands."⟩,
    ⟨``all_errors_reported, .spec, "Spec/Implnote", "spec:implnote.html#PathElementImplementationNotes",
      "-", ["implnote.PathElementImplementationNotes#4"],
      "The error report lists exactly the erroneous commands, all of them."⟩,
    ⟨``errors_example, .spec, "Spec/Implnote", "spec:implnote.html#PathElementImplementationNotes",
      "-", ["implnote.PathElementImplementationNotes#4"],
      "Errors after the first one are reported too."⟩,
    ⟨``non_positive_radius_error, .spec, "Spec/Implnote",
      "spec:implnote.html#PathElementImplementationNotes", "-",
      ["implnote.PathElementImplementationNotes#6"],
      "A non-positive radius is an error and rendering stops before it."⟩ ]

end SvgSkiaLean.Spec.Implnote.PathElementImplementationNotes

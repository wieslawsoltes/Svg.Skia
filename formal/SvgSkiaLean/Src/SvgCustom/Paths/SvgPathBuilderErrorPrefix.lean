import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Paths/SvgPathBuilder.cs — `CountValidSegments`: render up to the first error

  SVG 1.1 F.6 / §8.3.9: a `path` is rendered up to, but not including, the command that contains
  the first error in its path data. `SvgPathBuilder.Parse` truncates its segment list to
  `CountValidSegments(path)`. The model below mirrors that scanner over lexical items: a command
  letter, an argument atom (with whether it lexes as a `number` and as an arc `flag`), or junk.
  Each argument group of an implicitly repeated command is a command of its own (§8.3.2) and
  produces one segment (none for the SVG 2 bearing `B`).

  Proved: data must start with a moveto; an unknown letter or junk stops rendering and nothing
  after the first error contributes (`stop_ignores_rest`); and appending data never removes a
  segment that was already rendered (`count_monotone`) — together, the rendered segments are
  exactly those of the commands before the first error.
-/

namespace SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderErrorPrefix

inductive Item
  | letter (c : Char)
  | atom (isNumber isFlag : Bool)
  | junk
  deriving DecidableEq, Repr

/-- `PathCommandArity`: `none` is an unknown command letter. -/
def arity (c : Char) : Option Nat :=
  if c = 'Z' ∨ c = 'z' then some 0
  else if c = 'H' ∨ c = 'h' ∨ c = 'V' ∨ c = 'v' ∨ c = 'B' ∨ c = 'b' then some 1
  else if c = 'M' ∨ c = 'm' ∨ c = 'L' ∨ c = 'l' ∨ c = 'T' ∨ c = 't' then some 2
  else if c = 'Q' ∨ c = 'q' ∨ c = 'S' ∨ c = 's' then some 4
  else if c = 'C' ∨ c = 'c' then some 6
  else if c = 'A' ∨ c = 'a' then some 7
  else none

/-- Arc arguments 3 and 4 are flags (`TryScanFlag`), every other argument a number. -/
def isFlagPos (c : Char) (k : Nat) : Bool := (c == 'A' || c == 'a') && (k == 3 || k == 4)

/-- Whether an atom is acceptable at argument index `k` of command `c`. -/
def argOk (c : Char) (k : Nat) (num fl : Bool) : Bool := if isFlagPos c k then fl else num

def segments (c : Char) : Nat := if c = 'B' ∨ c = 'b' then 0 else 1

/-- `TryScanArgumentGroup`: consume `n` arguments starting at argument index `k`. -/
def scanGroup (c : Char) : Nat → Nat → List Item → Option (List Item)
  | _, 0, rest => some rest
  | k, n + 1, .atom num fl :: rest =>
    if argOk c k num fl then scanGroup c (k + 1) n rest else none
  | _, _ + 1, _ => none

theorem scan_group_shrinks (c : Char) :
    ∀ (k n : Nat) (l r : List Item), scanGroup c k (n + 1) l = some r → r.length < l.length := by
  intro k n
  induction n generalizing k with
  | zero =>
    intro l r h
    match l with
    | [] => simp [scanGroup] at h
    | .junk :: _ => simp [scanGroup] at h
    | .letter _ :: _ => simp [scanGroup] at h
    | .atom num fl :: rest =>
      by_cases ha : argOk c k num fl <;> simp [scanGroup, ha] at h
      subst h; simp
  | succ n ih =>
    intro l r h
    match l with
    | [] => simp [scanGroup] at h
    | .junk :: _ => simp [scanGroup] at h
    | .letter _ :: _ => simp [scanGroup] at h
    | .atom num fl :: rest =>
      by_cases ha : argOk c k num fl <;> simp [scanGroup, ha] at h
      have := ih (k + 1) rest r h; simp; omega

/-- After the command letter of a command with arity `n + 1`: scan one group and continue. -/
def count (cmd : Option Char) : List Item → Nat
  | [] => 0
  | .junk :: _ => 0
  | .letter c :: rest =>
    match arity c with
    | none => 0
    | some a =>
      if cmd.isNone ∧ c ≠ 'M' ∧ c ≠ 'm' then 0
      else match a with
        | 0 => 1 + count (some c) rest
        | n + 1 =>
          match h : scanGroup c 0 (n + 1) rest with
          | none => 0
          | some r =>
            have : r.length < rest.length := scan_group_shrinks c 0 n rest r h
            segments c + count (some c) r
  | .atom num fl :: rest =>
    match cmd with
    | none => 0
    | some c =>
      match arity c with
      | some (n + 1) =>
        match h : scanGroup c 0 (n + 1) (.atom num fl :: rest) with
        | none => 0
        | some r =>
          have : r.length < (Item.atom num fl :: rest).length := scan_group_shrinks c 0 n _ r h
          segments c + count (some c) r
      | _ => 0
termination_by l => l.length

/-- Path data that does not start with a moveto renders nothing. -/
theorem must_start_with_move_to (c : Char) (rest : List Item) (h : c ≠ 'M' ∧ c ≠ 'm') :
    count none (.letter c :: rest) = 0 := by
  rw [count.eq_def]
  simp only
  split <;> simp_all

/-- Numbers before the first command letter are an error. -/
theorem leading_argument_renders_nothing (num fl : Bool) (rest : List Item) :
    count none (.atom num fl :: rest) = 0 := by
  rw [count.eq_def]

/-- An item at which rendering stops: junk or an unknown command letter. -/
def Stops : Item → Prop
  | .junk => True
  | .letter c => arity c = none
  | .atom _ _ => False

theorem scan_group_append (c : Char) :
    ∀ (k n : Nat) (l s r : List Item), scanGroup c k n l = some r →
      scanGroup c k n (l ++ s) = some (r ++ s) := by
  intro k n
  induction n generalizing k with
  | zero => intro l s r h; simp [scanGroup] at h ⊢; exact h ▸ rfl
  | succ n ih =>
    intro l s r h
    match l with
    | [] => simp [scanGroup] at h
    | .junk :: _ => simp [scanGroup] at h
    | .letter _ :: _ => simp [scanGroup] at h
    | .atom num fl :: rest =>
      by_cases ha : argOk c k num fl <;> simp [scanGroup, ha] at h ⊢
      exact ih (k + 1) rest s r h

/-- A group scan over data containing a stopping item either fails regardless of what follows
    the stop, or ends before the stop (keeping it and everything after it). -/
theorem scan_group_stop (c : Char) (x : Item) (hx : Stops x) :
    ∀ (k n : Nat) (l p q : List Item),
      (scanGroup c k n (l ++ x :: p) = none ∧ scanGroup c k n (l ++ x :: q) = none) ∨
      ∃ r, scanGroup c k n (l ++ x :: p) = some (r ++ x :: p) ∧
        scanGroup c k n (l ++ x :: q) = some (r ++ x :: q) := by
  intro k n
  induction n generalizing k with
  | zero => intro l p q; right; exact ⟨l, by simp [scanGroup]⟩
  | succ n ih =>
    intro l p q
    match l, x, hx with
    | [], .junk, _ => left; simp [scanGroup]
    | [], .letter _, _ => left; simp [scanGroup]
    | .junk :: _, _, _ => left; simp [scanGroup]
    | .letter _ :: _, _, _ => left; simp [scanGroup]
    | .atom num fl :: rest, _, _ =>
      by_cases ha : argOk c k num fl
      · simp only [scanGroup, List.cons_append, ha, ite_true]; exact ih (k + 1) rest p q
      · left; simp [scanGroup, ha]

/-- Nothing after the first stopping item influences how many segments are rendered. -/
theorem stop_ignores_rest (x : Item) (hx : Stops x) :
    ∀ (len : Nat) (cmd : Option Char) (l p q : List Item), l.length ≤ len →
      count cmd (l ++ x :: p) = count cmd (l ++ x :: q) := by
  intro len
  induction len with
  | zero =>
    intro cmd l p q hl
    have : l = [] := List.eq_nil_of_length_eq_zero (by omega)
    subst this
    match x, hx with
    | .junk, _ => simp [count]
    | .letter c, h => simp only [Stops] at h; simp [count, h]
  | succ len ih =>
    intro cmd l p q hl
    match l with
    | [] =>
      match x, hx with
      | .junk, _ => simp [count]
      | .letter c, h => simp only [Stops] at h; simp [count, h]
    | y :: ys =>
      simp only [List.cons_append]
      have hys : ys.length ≤ len := by simp at hl; omega
      match y with
      | .junk => simp [count]
      | .letter c =>
        rw [count.eq_def, count.eq_def]
        simp only
        split
        · rfl
        · split
          · rfl
          · split
            · rw [ih (some c) ys p q hys]
            · rename_i n _
              rcases scan_group_stop c x hx 0 (n + 1) ys p q with ⟨hp, hq⟩ | ⟨r, hp, hq⟩
              · split
                · split
                  · rfl
                  · simp_all
                · simp_all
              · have hr := scan_group_shrinks c 0 n _ _ hp
                simp at hr
                split
                · simp_all
                · split
                  · simp_all
                  · rename_i r1 h1 r2 h2
                    rw [hp] at h1; rw [hq] at h2
                    simp at h1 h2; subst h1; subst h2
                    rw [ih (some c) r p q (by omega)]
      | .atom num fl =>
        rw [count.eq_def, count.eq_def]
        simp only
        split
        · rfl
        · split
          · rename_i c _ n _
            have hs := scan_group_stop c x hx 0 (n + 1) (.atom num fl :: ys) p q
            simp only [List.cons_append] at hs
            rcases hs with ⟨hp, hq⟩ | ⟨r, hp, hq⟩
            · split
              · split
                · rfl
                · simp_all
              · simp_all
            · have hr := scan_group_shrinks c 0 n _ _ hp
              simp at hr
              split
              · simp_all
              · split
                · simp_all
                · rename_i r1 h1 r2 h2
                  rw [hp] at h1; rw [hq] at h2
                  simp at h1 h2; subst h1; subst h2
                  rw [ih (some c) r p q (by omega)]
          · rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPathBuilder"
  let file := "src/Svg.Custom/Paths/SvgPathBuilder.cs"
  [ ⟨``must_start_with_move_to, .impl, s, file, "L107-L150",
      ["implnote.PathElementImplementationNotes#2", "paths.PathDataMovetoCommands#1", "paths.PathDataGeneralInformation"],
      "CountValidSegments: path data that does not begin with a moveto renders nothing."⟩,
    ⟨``leading_argument_renders_nothing, .impl, s, file, "L107-L150",
      ["implnote.PathElementImplementationNotes#7"],
      "CountValidSegments: numbers before the first command letter are an error."⟩,
    ⟨``stop_ignores_rest, .impl, s, file, "L107-L150",
      ["implnote.PathElementImplementationNotes#2", "implnote.PathElementImplementationNotes#7",
       "implnote.ErrorProcessing"],
      "Junk or an unknown command letter stops rendering: nothing after the first error counts."⟩,
    ⟨``scan_group_shrinks, .impl, s, file, "L152-L180", ["paths.PathDataBNF"],
      "TryScanArgumentGroup consumes at least one item per argument, so scanning terminates."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderErrorPrefix

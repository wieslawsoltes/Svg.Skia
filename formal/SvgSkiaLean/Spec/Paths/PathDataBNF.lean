import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §8.3.9 Path data grammar: greedy lexing, leading moveto, `pathLength`

  * the BNF is processed greedily: a number token extends as far as the grammar allows, so
    `0.6.5` is `0.6` followed by `.5` and `1-2` is `1` followed by `-2`;
  * path data must begin with a moveto; otherwise nothing is rendered;
  * a negative `pathLength` is an error.
-/

namespace SvgSkiaLean.Spec.Paths.PathDataBNF

def isDigit (c : Char) : Bool := '0' ≤ c && c ≤ '9'

/-- Greedy scan of one unsigned decimal `digits [. digits]` (without exponent): the token and
    the rest. `seenDot` records whether the fraction has started. -/
def scanNumber : List Char → Bool → List Char × List Char
  | [], _ => ([], [])
  | c :: cs, seenDot =>
    if isDigit c then let r := scanNumber cs seenDot; (c :: r.1, r.2)
    else if c == '.' && !seenDot then let r := scanNumber cs true; (c :: r.1, r.2)
    else ([], c :: cs)

/-- Tokenise a coordinate sequence into number tokens (optional leading sign). -/
def numbers : Nat → List Char → List (List Char)
  | 0, _ => []
  | _ + 1, [] => []
  | fuel + 1, c :: cs =>
    if c == ' ' || c == ',' then numbers fuel cs
    else if c == '-' || c == '+' then
      let r := scanNumber cs false
      (c :: r.1) :: numbers fuel r.2
    else
      let r := scanNumber (c :: cs) false
      if r.1.isEmpty then [] else r.1 :: numbers fuel r.2

theorem greedy_number_lexing :
    numbers 10 "0.6.5".toList = ["0.6".toList, ".5".toList] ∧
    numbers 10 "1-2".toList = ["1".toList, "-2".toList] ∧
    numbers 20 "10,20 -3.5".toList = ["10".toList, "20".toList, "-3.5".toList] := by decide

/-- Rendering is possible only if the first command is a moveto. -/
def startsWithMoveto : List Char → Bool
  | c :: _ => c == 'M' || c == 'm'
  | [] => true

def pathLengthValid (l : Rat) : Bool := decide (0 ≤ l)

theorem moveto_first_and_path_length :
    startsWithMoveto ['M', 'L', 'Z'] = true ∧ startsWithMoveto ['m'] = true ∧
    startsWithMoveto ['L', 'Z'] = false ∧
    pathLengthValid (-1) = false ∧ pathLengthValid 100 = true := by decide

/-- Greedy scanning: the token is a prefix of the input, and it stops only at the end of
  input or at a character that cannot extend the production (not a digit, and not a `.` while
  the fraction has not yet started). -/
theorem scan_number_greedy (cs : List Char) (seenDot : Bool) :
    (scanNumber cs seenDot).1 ++ (scanNumber cs seenDot).2 = cs ∧
    ∀ c rest, (scanNumber cs seenDot).2 = c :: rest →
      isDigit c = false ∧ (c = '.' → seenDot = true ∨ '.' ∈ (scanNumber cs seenDot).1) := by
  induction cs generalizing seenDot with
  | nil => simp [scanNumber]
  | cons d ds ih =>
    unfold scanNumber
    by_cases hd : isDigit d = true
    · simp only [hd, ite_true, List.cons_append, (ih seenDot).1, List.mem_cons, true_and]
      intro c rest h
      have ⟨h1, h2⟩ := (ih seenDot).2 c rest h
      exact ⟨h1, fun e => (h2 e).elim Or.inl (fun m => Or.inr (Or.inr m))⟩
    · by_cases hdot : (d == '.' && !seenDot) = true
      · simp only [hd, hdot, Bool.false_eq_true, ite_false, ite_true, List.cons_append,
          (ih true).1, List.mem_cons, true_and]
        intro c rest h
        have ⟨h1, _⟩ := (ih true).2 c rest h
        refine ⟨h1, fun _ => Or.inr (Or.inl ?_)⟩
        simp only [Bool.and_eq_true, beq_iff_eq] at hdot; exact hdot.1.symm
      · simp only [hd, hdot, Bool.false_eq_true, ite_false, List.nil_append, List.cons.injEq,
          List.not_mem_nil, or_false, true_and]
        rintro c rest ⟨rfl, -⟩
        refine ⟨by simpa using hd, fun e => ?_⟩
        subst e; simpa using hdot

/-- Path data renders only when it begins with a moveto. -/
def renderedCommands (cmds : List Char) : List Char := if startsWithMoveto cmds then cmds else []

theorem path_data_begins_with_moveto (cmds : List Char) (h : renderedCommands cmds ≠ []) :
    cmds.head? = some 'M' ∨ cmds.head? = some 'm' := by
  unfold renderedCommands at h
  cases cmds with
  | nil => simp at h
  | cons c cs =>
    by_cases hm : startsWithMoveto (c :: cs) = true
    · simp only [startsWithMoveto, Bool.or_eq_true, beq_iff_eq] at hm
      simpa using hm
    · simp [hm] at h

/-- `pathLength`: an error (no scaling factor) iff negative; otherwise the author length scales
  distances along the path by `computed / pathLength`. -/
def pathLengthScale (computed author : Rat) : Option Rat :=
  if pathLengthValid author then some (if author = 0 then 0 else computed / author) else none

theorem negative_path_length_error (computed author : Rat) :
    pathLengthScale computed author = none ↔ author < 0 := by
  unfold pathLengthScale pathLengthValid
  by_cases h : 0 ≤ author
  · simp only [h, decide_true, ite_true, reduceCtorEq, false_iff]; grind
  · simp only [h, decide_false, Bool.false_eq_true, ite_false, true_iff]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Paths"
  [ ⟨``greedy_number_lexing, .spec, s, "spec:paths.html#PathDataBNF", "-", ["paths.PathDataBNF#1"],
      "Path data numbers are lexed greedily (0.6.5 = 0.6 .5, 1-2 = 1 -2)."⟩,
    ⟨``moveto_first_and_path_length, .spec, s, "spec:paths.html#PathDataMovetoCommands", "-",
      ["paths.PathDataMovetoCommands#1", "paths.PathElement#2", "attribute.pathLength"],
      "Path data must start with a moveto; a negative pathLength is an error."⟩,
    ⟨``scan_number_greedy, .spec, s, "spec:paths.html#PathDataBNF", "-", ["paths.PathDataBNF#1"],
      "For all inputs: number scanning consumes a maximal prefix and stops only where it must."⟩,
    ⟨``path_data_begins_with_moveto, .spec, s, "spec:paths.html#PathDataMovetoCommands", "-",
      ["paths.PathDataMovetoCommands#1"],
      "Any rendered path data begins with a moveto command."⟩,
    ⟨``negative_path_length_error, .spec, s, "spec:paths.html#PathElement", "-",
      ["paths.PathElement#2", "attribute.pathLength"],
      "For all values: pathLength is an error exactly when negative."⟩ ]

end SvgSkiaLean.Spec.Paths.PathDataBNF

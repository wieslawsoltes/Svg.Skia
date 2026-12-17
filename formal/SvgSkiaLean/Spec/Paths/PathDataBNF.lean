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

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Paths"
  [ ⟨``greedy_number_lexing, .spec, s, "spec:paths.html#PathDataBNF", "-", ["paths.PathDataBNF#1"],
      "Path data numbers are lexed greedily (0.6.5 = 0.6 .5, 1-2 = 1 -2)."⟩,
    ⟨``moveto_first_and_path_length, .spec, s, "spec:paths.html#PathDataMovetoCommands", "-",
      ["paths.PathDataMovetoCommands#1", "paths.PathElement#2", "attribute.pathLength"],
      "Path data must start with a moveto; a negative pathLength is an error."⟩ ]

end SvgSkiaLean.Spec.Paths.PathDataBNF

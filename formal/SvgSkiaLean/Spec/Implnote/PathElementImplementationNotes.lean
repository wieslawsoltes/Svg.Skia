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

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``render_until_first_error, .spec, "Spec/Implnote",
      "spec:implnote.html#PathElementImplementationNotes", "-",
      ["implnote.PathElementImplementationNotes#2", "implnote.PathElementImplementationNotes#3",
       "implnote.PathElementImplementationNotes#7"],
      "Path data renders up to the last correct segment before the first error."⟩ ]

end SvgSkiaLean.Spec.Implnote.PathElementImplementationNotes

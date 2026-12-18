import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Paths/SvgPathBuilder.cs — `ScanDigits`: greedy BNF consumption

  SVG 1.1 §8.3.9: "The processing of the BNF must consume as much of a given BNF production as
  possible, stopping at the point when a character is encountered which no longer satisfies the
  production." `ScanDigits` (used by `TryScanNumber` for the integer, fraction and exponent
  digit sequences) consumes the maximal run of decimal digits.
-/

namespace SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderNumberScan

def isDigit (c : Char) : Bool := '0' ≤ c && c ≤ '9'

/-- `ScanDigits`: `(consumed, rest)`. -/
def scanDigits : List Char → List Char × List Char
  | [] => ([], [])
  | c :: rest =>
    if isDigit c then
      let r := scanDigits rest
      (c :: r.1, r.2)
    else ([], c :: rest)

/-- Scanning only splits the input. -/
theorem scan_digits_split (l : List Char) : (scanDigits l).1 ++ (scanDigits l).2 = l := by
  induction l with
  | nil => rfl
  | cons c rest ih => by_cases h : isDigit c <;> simp [scanDigits, h, ih]

/-- Everything consumed satisfies the production. -/
theorem scan_digits_all_digits (l : List Char) : ∀ c ∈ (scanDigits l).1, isDigit c = true := by
  induction l with
  | nil => simp [scanDigits]
  | cons x rest ih =>
    by_cases h : isDigit x
    · simp only [scanDigits, h, ite_true, List.mem_cons]
      intro c hc; rcases hc with rfl | hc
      · exact h
      · exact ih c hc
    · simp [scanDigits, h]

/-- Maximal munch: scanning stops exactly at the first character that is not a digit. -/
theorem scan_digits_maximal (l : List Char) :
    ∀ c rest, (scanDigits l).2 = c :: rest → isDigit c = false := by
  induction l with
  | nil => simp [scanDigits]
  | cons x xs ih =>
    intro c rest h
    by_cases hx : isDigit x
    · simp only [scanDigits, hx, ite_true] at h; exact ih c rest h
    · simp only [scanDigits, hx] at h; simp at h; obtain ⟨rfl, rfl⟩ := h; simpa using hx

/-- `M10.5.5` lexes `10`, then the fraction `5`, then stops before the second `.`. -/
theorem greedy_vectors :
    scanDigits "105.5".toList = ("105".toList, ".5".toList) ∧
    scanDigits "5.5".toList = ("5".toList, ".5".toList) := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPathBuilder"
  let file := "src/Svg.Custom/Paths/SvgPathBuilder.cs"
  [ ⟨``scan_digits_split, .impl, s, file, "L193-L238", ["paths.PathDataBNF#1"],
      "ScanDigits splits the input into a consumed prefix and the rest."⟩,
    ⟨``scan_digits_all_digits, .impl, s, file, "L193-L238", ["paths.PathDataBNF#1"],
      "ScanDigits only consumes characters of the digit production."⟩,
    ⟨``scan_digits_maximal, .impl, s, file, "L193-L238", ["paths.PathDataBNF#1", "paths.PathDataBNF"],
      "ScanDigits consumes as much as possible, stopping at the first non-digit (maximal munch)."⟩,
    ⟨``greedy_vectors, .impl, s, file, "L193-L238", ["paths.PathDataBNF#1"],
      "Greedy digit scanning vectors."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilderNumberScan

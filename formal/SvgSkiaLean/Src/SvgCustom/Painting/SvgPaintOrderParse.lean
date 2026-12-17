import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Painting/SvgPaintOrder.cs — `paint-order` token completion.

  `Parse` accepts `normal` or 1–3 distinct tokens from {fill, stroke, markers}; missing
  phases are appended in the canonical order fill → stroke → markers (`AddMissing` ×3), and
  the resulting key selects one of the six permutations. Anything else is a `FormatException`.
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintOrderParse

inductive Phase | fill | stroke | markers
  deriving DecidableEq, Repr

/-- `AddMissing(order, phase)`. -/
def addMissing (order : List Phase) (p : Phase) : List Phase :=
  if p ∈ order then order else order ++ [p]

/-- The three `AddMissing` calls in source order. -/
def complete (order : List Phase) : List Phase :=
  addMissing (addMissing (addMissing order .fill) .stroke) .markers

/-- Token-list front end: empty, more than three, or duplicate tokens are rejected. -/
def parseTokens (toks : List Phase) : Option (List Phase) :=
  if toks.length = 0 ∨ toks.length > 3 ∨ ¬ toks.Nodup then none else some (complete toks)

/-- A parse result is a permutation of the three painting phases. -/
def isPermutation (r : List Phase) : Bool :=
  r.length == 3 && decide r.Nodup

/-- `normal` is the canonical order fill, stroke, markers. -/
theorem normal_is_canonical : complete [] = [.fill, .stroke, .markers] := by decide

theorem one_token_is_permutation (a : Phase) :
    (parseTokens [a]).all isPermutation = true := by
  cases a <;> decide

theorem two_tokens_are_permutation (a b : Phase) :
    (parseTokens [a, b]).all isPermutation = true := by
  cases a <;> cases b <;> decide

theorem three_tokens_are_permutation (a b c : Phase) :
    (parseTokens [a, b, c]).all isPermutation = true := by
  cases a <;> cases b <;> cases c <;> decide

/-- Explicit tokens keep their relative order and come first. -/
theorem explicit_tokens_prefix (a b : Phase) (h : a ≠ b) :
    (parseTokens [a, b]).all (fun r => r.take 2 == [a, b]) = true := by
  revert h; cases a <;> cases b <;> decide

/-- Three distinct tokens are taken verbatim, so all six permutations are reachable. -/
theorem three_distinct_tokens_verbatim (a b c : Phase) (hab : a ≠ b) (hac : a ≠ c) (hbc : b ≠ c) :
    parseTokens [a, b, c] = some [a, b, c] := by
  revert hab hac hbc; cases a <;> cases b <;> cases c <;> decide

/-- `paint-order: markers` paints markers, then fill, then stroke. -/
theorem markers_only_completion : parseTokens [.markers] = some [.markers, .fill, .stroke] := by decide

theorem duplicate_tokens_rejected (a : Phase) : parseTokens [a, a] = none := by
  cases a <;> decide

theorem empty_rejected : parseTokens [] = none := by decide

theorem more_than_three_rejected (a b c d : Phase) (rest : List Phase) :
    parseTokens (a :: b :: c :: d :: rest) = none := by
  simp [parseTokens]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Painting/SvgPaintOrder"
  let f := "src/Svg.Custom/Painting/SvgPaintOrder.cs"
  [
    ⟨``normal_is_canonical, .impl, s, f, "L62-L68", ["render.PaintersModel"],
      "paint-order normal resolves to fill, stroke, markers."⟩,
    ⟨``one_token_is_permutation, .impl, s, f, "L76-L103", ["render.PaintersModel"],
      "A single token completes to a permutation of the three phases."⟩,
    ⟨``two_tokens_are_permutation, .impl, s, f, "L76-L103", ["render.PaintersModel"],
      "Two tokens complete to a permutation of the three phases."⟩,
    ⟨``three_tokens_are_permutation, .impl, s, f, "L76-L103", ["render.PaintersModel"],
      "Three accepted tokens always form a permutation."⟩,
    ⟨``explicit_tokens_prefix, .impl, s, f, "L97-L99", ["render.PaintersModel"],
      "Explicit tokens keep their order and prefix the completed order."⟩,
    ⟨``three_distinct_tokens_verbatim, .impl, s, f, "L97-L125", ["render.PaintersModel"],
      "All six permutations are reachable verbatim."⟩,
    ⟨``markers_only_completion, .impl, s, f, "L97-L99", ["render.PaintersModel"],
      "markers alone completes to markers, fill, stroke."⟩,
    ⟨``duplicate_tokens_rejected, .impl, s, f, "L90-L93", [],
      "Duplicate phases are rejected."⟩,
    ⟨``empty_rejected, .impl, s, f, "L70-L80", [],
      "An empty token list is rejected."⟩,
    ⟨``more_than_three_rejected, .impl, s, f, "L76-L80", [],
      "More than three tokens are rejected."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintOrderParse

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/DataTypes/SvgViewBox.cs — `SvgViewBoxConverter`

  SVG 1.1 §7.7: `viewBox` is four numbers separated by whitespace and/or a comma; a negative
  width or height is an error. The converter splits on `',' ' ' '\t' '\r' '\n'`
  (`ViewBoxSeparators`, empty entries removed) and rejects negative sizes
  (`IsValidViewBoxSize`).
-/

namespace SvgSkiaLean.Src.SvgCustom.DataTypes.SvgViewBox

def isSeparator (c : Char) : Bool := c == ',' || c == ' ' || c == '\t' || c == '\r' || c == '\n'

/-- `string.Split(ViewBoxSeparators, RemoveEmptyEntries)`: `cur` is the reversed current token. -/
def tokensAux : List Char → List Char → List (List Char)
  | [], cur => if cur.isEmpty then [] else [cur.reverse]
  | c :: cs, cur =>
    if isSeparator c then (if cur.isEmpty then [] else [cur.reverse]) ++ tokensAux cs []
    else tokensAux cs (c :: cur)

def tokens (l : List Char) : List (List Char) := tokensAux l []

/-- Rewrite every separator to a space. -/
def normalize (c : Char) : Char := if isSeparator c then ' ' else c

/-- Which separator is used never matters: tabs, CR, LF, commas and spaces split identically. -/
theorem tokens_separator_invariant (l : List Char) : tokens (l.map normalize) = tokens l := by
  suffices h : ∀ cur, tokensAux (l.map normalize) cur = tokensAux l cur from h []
  induction l with
  | nil => intro cur; rfl
  | cons c cs ih =>
    intro cur
    by_cases hc : isSeparator c
    · have : isSeparator (normalize c) = true := by simp [normalize, hc]; decide
      simp only [List.map_cons, tokensAux, this, hc, ite_true, ih]
    · have h1 : normalize c = c := by simp [normalize, hc]
      simp only [List.map_cons, tokensAux, h1, hc, ih]

/-- Every SVG whitespace character and the comma separate the numbers. -/
theorem separators_complete : ∀ c ∈ [',', ' ', '\t', '\r', '\n'], isSeparator c = true := by decide

/-- Tabs and newlines split the list exactly like spaces (`viewBox="0 0\t100\n50"`). -/
theorem whitespace_kinds_equivalent :
    tokens "0 0\t100\n50".toList = tokens "0 0 100 50".toList ∧
    tokens "0,0, 100\r\n50".toList = tokens "0 0 100 50".toList ∧
    (tokens "0 0\t100\n50".toList).length = 4 := by
  decide +kernel

/-- `IsValidViewBoxSize`. -/
def validSize (w h : Rat) : Bool := decide (0 ≤ w) && decide (0 ≤ h)

/-- The converter's result: `none` when rejected (the attribute is ignored). -/
def convert (minX minY w h : Rat) : Option (Rat × Rat × Rat × Rat) :=
  if validSize w h then some (minX, minY, w, h) else none

/-- A negative width or height is an error: the viewBox is rejected. -/
theorem negative_size_rejected (x y w h : Rat) (hn : w < 0 ∨ h < 0) : convert x y w h = none := by
  have : validSize w h = false := by simp [validSize]; grind
  simp [convert, this]

/-- Every accepted viewBox has a non-negative size, so it never mirrors the content. -/
theorem accepted_size_nonneg (x y w h : Rat) (v : Rat × Rat × Rat × Rat)
    (hc : convert x y w h = some v) : 0 ≤ v.2.2.1 ∧ 0 ≤ v.2.2.2 := by
  unfold convert at hc
  split at hc
  · rename_i hv; simp at hc; subst hc; simp [validSize] at hv; exact hv
  · simp at hc

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgViewBox"
  let file := "src/Svg.Custom/DataTypes/SvgViewBox.cs"
  [ ⟨``tokens_separator_invariant, .impl, s, file, "L114-L138", ["coords.ViewBoxAttribute#1"],
      "The viewBox list splits identically whichever comma/whitespace separators are used."⟩,
    ⟨``separators_complete, .impl, s, file, "L114-L138", ["coords.ViewBoxAttribute#1", "attribute.viewBox"],
      "ViewBoxSeparators contains the comma and every SVG whitespace character."⟩,
    ⟨``whitespace_kinds_equivalent, .impl, s, file, "L114-L138", ["coords.ViewBoxAttribute#1"],
      "Tabs, CR and LF separate viewBox numbers exactly like spaces and commas."⟩,
    ⟨``negative_size_rejected, .impl, s, file, "L116-L150", ["coords.ViewBoxAttribute#2"],
      "A negative viewBox width or height is rejected (error; the attribute is ignored)."⟩,
    ⟨``accepted_size_nonneg, .impl, s, file, "L116-L150", ["coords.ViewBoxAttribute#2", "coords.ViewBoxAttribute"],
      "Accepted viewBoxes have non-negative size, so content is never mirrored."⟩ ]

end SvgSkiaLean.Src.SvgCustom.DataTypes.SvgViewBox

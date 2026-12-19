import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part13.cs — quantified laws

  Positioned text measurement, last-codepoint lookup and the ASCII codepoint string table.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart13Depth

/-- One measured codepoint: SVG-font glyphs consume one placement, fallback text consumes as
    many placements as its codepoints; each reports its advance. -/
inductive Item | svgFont (advance : Int) | fallback (placements : Nat) (advance : Int)

def Item.consumed : Item → Nat | .svgFont _ => 1 | .fallback k _ => k
def Item.advance : Item → Int | .svgFont a => a | .fallback _ a => a

/-- The loop of `MeasurePositionedTextStringBounds`: `(placementIndex, advance)`. -/
def measureLoop : List Item → Nat × Int → Nat × Int
  | [], st => st
  | it :: rest, (idx, _) => measureLoop rest (idx + it.consumed, it.advance)

/-- Placements are consumed in order (one per SVG-font glyph), and the reported advance is the
    last codepoint's advance, not a sum (0 for empty text). -/
theorem measure_loop_last_advance (items : List Item) (idx : Nat) (adv : Int) :
    (measureLoop items (idx, adv)).1 = idx + (items.map Item.consumed).sum ∧
    (measureLoop items (idx, adv)).2 = ((items.getLast?.map Item.advance).getD adv) := by
  induction items generalizing idx adv with
  | nil => simp [measureLoop]
  | cons it rest ih =>
    simp only [measureLoop, ih, List.map_cons, List.sum_cons]
    refine ⟨by omega, ?_⟩
    cases rest with
    | nil => simp
    | cons r rs =>
      cases h : (r :: rs).getLast? with
      | none => simp at h
      | some x => simp [List.getLast?_cons_cons, h]

/-- `GetLastCodepointStart` over UTF-16 code units (`isLow` is `char.IsLowSurrogate`). -/
def lastCodepointStart (isLow : Nat → Bool) (text : List Nat) : Int :=
  text.length - (if isLow (text.getLast?.getD 0) then 2 else 1)

theorem last_codepoint_start_cases (isLow : Nat → Bool) (text : List Nat) (c : Nat) :
    lastCodepointStart isLow (text ++ [c]) = (if isLow c then (text.length : Int) - 1 else text.length) ∧
    lastCodepointStart isLow (text ++ [c]) < (text ++ [c]).length := by
  unfold lastCodepointStart
  simp only [List.getLast?_append, List.getLast?_singleton, Option.some_or, Option.getD_some,
    List.length_append, List.length_singleton]
  by_cases h : isLow c <;> simp [h] <;> omega

/-- `CreateAsciiCodepointStrings` as its fill loop over `n` entries. -/
def asciiStrings (n : Nat) : List String :=
  (List.range n).foldl (fun acc i => acc ++ [String.singleton (Char.ofNat i)]) []

theorem foldl_snoc_map (l : List Nat) (acc : List String) :
    l.foldl (fun acc i => acc ++ [String.singleton (Char.ofNat i)]) acc =
      acc ++ l.map (fun i => String.singleton (Char.ofNat i)) := by
  induction l generalizing acc with
  | nil => simp
  | cons x xs ih => simp [ih]

/-- The table has one entry per code and entry `i` is the one-character string for `i`. -/
theorem ascii_strings_entries (n i : Nat) (hi : i < n) :
    (asciiStrings n).length = n ∧ (asciiStrings n)[i]? = some (String.singleton (Char.ofNat i)) := by
  unfold asciiStrings
  rw [foldl_snoc_map]
  simp [hi]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part13"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part13.cs"
  [ ⟨``measure_loop_last_advance, .impl, s, f, "L255-L292", [], "Positioned measurement consumes placements in order and reports the last codepoint's advance."⟩,
    ⟨``last_codepoint_start_cases, .impl, s, f, "L508-L511", [], "The last codepoint starts one unit before the end, or two for a trailing low surrogate."⟩,
    ⟨``ascii_strings_entries, .impl, s, f, "L537-L546", [], "The ASCII string table maps each code to its one-character string."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart13Depth

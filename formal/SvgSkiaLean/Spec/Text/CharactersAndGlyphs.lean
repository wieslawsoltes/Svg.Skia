import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Text.Positioning

/-!
  # SVG 1.1 §10.1 Characters and their corresponding glyphs

  "Character" means an XML character, i.e. a Unicode scalar value — not a UTF-16 code unit.
  Every per-character list (`x`, `y`, `dx`, `dy`, `rotate`) is therefore indexed by scalar
  values: a supplementary-plane character such as U+1D49C counts once even though it occupies
  two UTF-16 code units. Lean's `Char` is exactly a Unicode scalar value, so `String.toList`
  is the XML character sequence.
-/

namespace SvgSkiaLean.Spec.Text.CharactersAndGlyphs
open SvgSkiaLean.Spec.Text.Positioning

/-- UTF-16 code units needed for one character (two for supplementary-plane scalars). -/
def utf16Units (c : Char) : Nat := if c.val < 0x10000 then 1 else 2

/-- The `x` value applied to the `i`-th XML character of a `text` element with list `xs`. -/
def xForCharacter (xs : List Rat) (n i : Nat) : Option Rat := charValue [⟨0, n, xs⟩] i

/-- The string "a𝒜b" (U+1D49C between two ASCII letters). -/
def sample : List Char := ['a', Char.ofNat 0x1D49C, 'b']

/-- "a𝒜b": three XML characters (four UTF-16 code units); with `x="0 10 20"` the letter `b`
    is the third character and receives `20`, and no character is left without a value. -/
theorem xml_characters_are_scalars :
    sample.length = 3 ∧
    (sample.map utf16Units).sum = 4 ∧
    sample[2]? = some 'b' ∧
    xForCharacter [0, 10, 20] 3 2 = some 20 ∧
    xForCharacter [0, 10, 20] 3 1 = some 10 := by
  refine ⟨by decide, by decide, by decide, ?_, ?_⟩ <;> simp [xForCharacter, charValue]

/-- Per-character lists index XML characters (scalar values): the `i`-th character of an
  `n`-character run gets the `i`-th number of the list, whatever its UTF-16 width. -/
theorem per_character_index_scalars (xs : List Rat) (n i : Nat) (hi : i < n) :
    xForCharacter xs n i = xs[i]? := by
  have hc : 0 ≤ i ∧ i < n := ⟨Nat.zero_le _, hi⟩
  simp only [xForCharacter, charValue, hc, and_self, ite_true, Nat.sub_zero]
  cases xs[i]? <;> rfl

/-- Characters are not UTF-16 code units: a string has at most as many characters as code units
  (and at least half as many). -/
theorem characters_vs_code_units (cs : List Char) :
    cs.length ≤ (cs.map utf16Units).sum ∧ (cs.map utf16Units).sum ≤ 2 * cs.length := by
  induction cs with
  | nil => simp
  | cons c cs ih =>
    have : 1 ≤ utf16Units c ∧ utf16Units c ≤ 2 := by unfold utf16Units; split <;> omega
    simp only [List.map_cons, List.sum_cons, List.length_cons]; omega

/-- Glyph selection with ligatures: at each position the first ligature whose character
  sequence starts there is used as one glyph (`inl`), else the character's own glyph (`inr`). -/
def shape (ligs : List (List Char × Nat)) : List Char → List (Nat ⊕ Char)
  | [] => []
  | c :: cs =>
    match ligs.find? (fun l => l.1.isPrefixOf (c :: cs)) with
    | some (seq, g) => .inl g :: shape ligs ((c :: cs).drop (max 1 seq.length))
    | none => .inr c :: shape ligs cs
termination_by cs => cs.length
decreasing_by all_goals simp only [List.length_drop, List.length_cons]; omega

/-- A required ligature for a character combination renders that combination as the single
  ligature glyph, then shaping continues after it. -/
theorem ligature_used (ligs : List (List Char × Nat)) (seq rest : List Char) (g : Nat)
    (hs : seq ≠ []) (h : ligs.find? (fun l => l.1.isPrefixOf (seq ++ rest)) = some (seq, g)) :
    shape ligs (seq ++ rest) = .inl g :: shape ligs rest := by
  obtain ⟨c, cs, rfl⟩ : ∃ c cs, seq = c :: cs := by
    cases seq with
    | nil => exact absurd rfl hs
    | cons c cs => exact ⟨c, cs, rfl⟩
  rw [List.cons_append] at h ⊢
  rw [shape, h]
  have : max 1 (c :: cs).length = (c :: cs).length := by simp
  simp only [this, ← List.cons_append, List.drop_left]

/-- Ligatures never add glyphs: there are at most as many glyphs as characters. -/
theorem shape_length_le (ligs : List (List Char × Nat)) (cs : List Char) :
    (shape ligs cs).length ≤ cs.length := by
  induction cs using shape.induct ligs with
  | case1 => simp [shape]
  | case2 c cs seq g h ih =>
    rw [shape, h]; simp only [List.length_cons, List.length_drop] at ih ⊢; omega
  | case3 c cs h ih =>
    rw [shape, h]; simp only [List.length_cons]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``xml_characters_are_scalars, .spec, "Spec/Text", "spec:text.html#CharactersAndGlyphs", "-",
      ["text.CharactersAndGlyphs#2", "text.CharactersAndGlyphs"],
      "Characters are XML characters (scalar values): per-character lists index code points."⟩,
    ⟨``per_character_index_scalars, .spec, "Spec/Text", "spec:text.html#CharactersAndGlyphs", "-",
      ["text.CharactersAndGlyphs#2"],
      "For every run: the i-th XML character takes the i-th list value."⟩,
    ⟨``characters_vs_code_units, .spec, "Spec/Text", "spec:text.html#CharactersAndGlyphs", "-",
      ["text.CharactersAndGlyphs#2"],
      "XML characters are not UTF-16 code units: #chars <= #units <= 2 #chars."⟩,
    ⟨``ligature_used, .spec, "Spec/Text", "spec:text.html#CharactersAndGlyphs", "-",
      ["text.CharactersAndGlyphs#1"],
      "A character combination with a required ligature renders as that single ligature glyph."⟩,
    ⟨``shape_length_le, .spec, "Spec/Text", "spec:text.html#CharactersAndGlyphs", "-",
      ["text.CharactersAndGlyphs#1"],
      "Ligature shaping never yields more glyphs than characters."⟩ ]

end SvgSkiaLean.Spec.Text.CharactersAndGlyphs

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

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``xml_characters_are_scalars, .spec, "Spec/Text", "spec:text.html#CharactersAndGlyphs", "-",
      ["text.CharactersAndGlyphs#2", "text.CharactersAndGlyphs"],
      "Characters are XML characters (scalar values): per-character lists index code points."⟩ ]

end SvgSkiaLean.Spec.Text.CharactersAndGlyphs

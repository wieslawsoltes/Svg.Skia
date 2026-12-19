import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.11 `kerning`

  `kerning: auto` enables auto-kerning from the font's kerning tables and adds no extra
  spacing; a `<length>` disables auto-kerning and sets the inter-character spacing to that
  length (typically 0).
-/

namespace SvgSkiaLean.Spec.Text.SpacingProperties

inductive Kerning | auto | length (l : Rat)

def usesKerningTables : Kerning → Bool
  | .auto => true
  | .length _ => false

def interCharacterSpacing : Kerning → Rat
  | .auto => 0
  | .length l => l

/-- Advance of a glyph pair: natural advance, plus the table kern pair when enabled, plus the
    fixed spacing. -/
def pairAdvance (k : Kerning) (natural tableKern : Rat) : Rat :=
  natural + (if usesKerningTables k then tableKern else 0) + interCharacterSpacing k

theorem kerning_rules (n t l : Rat) :
    pairAdvance .auto n t = n + t ∧ pairAdvance (.length l) n t = n + l ∧
    pairAdvance (.length 0) n t = n := by
  simp [pairAdvance, usesKerningTables, interCharacterSpacing, Rat.add_zero]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``kerning_rules, .spec, "Spec/Text", "spec:text.html#SpacingProperties", "-",
      ["text.SpacingProperties#1", "text.SpacingProperties#2", "property.kerning"],
      "kerning auto applies the font's kerning tables; a length disables them and sets spacing."⟩ ]

end SvgSkiaLean.Spec.Text.SpacingProperties

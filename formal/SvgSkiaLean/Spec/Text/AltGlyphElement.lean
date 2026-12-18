import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.14.1 The `altGlyph` element: `format`

  `format` names the format of the font addressed by `glyphRef`. If that font is in one of
  the CSS2 §15.3.5 formats (TrueDoc PFR, Embedded OpenType, …), the string must contain the
  corresponding CSS2 format string (`truedoc-pfr`, `embedded-opentype`, …). The format strings
  are pairwise distinct, so a valid `format` identifies the font format.
-/

namespace SvgSkiaLean.Spec.Text.AltGlyphElement

inductive FontFormat | truedocPfr | embeddedOpentype | type1 | truetype | opentype | truetypeGx
  | speedo | intellifont
  deriving DecidableEq, Repr

def formatString : FontFormat → String
  | .truedocPfr => "truedoc-pfr" | .embeddedOpentype => "embedded-opentype" | .type1 => "type-1"
  | .truetype => "truetype" | .opentype => "opentype" | .truetypeGx => "truetype-gx"
  | .speedo => "speedo" | .intellifont => "intellifont"

/-- `fontFormat = none`: the font is not in a CSS2-listed format (no constraint). -/
def formatValid (fontFormat : Option FontFormat) (attr : String) : Bool :=
  match fontFormat with
  | some f => attr == formatString f
  | none => true

theorem format_string_required (f : FontFormat) (attr : String) (h : formatValid (some f) attr = true) :
    attr = formatString f := by simpa [formatValid] using h

theorem format_strings_distinct (f g : FontFormat) (h : formatString f = formatString g) : f = g := by
  cases f <;> cases g <;> simp_all [formatString]

theorem format_examples :
    formatValid (some .truedocPfr) "truedoc-pfr" = true ∧
    formatValid (some .embeddedOpentype) "truedoc-pfr" = false ∧ formatValid none "svg" = true := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:text.html#AltGlyphElement"
  [ ⟨``format_string_required, .spec, "Spec/Text", a, "-", ["text.AltGlyphElement#1", "attribute.format"],
      "For CSS2-listed font formats the format attribute is the matching CSS2 format string."⟩,
    ⟨``format_strings_distinct, .spec, "Spec/Text", a, "-", ["text.AltGlyphElement#1"],
      "Distinct font formats have distinct format strings."⟩,
    ⟨``format_examples, .spec, "Spec/Text", a, "-", ["text.AltGlyphElement#1"],
      "truedoc-pfr names TrueDoc PFR fonts; a mismatched string is invalid."⟩ ]

end SvgSkiaLean.Spec.Text.AltGlyphElement

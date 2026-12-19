import SvgSkiaLean.Spec.Text.AltGlyphElement

/-!
  # SVG 1.1 §10.14.2 `altGlyphDef`, `altGlyphItem` and `glyphRef`: `format`

  A `glyphRef` element's `format` has the same rule as `altGlyph`'s: for a font in a CSS2-listed
  format it must be the matching format string. An `altGlyphDef` is usable only when every
  `glyphRef` it lists is valid.
-/

namespace SvgSkiaLean.Spec.Text.AlternateGlyphDefinitions

open SvgSkiaLean.Spec.Text.AltGlyphElement

structure GlyphRef where
  font : Option FontFormat
  format : String
  glyph : String
  deriving DecidableEq, Repr

def defValid (refs : List GlyphRef) : Bool := refs.all fun r => formatValid r.font r.format

theorem glyph_ref_format (refs : List GlyphRef) (h : defValid refs = true) :
    ∀ r ∈ refs, ∀ f, r.font = some f → r.format = formatString f := by
  intro r hr f hf
  simp only [defValid, List.all_eq_true] at h
  have := h r hr
  rw [hf] at this
  exact format_string_required f r.format this

theorem invalid_glyph_ref_example :
    defValid [⟨some .embeddedOpentype, "embedded-opentype", "g1"⟩] = true ∧
    defValid [⟨some .embeddedOpentype, "eot", "g1"⟩] = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:text.html#AlternateGlyphDefinitions"
  [ ⟨``glyph_ref_format, .spec, "Spec/Text", a, "-",
      ["text.AlternateGlyphDefinitions#1", "element.glyphRef"],
      "Every glyphRef of a valid definition names its CSS2-format font with the right string."⟩,
    ⟨``invalid_glyph_ref_example, .spec, "Spec/Text", a, "-", ["text.AlternateGlyphDefinitions#1"],
      "A non-CSS2 format string for an Embedded OpenType font is invalid."⟩ ]

end SvgSkiaLean.Spec.Text.AlternateGlyphDefinitions

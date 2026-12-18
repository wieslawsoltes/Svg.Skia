import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.14 Alternate glyphs

  For ligatures, special-purpose fonts (music symbols) or alternate Asian glyphs, a different
  set of glyphs than the one normally corresponding to the character data is required. With
  `altGlyph`, the alternate glyphs are rendered instead of the characters' normal glyphs when
  they are available — possibly a different number of glyphs; otherwise the characters are
  rendered normally.
-/

namespace SvgSkiaLean.Spec.Text.AlternateGlyphs

def renderAlt {G : Type} (normal : Char → G) (alternates : Option (List G)) (chars : List Char) :
    List G :=
  alternates.getD (chars.map normal)

theorem alternate_glyphs_used {G : Type} (normal : Char → G) (alts : List G) (chars : List Char) :
    renderAlt normal (some alts) chars = alts ∧ renderAlt normal none chars = chars.map normal := by
  simp [renderAlt]

theorem ligature_alternate :
    (renderAlt (fun c => [c]) (some [['f', 'i']]) ['f', 'i']).length = 1 ∧
    (renderAlt (fun c => [c]) none ['f', 'i']).length = 2 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:text.html#AlternateGlyphs"
  [ ⟨``alternate_glyphs_used, .spec, "Spec/Text", a, "-", ["text.AlternateGlyphs#1", "element.altGlyph"],
      "Available alternate glyphs replace the characters' normal glyphs; otherwise normal glyphs."⟩,
    ⟨``ligature_alternate, .spec, "Spec/Text", a, "-", ["text.AlternateGlyphs#1"],
      "An alternate ligature glyph renders two characters with one glyph."⟩ ]

end SvgSkiaLean.Spec.Text.AlternateGlyphs

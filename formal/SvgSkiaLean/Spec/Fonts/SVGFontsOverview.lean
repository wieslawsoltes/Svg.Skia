import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §20.1 SVG fonts overview: no conversion to system fonts

  Graphics editing applications and file translation tools must not convert SVG fonts into
  system fonts. A tool is modelled as a document transformation that may also emit system
  font installations; conformance means it never emits any, and a conforming translator keeps
  the SVG font definitions inside the translated document.
-/

namespace SvgSkiaLean.Spec.Fonts.SVGFontsOverview

structure SvgFont where
  family : String
  glyphs : List (Char × Nat)
  deriving DecidableEq, Repr

structure Doc where
  fonts : List SvgFont
  body : List String
  deriving DecidableEq, Repr

structure ToolOutput where
  doc : Doc
  systemFontsInstalled : List SvgFont
  deriving DecidableEq, Repr

def toolConforms (tool : Doc → ToolOutput) : Prop := ∀ d, (tool d).systemFontsInstalled = []

/-- A translator rewriting the body but carrying fonts along as SVG fonts. -/
def translate (f : String → String) (d : Doc) : ToolOutput := ⟨⟨d.fonts, d.body.map f⟩, []⟩

/-- A non-conforming translator that turns the fonts into system fonts. -/
def convertToSystem (d : Doc) : ToolOutput := ⟨⟨[], d.body⟩, d.fonts⟩

theorem svg_fonts_not_converted (f : String → String) :
    toolConforms (translate f) ∧ (∀ d, (translate f d).doc.fonts = d.fonts) ∧
    ¬ toolConforms convertToSystem := by
  refine ⟨fun _ => rfl, fun _ => rfl, fun h => ?_⟩
  have := h ⟨[⟨"F", []⟩], []⟩
  simp [convertToSystem] at this

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``svg_fonts_not_converted, .spec, "Spec/Fonts", "spec:fonts.html#SVGFontsOverview", "-",
      ["fonts.SVGFontsOverview#2"],
      "Conforming tools keep SVG fonts in the document and never emit system fonts."⟩ ]

end SvgSkiaLean.Spec.Fonts.SVGFontsOverview

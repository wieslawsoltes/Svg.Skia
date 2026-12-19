import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part10.cs — whitespace glyphs of system and web fonts (Chrome-aligned)

  text.WhiteSpace#2 says a whitespace glyph should show as blank space even when the glyph itself
  has ink. For SVG fonts, Svg.Skia blanks it (`SvgFontWhitespaceGlyphs`). For system and web
  fonts, Chrome, checked over HTTP with a TTF whose space glyph is an inked box, draws the space
  glyph: "A A" shows three ink runs at x = 7, 17, 27. `DrawCodepointPlacements` draws every
  shaped glyph, spaces included, so Svg.Skia shows the same three runs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneWhitespaceGlyphDrawing

inductive FontKind | svgFont | systemOrWeb
  deriving DecidableEq

/-- Whether a whitespace glyph's outline is drawn. -/
def drawsWhitespaceOutline : FontKind → Bool
  | .svgFont => false
  | .systemOrWeb => true

theorem svg_font_blank : drawsWhitespaceOutline .svgFont = false := rfl

/-- System/web fonts draw the font's own space glyph, as Chrome does. -/
theorem system_font_draws_like_chrome : drawsWhitespaceOutline .systemOrWeb = true := rfl

/-- Ink runs for "A A" with an inked space: every glyph contributes a run. -/
def inkRuns (k : FontKind) (glyphs : List Bool) : Nat :=
  (glyphs.filter (fun isSpace => !isSpace || drawsWhitespaceOutline k)).length

theorem chrome_probe : inkRuns .systemOrWeb [false, true, false] = 3 ∧ inkRuns .svgFont [false, true, false] = 2 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part10.cs"
  let r := ["text.WhiteSpace#2"]
  [ ⟨``system_font_draws_like_chrome, .impl, s, f, "L540-L592", r, "System/web fonts draw their whitespace glyphs, as Chrome (Chrome-aligned, #654)."⟩,
    ⟨``chrome_probe, .impl, s, f, "L540-L592", r, "Matches the Chrome probe (three ink runs for 'A A')."⟩,
    ⟨``svg_font_blank, .impl, s, "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs", "L368-L384", r, "SVG fonts blank whitespace glyphs (spec)."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneWhitespaceGlyphDrawing

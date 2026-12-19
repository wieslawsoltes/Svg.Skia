import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs — whitespace glyphs of SVG fonts

  SVG 1.1 §10.15 (`text.WhiteSpace#2`): a glyph for a whitespace character is displayed only as a
  visible but blank space, even if the glyph itself is not blank. `SvgFontEntry.CreateLayout`
  keeps a whitespace glyph's advance and box but drops its outline (`IsWhitespaceGlyphText`), so the
  text after it stays where it was (#654). System-font text is drawn by the typeface's own glyphs and
  keeps its characters in the text commands, so it is not covered here.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontWhitespaceGlyphs

/-- `IsWhitespaceGlyphText`: non-empty and made only of whitespace. -/
def isWhitespaceText (s : List Char) : Bool := !s.isEmpty && s.all Char.isWhitespace

/-- A glyph placement: drawn outline (if any) and advance. -/
structure Placement where
  outline : Option Nat
  advance : Nat
  deriving DecidableEq

/-- `CreateLayout` for one SVG glyph: the outline is kept unless the glyph's text is whitespace. -/
def place (text : List Char) (outline : Option Nat) (advance : Nat) : Placement :=
  ⟨if isWhitespaceText text then none else outline, advance⟩

theorem whitespace_glyph_blank (text : List Char) (o : Option Nat) (a : Nat) (h : isWhitespaceText text = true) :
    (place text o a).outline = none := by
  simp [place, h]

theorem whitespace_glyph_keeps_advance (text : List Char) (o : Option Nat) (a : Nat) : (place text o a).advance = a := rfl

theorem other_glyph_keeps_outline (text : List Char) (o : Option Nat) (a : Nat) (h : isWhitespaceText text = false) :
    (place text o a).outline = o := by
  simp [place, h]

/-- Pen positions of a run: the sum of the advances before each glyph. -/
def penPositions : List Placement → Nat → List Nat
  | [], _ => []
  | p :: ps, x => x :: penPositions ps (x + p.advance)

/-- Blanking a whitespace glyph never moves the glyphs after it. -/
theorem blanking_keeps_positions (text : List Char) (o : Option Nat) (a : Nat) (rest : List Placement) (x : Nat) :
    penPositions (place text o a :: rest) x = penPositions (⟨o, a⟩ :: rest) x := rfl

theorem whitespace_examples :
    isWhitespaceText [' '] = true ∧ isWhitespaceText ['\t', ' '] = true ∧
    isWhitespaceText [] = false ∧ isWhitespaceText ['a', ' '] = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs"
  let r := ["text.WhiteSpace#2"]
  [ ⟨``whitespace_glyph_blank, .impl, s, f, "L260-L366", r, "SVG-font whitespace glyphs are drawn blank (#654)."⟩,
    ⟨``whitespace_glyph_keeps_advance, .impl, s, f, "L260-L366", r, "They keep their advance."⟩,
    ⟨``other_glyph_keeps_outline, .impl, s, f, "L260-L366", r, "Other glyphs keep their outline."⟩,
    ⟨``blanking_keeps_positions, .impl, s, f, "L260-L366", r, "Following glyphs do not move."⟩,
    ⟨``whitespace_examples, .impl, s, f, "L368-L384", [], "Whitespace means non-empty and all whitespace."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontWhitespaceGlyphs

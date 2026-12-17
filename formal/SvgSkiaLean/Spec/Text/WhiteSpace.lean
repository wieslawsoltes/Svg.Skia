import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.15 White space handling: newline normalisation and blank white-space glyphs

  * the XML parser hands the application `#xA` for every newline representation
    (`#xD#xA`, lone `#xD`, lone `#xA`), before `xml:space` processing;
  * a white-space character is displayed as blank space: it keeps its advance but paints no
    ink, whatever the font's glyph for it looks like.
-/

namespace SvgSkiaLean.Spec.Text.WhiteSpace

/-- XML 1.0 §2.11 end-of-line handling. -/
def normalizeNewlines : List Char → List Char
  | [] => []
  | '\r' :: '\n' :: rest => '\n' :: normalizeNewlines rest
  | '\r' :: rest => '\n' :: normalizeNewlines rest
  | c :: rest => c :: normalizeNewlines rest

theorem normalize_newlines_no_cr (cs : List Char) : '\r' ∉ normalizeNewlines cs := by
  induction cs using normalizeNewlines.induct <;> simp_all [normalizeNewlines, eq_comm]

theorem normalize_newlines_examples :
    normalizeNewlines "a\r\nb\rc\nd".toList = "a\nb\nc\nd".toList ∧
    normalizeNewlines "\r\r\n".toList = "\n\n".toList := by decide

/-- XML white space characters. -/
def isXmlSpace (c : Char) : Bool := c == ' ' || c == '\t' || c == '\n' || c == '\r'

/-- What is drawn for a character: its advance and whether the glyph's ink is painted. -/
def displayed (c : Char) (advance : Rat) (glyphHasInk : Bool) : Rat × Bool :=
  (advance, glyphHasInk && !isXmlSpace c)

theorem white_space_is_blank (c : Char) (adv : Rat) (ink : Bool) (h : isXmlSpace c = true) :
    displayed c adv ink = (adv, false) := by
  simp [displayed, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let a := "spec:text.html#WhiteSpace"
  [ ⟨``normalize_newlines_no_cr, .spec, s, a, "-", ["text.WhiteSpace#1"],
      "Newline normalisation leaves no carriage returns."⟩,
    ⟨``normalize_newlines_examples, .spec, s, a, "-", ["text.WhiteSpace#1"],
      "CRLF, lone CR and LF all become a single LF."⟩,
    ⟨``white_space_is_blank, .spec, s, a, "-", ["text.WhiteSpace#2"],
      "White-space glyphs keep their advance but paint no ink."⟩ ]

end SvgSkiaLean.Spec.Text.WhiteSpace

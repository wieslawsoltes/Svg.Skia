import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — `PrepareText` / `NormalizeTextWhiteSpace`

  XML 1.0 §2.11 (quoted by SVG 1.1 §10.15): `#xD#xA` and lone `#xD` are normalised to a single
  `#xA` before character data reaches the application.

  Svg.Skia parses with `SvgTextReader : XmlTextReader`, whose `Normalization` defaults to `false`,
  so carriage returns survive parsing. `PrepareText` therefore performs the end-of-line
  normalisation itself: `NormalizeTextWhiteSpace` starts with `.Replace("\r\n", "\n")
  .Replace('\r', '\n')` before any `xml:space`/`white-space` processing (`TryUseAlreadyPreparedText`
  only short-circuits text that contains no `\r`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextPrepare

/-- `.Replace("\r\n", "\n").Replace('\r', '\n')`. -/
def eol : List Char → List Char
  | '\r' :: '\n' :: rest => '\n' :: eol rest
  | '\r' :: rest => '\n' :: eol rest
  | c :: rest => c :: eol rest
  | [] => []

/-- No carriage return reaches the whitespace processing. -/
theorem eol_no_cr (s : List Char) : '\r' ∉ eol s := by
  induction s using eol.induct <;> simp_all [eol, eq_comm]

/-- Concrete vectors: `a CR LF b CR c` → `a LF b LF c`. -/
theorem eol_vectors : eol ['a', '\r', '\n', 'b', '\r', 'c'] = ['a', '\n', 'b', '\n', 'c'] := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``eol_no_cr, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part41.cs", "L95-L99", ["text.WhiteSpace#1", "text.WhiteSpace"],
      "Character data reaches text layout with every CR normalised to LF."⟩,
    ⟨``eol_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part41.cs", "L95-L99", ["text.WhiteSpace#1"],
      "CR LF and lone CR both become a single LF."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextPrepare

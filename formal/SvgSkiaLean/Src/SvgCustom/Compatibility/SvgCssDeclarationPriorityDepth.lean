import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgCssDeclarationPriority.cs — quantified laws (#612)

The scan runs right-to-left, so the model works on the reversed value. -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssDeclarationPriorityDepth

/-- `IsEscaped`: an odd number of backslashes precede the character (reversed prefix). -/
def escaped (revBefore : List Char) : Bool := (revBefore.takeWhile (· = '\\')).length % 2 = 1

theorem escaped_pairs_cancel (r : List Char) : escaped ('\\' :: '\\' :: r) = escaped r := by
  simp only [escaped, List.takeWhile, decide_true, List.length_cons]
  simp only [decide_eq_decide]; omega

theorem escaped_single (r : List Char) (h : r.head? ≠ some '\\') : escaped ('\\' :: r) = true := by
  cases r with
  | nil => simp [escaped]
  | cons c t =>
    have hc : c ≠ '\\' := fun e => h (by simp [e])
    simp [escaped, List.takeWhile, hc]

/-- `MoveBeforeTrailingWhitespaceAndComments` over reversed lexemes. -/
inductive Lex | ws | comment (closed : Bool) | ch (c : Char)

def moveBefore : List Lex → Option (List Lex)
  | [] => none
  | .ws :: r => moveBefore r
  | .comment true :: r => moveBefore r
  | .comment false :: _ => none
  | l => some l

theorem move_before_stops (l r : List Lex) (h : moveBefore l = some r) : ∃ c t, r = .ch c :: t := by
  induction l with
  | nil => simp [moveBefore] at h
  | cons x t ih =>
    cases x with
    | ws => exact ih h
    | comment b => cases b
                   · simp [moveBefore] at h
                   · exact ih h
    | ch c => simp [moveBefore] at h; exact ⟨c, t, h.symm⟩

/-- `TryFindTrailingImportant` on the reversed, lower-cased value with whitespace and comments
    already skipped: the keyword, optional whitespace, then an unescaped `!`. -/
def trailingImportant (isWs : Char → Bool) (rev : List Char) : Bool :=
  "tnatropmi".toList.isPrefixOf rev &&
  match (rev.drop 9).dropWhile isWs with
  | '!' :: before => !escaped before
  | _ => false

theorem trailing_important_detected (isWs : Char → Bool) (before : List Char) (h : before.head? ≠ some '\\')
    (hw : isWs '!' = false) :
    trailingImportant isWs ("tnatropmi".toList ++ '!' :: before) = true := by
  have hb : escaped before = false := by
    cases before with
    | nil => rfl
    | cons c t => have hc : c ≠ '\\' := fun e => h (by simp [e]); simp [escaped, List.takeWhile, hc]
  simp [trailingImportant, hb, hw]

theorem trailing_important_escaped (isWs : Char → Bool) (before : List Char) (h : before.head? ≠ some '\\')
    (hw : isWs '!' = false) :
    trailingImportant isWs ("tnatropmi".toList ++ '!' :: '\\' :: before) = false := by
  have hb : escaped ('\\' :: before) = true := escaped_single before h
  simp [trailingImportant, hb, hw]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssDeclarationPriority"
  let f := "src/Svg.Custom/Compatibility/SvgCssDeclarationPriority.cs"
  [ ⟨``trailing_important_detected, .impl, s, f, "L23-L53", [], "A trailing !important is detected."⟩,
    ⟨``trailing_important_escaped, .impl, s, f, "L23-L53", [], "An escaped \\! is not an !important marker."⟩,
    ⟨``move_before_stops, .impl, s, f, "L55-L79", [], "Trailing whitespace and comments are skipped up to content; unterminated comments fail."⟩,
    ⟨``escaped_pairs_cancel, .impl, s, f, "L81-L90", [], "Pairs of backslashes cancel out."⟩,
    ⟨``escaped_single, .impl, s, f, "L81-L90", [], "A single backslash escapes the next character."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssDeclarationPriorityDepth

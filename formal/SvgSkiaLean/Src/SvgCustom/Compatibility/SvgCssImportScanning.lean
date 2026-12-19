import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part04.cs — `@import` scanning

  * Comments (`/* … */`) are skipped; an unterminated comment runs to the end of the text
    (CSS Syntax 3 §4.3.2).
  * Quoted strings honour backslash escapes; a trailing backslash or a missing closing quote
    makes the string invalid.
  * `@import` targets are a bare string or `url(…)` (case-insensitive keyword, optional white
    space and comments, quoted or unquoted body); an empty target is rejected.
  * Blocks are skipped by brace depth, ignoring braces inside strings and comments.
  * A leading keyword is consumed only when followed by white space.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning

/-! ## Comments and white space -/

/-- Rest after the closing `*/`; everything when unterminated. -/
def closeComment : List Char → List Char
  | '*' :: '/' :: rest => rest
  | _ :: rest => closeComment rest
  | [] => []

/-- `TrySkipComment`. -/
def trySkipComment : List Char → Option (List Char)
  | '/' :: '*' :: rest => some (closeComment rest)
  | _ => none

theorem close_comment_length_le (l : List Char) : (closeComment l).length ≤ l.length := by
  induction l with
  | nil => simp [closeComment]
  | cons c cs ih =>
    match c, cs with
    | '*', '/' :: rest => simp [closeComment]; omega
    | '*', [] => simp [closeComment]
    | c, cs' => unfold closeComment; split <;> simp_all <;> omega

theorem closed_comment_skipped : trySkipComment "/* a */b".toList = some ['b'] := by decide
theorem unterminated_comment_consumes_rest : trySkipComment "/* abc".toList = some [] := by decide
theorem single_slash_not_comment : trySkipComment "/a".toList = none := by decide

/-- `SkipWhitespaceAndComments` (fuel bounds the loop). -/
def skipWsComments : Nat → List Char → List Char
  | 0, l => l
  | _ + 1, [] => []
  | n + 1, c :: cs =>
    if c.isWhitespace then skipWsComments n cs
    else match trySkipComment (c :: cs) with
      | some r => skipWsComments n r
      | none => c :: cs

theorem skips_mixed_whitespace_and_comments :
    skipWsComments 20 "  /*x*/ /**/a b".toList = "a b".toList := by decide
theorem stops_at_content (n : Nat) (cs : List Char) : skipWsComments (n + 1) ('a' :: cs) = 'a' :: cs := by
  simp [skipWsComments, trySkipComment]

/-! ## Quoted values -/

def readQuotedBody (d : Char) : List Char → List Char → Option (List Char × List Char)
  | [], _ => none
  | ['\\'], _ => none
  | '\\' :: c :: rest, acc => readQuotedBody d rest (acc ++ [c])
  | c :: rest, acc => if c = d then some (acc, rest) else readQuotedBody d rest (acc ++ [c])

/-- `TryReadQuotedValue`: the value without delimiters and escapes, and the rest. -/
def readQuoted (d : Char) : List Char → Option (List Char × List Char)
  | c :: rest => if c = d then readQuotedBody d rest [] else none
  | [] => none

theorem quoted_value_read : readQuoted '"' "\"a.css\";".toList = some ("a.css".toList, [';']) := by decide
theorem escaped_delimiter_kept :
    readQuoted '"' "\"a\\\"b\"x".toList = some ("a\"b".toList, ['x']) := by decide
theorem unterminated_quote_invalid : readQuoted '\'' "'abc".toList = none := by decide
theorem trailing_backslash_invalid : readQuoted '\'' "'abc\\".toList = none := by decide
theorem wrong_delimiter_invalid : readQuoted '"' "'a'".toList = none := by decide

/-! ## `@import` targets -/

def isIdentChar (c : Char) : Bool := c.isAlphanum || c = '-' || c = '_'

def trimStart (l : List Char) : List Char := l.dropWhile Char.isWhitespace
def trimEnd (l : List Char) : List Char := (l.reverse.dropWhile Char.isWhitespace).reverse
def trim (l : List Char) : List Char := trimEnd (trimStart l)

/-- `url` keyword, case-insensitive. -/
def urlKeyword : List Char → Option (List Char)
  | u :: r :: l :: rest =>
    if u.toLower = 'u' ∧ r.toLower = 'r' ∧ l.toLower = 'l' then some rest else none
  | _ => none

/-- Unquoted `url(` body up to `)`, skipping comments. -/
def readUnquoted : Nat → List Char → List Char → List Char × List Char
  | 0, l, acc => (acc, l)
  | _ + 1, [], acc => (acc, [])
  | n + 1, c :: rest, acc =>
    if c = ')' then (acc, c :: rest)
    else match trySkipComment (c :: rest) with
      | some r => readUnquoted n r acc
      | none => readUnquoted n rest (acc ++ [c])

def urlBody (fuel : Nat) (afterKw : List Char) : Option (List Char × List Char) :=
  match skipWsComments fuel afterKw with
  | '(' :: r =>
    match skipWsComments fuel r with
    | [] => none
    | d :: r' =>
      let res : Option (List Char × List Char) :=
        if d = '\'' ∨ d = '"' then readQuoted d (d :: r')
        else let p := readUnquoted fuel (d :: r') []; some (trim p.1, p.2)
      match res with
      | none => none
      | some (href, rest) =>
        match skipWsComments fuel rest with
        | ')' :: after => if href.all Char.isWhitespace then none else some (href, after)
        | _ => none
  | _ => none

/-- `TryReadImportHref`. -/
def readImportHref (fuel : Nat) : List Char → Option (List Char × List Char)
  | [] => none
  | c :: rest =>
    if c = '\'' ∨ c = '"' then readQuoted c (c :: rest)
    else match urlKeyword (c :: rest) with
      | none => none
      | some afterKw =>
        match afterKw with
        | b :: _ => if isIdentChar b then none else urlBody fuel afterKw
        | [] => urlBody fuel afterKw

theorem url_unquoted : readImportHref 40 "url(a.css)".toList = some ("a.css".toList, []) := by decide
theorem url_quoted_spaced :
    readImportHref 40 "url( 'a.css' ) x".toList = some ("a.css".toList, " x".toList) := by decide
theorem url_comment_skipped :
    readImportHref 40 "url(/*c*/a.css)".toList = some ("a.css".toList, []) := by decide
theorem url_keyword_case_insensitive :
    readImportHref 40 "URL(a)".toList = some (['a'], []) := by decide
theorem urlx_not_url : readImportHref 40 "urlx(a)".toList = none := by decide
theorem empty_url_rejected : readImportHref 40 "url(  )".toList = none := by decide
theorem unclosed_url_rejected : readImportHref 40 "url(a.css".toList = none := by decide
theorem bare_string_import :
    readImportHref 40 "\"a.css\" screen".toList = some ("a.css".toList, " screen".toList) := by decide
theorem identifier_not_import : readImportHref 40 "foo".toList = none := by decide

/-! ## Strings and blocks -/

/-- `SkipQuotedString` after the opening delimiter. -/
def skipQuotedTail (d : Char) : List Char → List Char
  | [] => []
  | ['\\'] => []
  | '\\' :: _ :: rest => skipQuotedTail d rest
  | c :: rest => if c = d then rest else skipQuotedTail d rest

theorem skip_escaped_delimiter : skipQuotedTail '"' "a\\\"b\"c".toList = ['c'] := by decide
theorem skip_unterminated_string : skipQuotedTail '"' "abc".toList = [] := by decide

/-- `SkipBlock` from inside a block of depth `d`. -/
def skipBlock : Nat → Nat → List Char → List Char
  | 0, _, l => l
  | _, 0, l => l
  | _ + 1, _ + 1, [] => []
  | n + 1, d + 1, c :: cs =>
    match trySkipComment (c :: cs) with
    | some r => skipBlock n (d + 1) r
    | none =>
      if c = '\'' ∨ c = '"' then skipBlock n (d + 1) (skipQuotedTail c cs)
      else if c = '{' then skipBlock n (d + 2) cs
      else if c = '}' then skipBlock n d cs
      else skipBlock n (d + 1) cs

theorem nested_block_skipped : skipBlock 50 1 "a{b}c}rest".toList = "rest".toList := by decide
theorem brace_in_string_ignored : skipBlock 50 1 "'}'}x".toList = ['x'] := by decide
theorem brace_in_comment_ignored : skipBlock 50 1 "/*}*/}x".toList = ['x'] := by decide
theorem unbalanced_block_consumes_rest : skipBlock 50 1 "{a}".toList = [] := by decide

/-! ## Keywords and trimming -/

/-- `ConsumeLeadingKeyword` (keyword given in lower case). -/
def consumeLeadingKeyword (kw : List Char) (v : List Char) : Option (List Char) :=
  let t := trim v
  if t.length ≤ kw.length then none
  else if (t.take kw.length).map Char.toLower = kw ∧ (t.getD kw.length 'x').isWhitespace then
    some (trimStart (t.drop kw.length))
  else none

theorem keyword_consumed :
    consumeLeadingKeyword "only".toList "  ONLY  screen".toList = some "screen".toList := by decide
theorem keyword_needs_whitespace : consumeLeadingKeyword "not".toList "nothing".toList = none := by decide
theorem bare_keyword_not_consumed : consumeLeadingKeyword "not".toList "not ".toList = none := by decide

theorem trim_start_idempotent (l : List Char) : trimStart (trimStart l) = trimStart l := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
    unfold trimStart at *
    by_cases h : c.isWhitespace = true
    · simp [List.dropWhile, h, ih]
    · simp [List.dropWhile, h]
theorem trim_end_examples : trimEnd "a b  ".toList = "a b".toList ∧ trimStart "  a b".toList = "a b".toList := by
  decide

/-- `AppendStatement`: empty statements are skipped; others are followed by a newline. -/
def appendStatement (b : List String) (stmt : String) : List String :=
  if stmt.length = 0 then b else b ++ [stmt, "\n"]

theorem empty_statement_skipped (b : List String) : appendStatement b "" = b := by simp [appendStatement]
theorem statement_appended_with_newline (b : List String) :
    appendStatement b "a{}" = b ++ ["a{}", "\n"] := by simp [appendStatement]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part04.cs"
  [ ⟨``url_unquoted, .impl, s, f, "L16-L93", ["styling.ReferencingExternalStyleSheets"], "@import url(a.css) reads a.css."⟩,
    ⟨``url_quoted_spaced, .impl, s, f, "L16-L93", [], "Quoted url() bodies may be padded with white space."⟩,
    ⟨``url_comment_skipped, .impl, s, f, "L16-L93", [], "Comments inside url( are skipped."⟩,
    ⟨``url_keyword_case_insensitive, .impl, s, f, "L16-L93", ["styling.CaseSensitivity"], "The url keyword is case-insensitive."⟩,
    ⟨``urlx_not_url, .impl, s, f, "L16-L93", [], "urlx( is not the url keyword."⟩,
    ⟨``empty_url_rejected, .impl, s, f, "L16-L93", [], "An empty url() is rejected."⟩,
    ⟨``unclosed_url_rejected, .impl, s, f, "L16-L93", [], "An unclosed url( is rejected."⟩,
    ⟨``bare_string_import, .impl, s, f, "L16-L93", [], "A bare string is an @import target."⟩,
    ⟨``identifier_not_import, .impl, s, f, "L16-L93", [], "A plain identifier is not an @import target."⟩,
    ⟨``quoted_value_read, .impl, s, f, "L95-L148", [], "A quoted value is read without its delimiters."⟩,
    ⟨``escaped_delimiter_kept, .impl, s, f, "L95-L148", [], "Escaped delimiters stay in the value."⟩,
    ⟨``unterminated_quote_invalid, .impl, s, f, "L95-L148", [], "An unterminated string is invalid."⟩,
    ⟨``trailing_backslash_invalid, .impl, s, f, "L95-L148", [], "A trailing backslash is invalid."⟩,
    ⟨``wrong_delimiter_invalid, .impl, s, f, "L95-L148", [], "The value must start with the expected delimiter."⟩,
    ⟨``empty_statement_skipped, .impl, s, f, "L150-L159", [], "Empty statements are not appended."⟩,
    ⟨``statement_appended_with_newline, .impl, s, f, "L150-L159", [], "Statements are appended with a newline."⟩,
    ⟨``skips_mixed_whitespace_and_comments, .impl, s, f, "L161-L176", [], "White space and comments are skipped together."⟩,
    ⟨``stops_at_content, .impl, s, f, "L161-L176", [], "Skipping stops at content."⟩,
    ⟨``close_comment_length_le, .impl, s, f, "L178-L199", [], "Skipping a comment never grows the input."⟩,
    ⟨``closed_comment_skipped, .impl, s, f, "L178-L199", ["styling.StylingWithCSS"], "A closed comment is skipped."⟩,
    ⟨``unterminated_comment_consumes_rest, .impl, s, f, "L178-L199", [], "An unterminated comment runs to the end."⟩,
    ⟨``single_slash_not_comment, .impl, s, f, "L178-L199", [], "A lone slash is not a comment."⟩,
    ⟨``skip_escaped_delimiter, .impl, s, f, "L201-L221", [], "Escaped delimiters do not end a skipped string."⟩,
    ⟨``skip_unterminated_string, .impl, s, f, "L201-L221", [], "An unterminated string is skipped to the end."⟩,
    ⟨``nested_block_skipped, .impl, s, f, "L223-L258", [], "Nested blocks are skipped by depth."⟩,
    ⟨``brace_in_string_ignored, .impl, s, f, "L223-L258", [], "Braces in strings do not change depth."⟩,
    ⟨``brace_in_comment_ignored, .impl, s, f, "L223-L258", [], "Braces in comments do not change depth."⟩,
    ⟨``unbalanced_block_consumes_rest, .impl, s, f, "L223-L258", [], "An unbalanced block consumes the rest."⟩,
    ⟨``keyword_consumed, .impl, s, f, "L260-L272", ["attribute.media"], "A leading keyword is consumed case-insensitively."⟩,
    ⟨``keyword_needs_whitespace, .impl, s, f, "L260-L272", [], "A keyword prefix of a longer word is not consumed."⟩,
    ⟨``bare_keyword_not_consumed, .impl, s, f, "L260-L272", [], "A keyword with nothing after it is not consumed."⟩,
    ⟨``trim_start_idempotent, .impl, s, f, "L279-L288", [], "Trimming the start is idempotent."⟩,
    ⟨``trim_end_examples, .impl, s, f, "L290-L299", [], "Trailing white space is trimmed."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning

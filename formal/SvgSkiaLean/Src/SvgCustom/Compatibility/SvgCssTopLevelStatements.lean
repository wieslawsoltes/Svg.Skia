import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part03.cs — top-level statements

  * Statements end at a top-level `;`, after a balanced `{…}` block, or at the end of the text;
    semicolons inside parentheses, strings and comments do not end a statement.
  * At-rule keywords are case-insensitive and must end at a non-identifier character.
  * `@import` (CSS Cascade 4 §6.1) is honoured only in the leading section — before any rule other
    than `@charset` — and only when terminated by `;` or the end of the text; later imports are
    dropped, and imported sheets are expanded in place.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssTopLevelStatements

open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning

inductive Term | semicolon | block | eof
  deriving DecidableEq

/-- `TryReadNextTopLevelStatement` (after leading white space): content, terminator, rest. -/
def readStatement : Nat → Nat → List Char → List Char → List Char × Term × List Char
  | 0, _, acc, rest => (acc, .eof, rest)
  | _ + 1, _, acc, [] => (acc, .eof, [])
  | n + 1, d, acc, c :: cs =>
    match trySkipComment (c :: cs) with
    | some r => readStatement n d acc r
    | none =>
      if c = '\'' ∨ c = '"' then
        let tail := skipQuotedTail c cs
        readStatement n d (acc ++ (c :: cs).take (cs.length + 1 - tail.length)) tail
      else if c = '(' then readStatement n (d + 1) (acc ++ [c]) cs
      else if c = ')' ∧ d > 0 then readStatement n (d - 1) (acc ++ [c]) cs
      else if c = ';' ∧ d = 0 then (acc, .semicolon, cs)
      else if c = '{' ∧ d = 0 then
        let rest := skipBlock (n + 1) 1 cs
        (acc ++ (c :: cs).take (cs.length + 1 - rest.length), .block, rest)
      else readStatement n d (acc ++ [c]) cs

theorem semicolon_ends_statement :
    readStatement 60 0 [] "@import 'a';b{}".toList = ("@import 'a'".toList, .semicolon, "b{}".toList) := by decide
theorem block_ends_statement :
    readStatement 60 0 [] "a{x;y}c".toList = ("a{x;y}".toList, .block, ['c']) := by decide
theorem semicolon_in_parens_kept :
    (readStatement 60 0 [] "@import url(a;b);".toList).2.1 = .semicolon ∧
      (readStatement 60 0 [] "@import url(a;b);".toList).1 = "@import url(a;b)".toList := by decide
theorem semicolon_in_string_kept :
    (readStatement 60 0 [] "@import 'a;b' x".toList).2.1 = .eof := by decide

inductive AtRule | none | importRule | charset | media | other
  deriving DecidableEq

/-- `HasAtRuleKeyword` (keyword in lower case including `@`). -/
def hasKeyword (kw stmt : List Char) : Bool :=
  (stmt.take kw.length).map Char.toLower == kw &&
    (stmt.length == kw.length || !isIdentChar (stmt.getD kw.length ' '))

/-- `GetAtRuleKind`. -/
def atRuleKind (stmt : List Char) : AtRule :=
  match stmt with
  | '@' :: _ =>
    if hasKeyword "@import".toList stmt then .importRule
    else if hasKeyword "@charset".toList stmt then .charset
    else if hasKeyword "@media".toList stmt then .media
    else .other
  | _ => .none

theorem import_kind : atRuleKind "@import url(a)".toList = .importRule := by decide
theorem import_kind_case_insensitive : atRuleKind "@IMPORT 'a'".toList = .importRule := by decide
theorem imports_is_other : atRuleKind "@imports x".toList = .other := by decide
theorem media_kind : atRuleKind "@media screen{}".toList = .media := by decide
theorem rule_not_at_rule : atRuleKind "rect{}".toList = .none := by decide
theorem empty_not_at_rule : atRuleKind [] = .none := rfl
theorem bare_keyword_matches : hasKeyword "@charset".toList "@charset".toList = true := by decide

/-- `TryParseKnownImportRule`: href and media condition. -/
def parseImport (t : Term) (afterKeyword : List Char) : Option (List Char × List Char) :=
  if t = .block then none else
  match readImportHref 80 (skipWsComments 80 afterKeyword) with
  | none => none
  | some (href, rest) => if href.all Char.isWhitespace then none else some (href, trim (skipWsComments 80 rest))

theorem import_with_media :
    parseImport .semicolon " url(a.css) screen ".toList = some ("a.css".toList, "screen".toList) := by decide
theorem import_at_eof : parseImport .eof " 'a.css'".toList = some ("a.css".toList, []) := by decide
theorem block_import_rejected (a : List Char) : parseImport .block a = none := by simp [parseImport]
theorem empty_import_rejected : parseImport .semicolon " ''".toList = none := by decide

inductive Stmt | imp (id : Nat) | charset | rule (s : String)
  deriving DecidableEq

/-- `AppendExpandedStyles`: imports in the leading section are replaced by their expansion. -/
def expand (load : Nat → Option (List String)) : Bool → List Stmt → List String
  | _, [] => []
  | true, .imp i :: r => (load i).getD [] ++ expand load true r
  | false, .imp _ :: r => expand load false r
  | lead, .charset :: r => "@charset" :: expand load lead r
  | _, .rule s :: r => s :: expand load false r

theorem late_import_dropped (load : Nat → Option (List String)) :
    expand load true [.rule "a{}", .imp 0] = ["a{}"] := by simp [expand]
theorem charset_keeps_import_section :
    expand (fun _ => some ["b{}"]) true [.charset, .imp 0, .rule "a{}"] = ["@charset", "b{}", "a{}"] := by
  simp [expand]
theorem imported_rules_first :
    expand (fun _ => some ["b{}"]) true [.imp 0, .rule "a{}"] = ["b{}", "a{}"] := by simp [expand]
theorem unloadable_import_skipped (load : Nat → Option (List String)) (h : load 0 = none) :
    expand load true [.imp 0, .rule "a{}"] = ["a{}"] := by simp [expand, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part03.cs"
  [ ⟨``late_import_dropped, .impl, s, f, "L16-L72", ["styling.ReferencingExternalStyleSheets"], "@import after a rule is ignored."⟩,
    ⟨``charset_keeps_import_section, .impl, s, f, "L16-L72", [], "@charset does not end the import section."⟩,
    ⟨``imported_rules_first, .impl, s, f, "L16-L72", ["styling.Inheritance"], "Imported rules precede the importing sheet's rules."⟩,
    ⟨``unloadable_import_skipped, .impl, s, f, "L16-L72", [], "Unloadable imports contribute nothing."⟩,
    ⟨``semicolon_ends_statement, .impl, s, f, "L406-L464", ["styling.StylingWithCSS"], "A top-level ; ends a statement."⟩,
    ⟨``block_ends_statement, .impl, s, f, "L406-L464", [], "A balanced block ends a statement."⟩,
    ⟨``semicolon_in_parens_kept, .impl, s, f, "L406-L464", [], "Semicolons inside parentheses do not end a statement."⟩,
    ⟨``semicolon_in_string_kept, .impl, s, f, "L406-L464", [], "Semicolons inside strings do not end a statement."⟩,
    ⟨``import_kind, .impl, s, f, "L466-L490", [], "@import statements are recognised."⟩,
    ⟨``imports_is_other, .impl, s, f, "L466-L490", [], "@imports is a different at-rule."⟩,
    ⟨``media_kind, .impl, s, f, "L466-L490", ["attribute.media"], "@media statements are recognised."⟩,
    ⟨``rule_not_at_rule, .impl, s, f, "L466-L490", [], "Style rules are not at-rules."⟩,
    ⟨``empty_not_at_rule, .impl, s, f, "L466-L490", [], "Empty statements are not at-rules."⟩,
    ⟨``import_kind_case_insensitive, .impl, s, f, "L492-L500", ["styling.CaseSensitivity"], "At-rule keywords are case-insensitive."⟩,
    ⟨``bare_keyword_matches, .impl, s, f, "L492-L500", [], "A keyword alone matches."⟩,
    ⟨``import_with_media, .impl, s, f, "L502-L525", ["attribute.media"], "@import reads the href and media list."⟩,
    ⟨``import_at_eof, .impl, s, f, "L502-L525", [], "An @import at the end of the text is accepted."⟩,
    ⟨``block_import_rejected, .impl, s, f, "L502-L525", [], "@import followed by a block is rejected."⟩,
    ⟨``empty_import_rejected, .impl, s, f, "L502-L525", [], "An empty @import target is rejected."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssTopLevelStatements

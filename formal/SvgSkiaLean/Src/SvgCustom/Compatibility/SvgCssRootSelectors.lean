import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part01.cs — root selectors and rules

  * `svg`/`:root` selectors with a simple suffix of `.class`, `#id` and `[attr]`/`[attr=value]`
    are matched against the outermost `svg` element (Selectors 3 §6: classes are white-space
    separated and compared case-sensitively; `~=`, `|=`, `^=`, `$=`, `*=` are left to ExCSS).
  * A suffix containing a combinator or white space outside brackets is not simple.
  * Rule parts: the selector precedes the first top-level `{`, the declarations lie between it
    and the final `}`; `@media` conditions follow the keyword.
  * Reference properties (`clip-path`, `filter`, `marker*`, `mask`) have quoted `url("…")`
    arguments unquoted; custom properties and invalid paint/metadata declarations are skipped.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssRootSelectors

open SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssImportScanning

/-- `IsSimpleSelectorSuffix`. -/
def simpleSuffix : Nat → Nat → Nat → List Char → Bool
  | 0, _, _, _ => false
  | _ + 1, p, b, [] => p == 0 && b == 0
  | n + 1, p, b, c :: cs =>
    if c = '\'' ∨ c = '"' then simpleSuffix n p b (skipQuotedTail c cs)
    else if c = '[' then simpleSuffix n p (b + 1) cs
    else if c = ']' ∧ b > 0 then simpleSuffix n p (b - 1) cs
    else if c = '(' then simpleSuffix n (p + 1) b cs
    else if c = ')' ∧ p > 0 then simpleSuffix n (p - 1) b cs
    else if (c = '>' ∨ c = '+' ∨ c = '~' ∨ c = ',' ∨ c.isWhitespace) ∧ p = 0 ∧ b = 0 then false
    else simpleSuffix n p b cs

def isSimple (l : List Char) : Bool := simpleSuffix (l.length + 1) 0 0 l

theorem class_suffix_simple : isSimple ".a.b#c".toList = true := by decide
theorem bracket_space_allowed : isSimple "[data-x='a b']".toList = true := by decide
theorem child_combinator_not_simple : isSimple ".a>rect".toList = false := by decide
theorem descendant_not_simple : isSimple ".a rect".toList = false := by decide
theorem unclosed_bracket_not_simple : isSimple "[x".toList = false := by decide

/-- `TryGetSvgRootSelectorSuffix` (root keyword lower-cased). -/
def rootSuffix (root sel : List Char) : Option (List Char) :=
  if (sel.take root.length).map Char.toLower != root then none else
  let suffix := sel.drop root.length
  match suffix with
  | [] => some []
  | c :: _ => if (c = '.' ∨ c = '#' ∨ c = '[') && isSimple suffix then some suffix else none

theorem bare_root_selector : rootSuffix "svg".toList "SVG".toList = some [] := by decide
theorem root_with_class : rootSuffix "svg".toList "svg.dark".toList = some ".dark".toList := by decide
theorem svg_prefix_not_root : rootSuffix "svg".toList "svgfoo".toList = none := by decide
theorem pseudo_suffix_not_simple : rootSuffix "svg".toList "svg:hover".toList = none := by decide

/-- `TryReadSimpleSelectorIdentifier` / `IsSimpleSelectorIdentifierCharacter`. -/
def readIdent (l : List Char) : Option (List Char × List Char) :=
  let id := l.takeWhile isIdentChar
  if id.isEmpty then none else some (id, l.drop id.length)

theorem ident_read : readIdent "dark.x".toList = some ("dark".toList, ".x".toList) := by decide
theorem empty_ident_rejected : readIdent ".x".toList = none := by decide

/-- `SvgRootHasClass`: white-space separated, case-sensitive. -/
def splitWs : List Char → List Char → List (List Char)
  | [], cur => if cur.isEmpty then [] else [cur]
  | c :: cs, cur =>
    if c.isWhitespace then (if cur.isEmpty then [] else [cur]) ++ splitWs cs [] else splitWs cs (cur ++ [c])

def hasClass (classAttr : Option (List Char)) (cls : List Char) : Bool :=
  match classAttr with
  | none => false
  | some a => (splitWs a []).any (· == cls)

theorem class_token_matches : hasClass (some " a  dark ".toList) "dark".toList = true := by decide
theorem class_case_sensitive : hasClass (some "Dark".toList) "dark".toList = false := by decide
theorem no_class_attribute (c : List Char) : hasClass none c = false := rfl

/-- `UnquoteCssAttributeValue`. -/
def unquote (v : List Char) : List Char :=
  match v with
  | q :: rest =>
    if (q = '"' ∨ q = '\'') ∧ rest.getLast? = some q then rest.dropLast else v
  | [] => []

theorem double_quotes_removed : unquote "\"a b\"".toList = "a b".toList := by decide
theorem mismatched_quotes_kept : unquote "\"a'".toList = "\"a'".toList := by decide
theorem lone_quote_kept : unquote "\"".toList = "\"".toList := by decide

/-- `TryReadAttributeSelectorContent`: name and optional value. -/
def attrContent (c : List Char) : Option (List Char × Option (List Char)) :=
  match c.span (· ≠ '=') with
  | (name, []) => if name.isEmpty then none else some (name, none)
  | (pre, _ :: post) =>
    match pre.getLast? with
    | some o => if o = '~' ∨ o = '|' ∨ o = '^' ∨ o = '$' ∨ o = '*' then none
      else let n := trim pre; if n.isEmpty then none else some (n, some (unquote (trim post)))
    | none => none

theorem presence_selector : attrContent "data-x".toList = some ("data-x".toList, none) := by decide
theorem value_selector : attrContent "x = 'a'".toList = some (['x'], some ['a']) := by decide
theorem substring_operator_deferred : attrContent "x*=a".toList = none := by decide
theorem prefix_operator_deferred : attrContent "x^=a".toList = none := by decide

/-- `TryReadAttributeSelector` from `[`: content up to the first `]` outside quotes. -/
def readAttr : Nat → Option Char → List Char → List Char → Option (List Char × Option (List Char) × List Char)
  | 0, _, _, _ => none
  | _ + 1, _, _, [] => none
  | n + 1, some q, acc, c :: cs => readAttr n (if c = q then none else some q) (acc ++ [c]) cs
  | n + 1, none, acc, c :: cs =>
    if c = '\'' ∨ c = '"' then readAttr n (some c) (acc ++ [c]) cs
    else if c = ']' then (attrContent (trim acc)).map fun p => (p.1, p.2, cs)
    else readAttr n none (acc ++ [c]) cs

theorem bracket_in_value_kept :
    readAttr 40 none [] "x=']'].a".toList = some (['x'], some [']'], ".a".toList) := by decide
theorem unclosed_attribute_rejected : readAttr 40 none [] "x=1".toList = none := by decide

inductive Simple | cls (c : List Char) | id (i : String) | attr (n : String) (v : Option String)

structure Root where
  classAttr : Option (List Char)
  id : String
  attrs : List (String × String)

/-- `SvgRootSelectorSuffixMatches`: every simple selector must hold. -/
def suffixMatches (r : Root) (parts : List Simple) : Bool :=
  parts.all fun
    | .cls c => hasClass r.classAttr c
    | .id i => r.id == i
    | .attr n v => match r.attrs.lookup n with
      | none => false
      | some actual => v.all (· == actual)

theorem empty_suffix_matches (r : Root) : suffixMatches r [] = true := rfl
theorem id_suffix : suffixMatches ⟨none, "root", []⟩ [.id "root"] = true := by decide
theorem missing_attribute_fails : suffixMatches ⟨none, "", []⟩ [.attr "x" none] = false := by decide
theorem attribute_value_exact : suffixMatches ⟨none, "", [("x", "A")]⟩ [.attr "x" (some "a")] = false := by decide

/-- `TryFindTopLevelBlockOpen`: text before the first top-level `{` and the rest. -/
def blockOpen : Nat → Nat → List Char → List Char → Option (List Char × List Char)
  | 0, _, _, _ => none
  | _ + 1, _, _, [] => none
  | n + 1, p, acc, c :: cs =>
    match trySkipComment (c :: cs) with
    | some r => blockOpen n p acc r
    | none =>
      if c = '\'' ∨ c = '"' then
        let t := skipQuotedTail c cs
        blockOpen n p (acc ++ (c :: cs).take (cs.length + 1 - t.length)) t
      else if c = '(' then blockOpen n (p + 1) (acc ++ [c]) cs
      else if c = ')' ∧ p > 0 then blockOpen n (p - 1) (acc ++ [c]) cs
      else if c = '{' ∧ p = 0 then some (acc, cs)
      else blockOpen n p (acc ++ [c]) cs

/-- `TryGetStyleRuleParts`: selector and declarations. -/
def styleRuleParts (stmt : List Char) : Option (List Char × List Char) :=
  match blockOpen (stmt.length + 1) 0 [] stmt with
  | none => none
  | some (sel, body) =>
    if body.getLast? ≠ some '}' then none
    else let s := trim sel; if s.isEmpty then none else some (s, body.dropLast)

theorem rule_split : styleRuleParts "svg.a { fill: red }".toList = some ("svg.a".toList, " fill: red ".toList) := by
  decide
theorem brace_in_attribute_value : styleRuleParts "[x='{'] {r:1}".toList = some ("[x='{']".toList, "r:1".toList) := by
  decide
theorem selectorless_rule_rejected : styleRuleParts " {r:1}".toList = none := by decide
theorem unclosed_rule_rejected : styleRuleParts "a {r:1".toList = none := by decide

/-- `TryGetMediaRuleParts` (statement after `@media`). -/
def mediaRuleParts (afterKeyword : List Char) : Option (List Char × List Char) :=
  match blockOpen (afterKeyword.length + 1) 0 [] afterKeyword with
  | none => none
  | some (cond, body) => if body.getLast? ≠ some '}' then none else some (trim cond, body.dropLast)

theorem media_rule_split : mediaRuleParts " screen {a{}}".toList = some ("screen".toList, "a{}".toList) := by decide
theorem media_without_block_rejected : mediaRuleParts " screen".toList = none := by decide

/-- `NormalizeReferenceUrl` for reference properties (value already trimmed). -/
def normalizeUrl (isReference : Bool) (v : List Char) : List Char :=
  if !isReference then v else
  match v with
  | 'u' :: 'r' :: 'l' :: '(' :: rest =>
    if v.length ≥ 8 ∧ rest.getLast? = some ')' then
      let inner := trim rest.dropLast
      let u := unquote inner
      if u.length + 2 = inner.length then "url(".toList ++ u ++ [')'] else v
    else v
  | _ => v

theorem quoted_reference_unquoted : normalizeUrl true "url('#m')".toList = "url(#m)".toList := by decide
theorem non_reference_unchanged (v : List Char) : normalizeUrl false v = v := by simp [normalizeUrl]
theorem unquoted_reference_unchanged : normalizeUrl true "url(#mask)".toList = "url(#mask)".toList := by decide

inductive Applied | skipped | added (value : List Char)
  deriving DecidableEq

/-- `ApplyDeclaration` decision. -/
def applyDecl (custom invalidPaint invalidMetadata isReference : Bool) (v : List Char) : Applied :=
  if custom || invalidPaint || invalidMetadata then .skipped else .added (normalizeUrl isReference v)

theorem custom_property_not_applied (p m r : Bool) (v : List Char) : applyDecl true p m r v = .skipped := rfl
theorem invalid_paint_not_applied (m r : Bool) (v : List Char) : applyDecl false true m r v = .skipped := rfl
theorem valid_declaration_added (v : List Char) : applyDecl false false false false v = .added v := by
  simp [applyDecl, normalizeUrl]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part01.cs"
  [ ⟨``bare_root_selector, .impl, s, f, "L16-L35", ["styling.CaseSensitivity"], "svg matches the root case-insensitively."⟩,
    ⟨``root_with_class, .impl, s, f, "L16-L35", [], "svg.class has a simple suffix."⟩,
    ⟨``svg_prefix_not_root, .impl, s, f, "L16-L35", [], "svgfoo is not the svg selector."⟩,
    ⟨``pseudo_suffix_not_simple, .impl, s, f, "L16-L35", [], "Pseudo-class suffixes are left to ExCSS."⟩,
    ⟨``class_suffix_simple, .impl, s, f, "L37-L87", [], "Class and id chains are simple."⟩,
    ⟨``bracket_space_allowed, .impl, s, f, "L37-L87", [], "White space inside brackets is allowed."⟩,
    ⟨``child_combinator_not_simple, .impl, s, f, "L37-L87", [], "Combinators are not simple."⟩,
    ⟨``descendant_not_simple, .impl, s, f, "L37-L87", [], "Descendant combinators are not simple."⟩,
    ⟨``unclosed_bracket_not_simple, .impl, s, f, "L37-L87", [], "Unclosed brackets are not simple."⟩,
    ⟨``empty_suffix_matches, .impl, s, f, "L89-L137", [], "The bare root selector matches."⟩,
    ⟨``id_suffix, .impl, s, f, "L89-L137", ["styling.StylingWithCSS"], "#id matches the root id."⟩,
    ⟨``missing_attribute_fails, .impl, s, f, "L89-L137", [], "[attr] needs the attribute."⟩,
    ⟨``attribute_value_exact, .impl, s, f, "L89-L137", [], "[attr=value] compares exactly."⟩,
    ⟨``class_token_matches, .impl, s, f, "L139-L156", ["styling.ClassAttribute"], "Class lists are white-space separated."⟩,
    ⟨``class_case_sensitive, .impl, s, f, "L139-L156", [], "Class names compare case-sensitively."⟩,
    ⟨``no_class_attribute, .impl, s, f, "L139-L156", [], "Without a class attribute no class matches."⟩,
    ⟨``ident_read, .impl, s, f, "L158-L174", [], "Identifiers stop at punctuation."⟩,
    ⟨``empty_ident_rejected, .impl, s, f, "L158-L174", [], "Empty identifiers are rejected."⟩,
    ⟨``bracket_in_value_kept, .impl, s, f, "L182-L230", [], "] inside quotes does not close the attribute selector."⟩,
    ⟨``unclosed_attribute_rejected, .impl, s, f, "L182-L230", [], "Unclosed attribute selectors are rejected."⟩,
    ⟨``presence_selector, .impl, s, f, "L232-L252", [], "[attr] tests presence."⟩,
    ⟨``value_selector, .impl, s, f, "L232-L252", [], "[attr='v'] reads a trimmed, unquoted value."⟩,
    ⟨``substring_operator_deferred, .impl, s, f, "L232-L252", [], "*= is left to ExCSS."⟩,
    ⟨``prefix_operator_deferred, .impl, s, f, "L232-L252", [], "^= is left to ExCSS."⟩,
    ⟨``double_quotes_removed, .impl, s, f, "L254-L264", [], "Matching quotes are removed."⟩,
    ⟨``mismatched_quotes_kept, .impl, s, f, "L254-L264", [], "Mismatched quotes are kept."⟩,
    ⟨``lone_quote_kept, .impl, s, f, "L254-L264", [], "A lone quote is kept."⟩,
    ⟨``custom_property_not_applied, .impl, s, f, "L266-L293", [], "Custom properties are not applied as styles."⟩,
    ⟨``invalid_paint_not_applied, .impl, s, f, "L266-L293", ["painting.SpecifyingPaint"], "Invalid paints are skipped."⟩,
    ⟨``valid_declaration_added, .impl, s, f, "L266-L293", [], "Valid declarations are added."⟩,
    ⟨``quoted_reference_unquoted, .impl, s, f, "L316-L338", ["linking.IRIforms"], "url('#m') becomes url(#m)."⟩,
    ⟨``non_reference_unchanged, .impl, s, f, "L316-L338", [], "Non-reference values are unchanged."⟩,
    ⟨``unquoted_reference_unchanged, .impl, s, f, "L316-L338", [], "Unquoted references are unchanged."⟩,
    ⟨``rule_split, .impl, s, f, "L351-L374", [], "A rule splits into selector and declarations."⟩,
    ⟨``selectorless_rule_rejected, .impl, s, f, "L351-L374", [], "Rules need a selector."⟩,
    ⟨``unclosed_rule_rejected, .impl, s, f, "L351-L374", [], "Rules need a closing brace."⟩,
    ⟨``media_rule_split, .impl, s, f, "L376-L400", ["attribute.media"], "@media splits into condition and nested CSS."⟩,
    ⟨``media_without_block_rejected, .impl, s, f, "L376-L400", [], "@media needs a block."⟩,
    ⟨``brace_in_attribute_value, .impl, s, f, "L402-L445", [], "Braces in strings do not open the block."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssRootSelectors

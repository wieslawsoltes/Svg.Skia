import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssInputGuard.cs — CSS nesting and selector limits

  Before CSS reaches the parser, untrusted style sheets (SVG 1.1 §6.2-§6.4) are checked
  against resource limits: the nesting of `(`, `[` and `{` outside comments, strings and
  escapes (a mismatched closer never pops an unrelated opener), and the number of components
  in each selector branch (commas start a new branch). Rule preludes are checked unless they
  are at-rules; at-rules other than `@font-face`, `@page`, `@counter-style` and `@property`
  are treated as grouping rules whose contents are rules again.

  Limits are parameters; strings are character lists; loops carry fuel.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssInputGuardLimits

abbrev Str := List Char

def lower (s : Str) : Str := s.map Char.toLower

/-! ## Lexical skipping (L295-L396) -/

/-- `IsNameCharacter`. -/
def isNameChar (c : Char) : Bool := c.isAlphanum || c = '-' || c = '_' || decide (c.toNat ≥ 0x80)

theorem name_chars : isNameChar 'é' = true ∧ isNameChar '-' = true ∧ isNameChar '>' = false := by decide

def isHex (c : Char) : Bool := ('0' ≤ c ∧ c ≤ '9') || ('a' ≤ c ∧ c ≤ 'f') || ('A' ≤ c ∧ c ≤ 'F')

def isEscWs (c : Char) : Bool := c = ' ' || c = '\t' || c = '\n' || c = '\r' || c.toNat = 12

/-- `SkipEscape` on the text after the backslash: up to six hex digits and one whitespace
    (CRLF counts once), or a single escaped character. Returns the remaining text. -/
def skipEscape (s : Str) : Str :=
  let hex := (s.takeWhile isHex).take 6
  if hex.isEmpty then (match s with
    | '\r' :: '\n' :: r => r
    | _ => s.drop 1)
  else
    match s.drop hex.length with
    | '\r' :: '\n' :: r => r
    | c :: r => if isEscWs c then r else c :: r
    | [] => []

theorem skip_escape_examples :
    skipEscape "41 x".toList = "x".toList ∧ skipEscape "{a".toList = "a".toList ∧ skipEscape "1234567".toList = "7".toList := by
  decide

/-- Text after the closing `*/` of a comment (or nothing when unterminated). -/
def afterComment : Str → Str
  | '*' :: '/' :: r => r
  | _ :: r => afterComment r
  | [] => []

/-- `TrySkipCommentOrString` for strings: ends at the quote or an unescaped newline. -/
def skipString (q : Char) : Nat → Str → Str
  | 0, s => s
  | _ + 1, [] => []
  | f + 1, c :: cs =>
    if c = '\\' then skipString q f (skipEscape cs)
    else if c = q || c = '\r' || c = '\n' || c.toNat = 12 then cs
    else skipString q f cs

theorem skip_comment_or_string_examples :
    afterComment "{{*/x".toList = "x".toList ∧ skipString '"' 10 "a\\\"b\"c".toList = "c".toList ∧
    skipString '"' 10 "ab\nc".toList = "c".toList := by decide

/-- `SkipWhitespaceAndComments`. -/
def skipWsComments : Nat → Str → Str
  | 0, s => s
  | _ + 1, [] => []
  | f + 1, c :: cs =>
    if c.isWhitespace then skipWsComments f cs
    else match c, cs with
      | '/', '*' :: r => skipWsComments f (afterComment r)
      | _, _ => c :: cs

theorem skip_ws_comments_example : skipWsComments 20 "  /* x */ @media".toList = "@media".toList := by decide

/-! ## Nesting (L25-L111) -/

/-- `Matches` (L106-L111). -/
def closerMatches (o c : Char) : Bool := (o = '(' && c = ')') || (o = '[' && c = ']') || (o = '{' && c = '}')

theorem matches_examples : closerMatches '{' '}' = true ∧ closerMatches '(' ']' = false := by decide

/-- Maximum nesting depth reached (`ValidateNesting` fails when it exceeds the limit). -/
def maxDepth : Nat → Str → List Char → Nat → Nat
  | 0, _, _, m => m
  | _ + 1, [], _, m => m
  | f + 1, c :: cs, st, m =>
    if c = '/' ∧ cs.head? = some '*' then maxDepth f (afterComment (cs.drop 1)) st m
    else if c = '"' ∨ c = '\'' then maxDepth f (skipString c f cs) st m
    else if c = '\\' then maxDepth f (skipEscape cs) st m
    else if c = '(' ∨ c = '[' ∨ c = '{' then maxDepth f cs (c :: st) (max m (st.length + 1))
    else if c = ')' ∨ c = ']' ∨ c = '}' then
      maxDepth f cs (match st with
        | o :: rest => if closerMatches o c then rest else st
        | [] => []) m
    else maxDepth f cs st m

def depthOf (s : Str) : Nat := maxDepth (s.length + 1) s [] 0

def validateNesting (limit : Nat) (s : Str) : Bool := decide (depthOf s ≤ limit)

theorem nesting_examples :
    depthOf "a{b{c}}".toList = 2 ∧ depthOf "'{{{'".toList = 0 ∧ depthOf "/*{{*/x".toList = 0 ∧
    depthOf "\\{x".toList = 0 ∧ depthOf "(]]]((".toList = 3 := by decide

theorem validate_nesting_limit : validateNesting 1 "a{b{c}}".toList = false ∧ validateNesting 2 "a{b{c}}".toList = true := by
  decide

/-! ## Rules and selectors (L113-L241) -/

def nonGrouping : List Str := ["font-face", "page", "counter-style", "property"].map String.toList

/-- `IsGroupingRule`: an at-rule other than the declaration-block ones. -/
def isGroupingRule (prelude : Str) : Bool :=
  match skipWsComments (prelude.length + 1) prelude with
  | '@' :: r => !nonGrouping.contains (lower (r.takeWhile isNameChar))
  | _ => false

theorem grouping_examples :
    isGroupingRule " @media screen ".toList = true ∧ isGroupingRule "@FONT-FACE".toList = false ∧
    isGroupingRule "@foo".toList = true ∧ isGroupingRule "rect".toList = false := by decide

/-- `ValidateRulePrelude`: at-rules are not selectors. -/
def preludeIsSelector (prelude : Str) : Bool :=
  match skipWsComments (prelude.length + 1) prelude with
  | [] => false
  | c :: _ => c != '@'

theorem prelude_examples : preludeIsSelector " rect".toList = true ∧ preludeIsSelector "@media x".toList = false := by decide

/-- Maximum component count over the selector branches (`ValidateSelector(string, …)`). -/
def comps : Nat → Str → Nat → Nat → Nat → Nat → Nat
  | 0, _, _, _, _, m => m
  | _ + 1, [], _, _, _, m => m
  | f + 1, c :: cs, br, par, cur, m =>
    if c = '/' ∧ cs.head? = some '*' then comps f (afterComment (cs.drop 1)) br par cur m
    else if c = '"' ∨ c = '\'' then comps f (skipString c f cs) br par cur m
    else if c = '[' then (if br = 0 then comps f cs 1 par (cur + 1) (max m (cur + 1)) else comps f cs (br + 1) par cur m)
    else if c = ']' then comps f cs (br - 1) par cur m
    else if 0 < br then comps f (if c = '\\' then skipEscape cs else cs) br par cur m
    else if c = '(' then comps f cs br (par + 1) cur m
    else if c = ')' then comps f cs br (par - 1) cur m
    else if c = ',' ∧ par = 0 then comps f cs br par 0 m
    else if c = '*' ∨ c = '&' ∨ c = '>' ∨ c = '+' ∨ c = '~' ∨ c = '|' then comps f cs br par (cur + 1) (max m (cur + 1))
    else if isNameChar c ∨ c = '\\' then
      comps f ((if c = '\\' then skipEscape cs else cs).dropWhile isNameChar) br par (cur + 1) (max m (cur + 1))
    else comps f cs br par cur m

def selectorComplexity (s : Str) : Nat := comps (s.length + 1) s 0 0 0 0

theorem selector_complexity_examples :
    selectorComplexity "g > rect".toList = 3 ∧ selectorComplexity "a, b, c".toList = 1 ∧
    selectorComplexity "rect[x='1,2']".toList = 2 ∧ selectorComplexity ":not(a, b)".toList = 3 := by decide

/-- `ValidateSelector(string)`: empty selectors are accepted without checks. -/
def validateSelector (depthLimit compLimit : Nat) (s : Str) : Bool :=
  s.isEmpty || (validateNesting depthLimit s && decide (selectorComplexity s ≤ compLimit))

theorem validate_selector_empty (d c : Nat) : validateSelector d c [] = true := rfl

/-! ## Parsed selector trees (L243-L288) -/

inductive Sel where
  | simple
  | list (branches : List Sel)
  | compound (parts : List Sel)

/-- Components per branch: a node and its compound parts count; list branches start afresh.
    Returns the maximum component count over branches. -/
def treeComponents : Nat → Sel → Nat
  | 0, _ => 0
  | _ + 1, .simple => 1
  | f + 1, .list bs => max 1 ((bs.map (treeComponents f)).foldl max 0)
  | f + 1, .compound ps => 1 + ((ps.map (treeComponents f)).foldl (· + ·) 0)

theorem tree_components_examples :
    treeComponents 5 (.compound [.simple, .simple]) = 3 ∧
    treeComponents 5 (.list [.compound [.simple, .simple], .simple]) = 3 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssInputGuard"
  let f := "src/Svg.Custom/Compatibility/SvgCssInputGuard.cs"
  let r := ["styling.StylingWithCSS"]
  [ ⟨``nesting_examples, .impl, s, f, "L25-L104", r, "Nesting ignores comments, strings, escapes."⟩,
    ⟨``validate_nesting_limit, .impl, s, f, "L25-L104", r, "Deep nesting is rejected."⟩,
    ⟨``matches_examples, .impl, s, f, "L106-L111", r, "Closers match their openers."⟩,
    ⟨``prelude_examples, .impl, s, f, "L113-L120", r, "At-rule preludes are not selectors."⟩,
    ⟨``grouping_examples, .impl, s, f, "L122-L144", r, "Unknown at-rules group rules."⟩,
    ⟨``validate_selector_empty, .impl, s, f, "L146-L155", r, "Empty selectors pass."⟩,
    ⟨``selector_complexity_examples, .impl, s, f, "L157-L241", r, "Components count per branch."⟩,
    ⟨``tree_components_examples, .impl, s, f, "L243-L288", r, "Parsed selectors count components."⟩,
    ⟨``name_chars, .impl, s, f, "L295-L298", r, "Name characters include non-ASCII."⟩,
    ⟨``skip_comment_or_string_examples, .impl, s, f, "L300-L332", r, "Bad strings end at newlines."⟩,
    ⟨``skip_ws_comments_example, .impl, s, f, "L334-L359", r, "Whitespace and comments are skipped."⟩,
    ⟨``skip_escape_examples, .impl, s, f, "L361-L396", r, "Escapes take up to six hex digits."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssInputGuardLimits

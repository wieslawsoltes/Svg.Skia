import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part03.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorPart03Depth

/-- Media query terms after the optional media type. -/
inductive Term | feat (ok : Bool) | conj | junk

/-- `TryParseMediaQuery` (fixed): every term after the first needs a preceding `and`;
    the result is whether all features match. -/
def parseMq : List Term → Bool → Bool → Bool → Option Bool
  | [], _, expects, acc => if expects then none else some acc
  | .feat m :: r, preceding, expects, acc =>
    if preceding && !expects then none else parseMq r true false (acc && m)
  | .conj :: r, preceding, _, acc => parseMq r preceding true acc
  | .junk :: _, _, _, _ => none

/-- A trailing `and` invalidates the query. -/
theorem mq_trailing_and (pre : Bool) (acc : Bool) : parseMq [.conj] pre false acc = none := by
  simp [parseMq]

/-- Two features without `and` are invalid, with or without a media type. -/
theorem mq_requires_and (a b : Bool) (hasType : Bool) :
    parseMq [.feat a, .feat b] hasType false true = none := by
  cases hasType <;> simp [parseMq]

/-- With `and`, all features must match. -/
theorem mq_and_conjunction (a b : Bool) : parseMq [.feat a, .conj, .feat b] false false true = some (a && b) := by
  cases a <;> cases b <;> simp [parseMq]

/-- `TryConsumeMediaAnd`: `and` must end at whitespace, `(` or the end. -/
def andBoundaryOk (isWs : Char → Bool) (next : Option Char) : Bool :=
  match next with
  | none => true
  | some c => isWs c || c = '('

theorem and_boundary_spec (isWs : Char → Bool) (c : Char) :
    andBoundaryOk isWs (some c) = false ↔ isWs c = false ∧ c ≠ '(' := by
  simp [andBoundaryOk]

/-- `TryReadMediaFeature` (quotes and comments aside): the text up to the matching `)`. -/
def readFeature : List Char → Nat → List Char → Option (List Char)
  | [], _, _ => none
  | c :: r, d, acc =>
    if c = '(' then readFeature r (d + 1) (acc ++ [c])
    else if c = ')' then (if d = 1 then some acc else readFeature r (d - 1) (acc ++ [c]))
    else readFeature r d (acc ++ [c])

theorem read_feature_plain (m r acc : List Char) (h : ∀ c ∈ m, c ≠ '(' ∧ c ≠ ')') :
    readFeature (m ++ ')' :: r) 1 acc = some (acc ++ m) := by
  induction m generalizing acc with
  | nil => simp [readFeature]
  | cons c t ih =>
    obtain ⟨h1, h2⟩ := h c List.mem_cons_self
    simp only [List.cons_append, readFeature, h1, ↓reduceIte, h2]
    rw [ih _ (fun x hx => h x (List.mem_cons_of_mem _ hx))]; simp

theorem read_feature_nested (r acc : List Char) :
    readFeature ('(' :: ')' :: r) 1 acc = readFeature r 1 (acc ++ ['(', ')']) := by
  simp [readFeature]

/-- `TryReadNextTopLevelStatement` (strings, comments and blocks aside). -/
inductive Term2 | semicolon | block | eof deriving DecidableEq

def readStatement : List Char → Nat → List Char → List Char × Term2
  | [], _, acc => (acc, .eof)
  | c :: r, p, acc =>
    if c = '(' then readStatement r (p + 1) (acc ++ [c])
    else if c = ')' ∧ p > 0 then readStatement r (p - 1) (acc ++ [c])
    else if c = ';' ∧ p = 0 then (acc, .semicolon)
    else if c = '{' ∧ p = 0 then (acc, .block)
    else readStatement r p (acc ++ [c])

theorem read_statement_semicolon (m r acc : List Char) (h : ∀ c ∈ m, c ≠ '(' ∧ c ≠ ')' ∧ c ≠ ';' ∧ c ≠ '{') :
    readStatement (m ++ ';' :: r) 0 acc = (acc ++ m, .semicolon) := by
  induction m generalizing acc with
  | nil => simp [readStatement]
  | cons c t ih =>
    obtain ⟨h1, h2, h3, h4⟩ := h c List.mem_cons_self
    simp only [List.cons_append, readStatement, h1, ↓reduceIte, h2, false_and, h3, h4]
    rw [ih _ (fun x hx => h x (List.mem_cons_of_mem _ hx))]; simp

theorem read_statement_parenthesized_semicolon (r acc : List Char) :
    readStatement ('(' :: ';' :: ')' :: r) 0 acc = readStatement r 0 (acc ++ ['(', ';', ')']) := by
  simp [readStatement]

/-- `HasAtRuleKeyword`: the at-keyword must not continue with an identifier character. -/
def hasKeyword (identChar : Char → Bool) (kw s : List Char) : Bool :=
  kw.isPrefixOf s && (match s.drop kw.length with | [] => true | c :: _ => !identChar c)

theorem has_keyword_whole (identChar : Char → Bool) (kw rest : List Char) (c : Char) (hc : identChar c = true) :
    hasKeyword identChar kw (kw ++ c :: rest) = false := by
  simp [hasKeyword, hc]

inductive AtRule | none | import | charset | media | other deriving DecidableEq

/-- `GetAtRuleKind`: `@import` before `@charset` before `@media`. -/
def atRuleKind (startsWithAt isImport isCharset isMedia : Bool) : AtRule :=
  if !startsWithAt then .none
  else if isImport then .import
  else if isCharset then .charset
  else if isMedia then .media
  else .other

theorem at_rule_kind_spec (a i c m : Bool) :
    (atRuleKind a i c m = .none ↔ a = false) ∧ (atRuleKind a i c m = .media ↔ a = true ∧ i = false ∧ c = false ∧ m = true) := by
  cases a <;> cases i <;> cases c <;> cases m <;> decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor.Part03"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part03.cs"
  [ ⟨``mq_requires_and, .impl, s, f, "L161-L220", [], "Media features must be joined with 'and'."⟩,
    ⟨``mq_trailing_and, .impl, s, f, "L161-L220", [], "A trailing 'and' invalidates the media query."⟩,
    ⟨``mq_and_conjunction, .impl, s, f, "L161-L220", [], "Joined media features match only when all match."⟩,
    ⟨``and_boundary_spec, .impl, s, f, "L222-L237", [], "'and' must be a whole word."⟩,
    ⟨``read_feature_plain, .impl, s, f, "L239-L291", [], "A media feature is the text up to its matching ')'."⟩,
    ⟨``read_feature_nested, .impl, s, f, "L239-L291", [], "Nested parentheses stay inside the media feature."⟩,
    ⟨``read_statement_semicolon, .impl, s, f, "L410-L468", [], "A top-level ';' ends the statement."⟩,
    ⟨``read_statement_parenthesized_semicolon, .impl, s, f, "L410-L468", [], "A ';' inside parentheses does not end the statement."⟩,
    ⟨``at_rule_kind_spec, .impl, s, f, "L470-L494", [], "At-rule kinds are classified only for statements starting with '@'."⟩,
    ⟨``has_keyword_whole, .impl, s, f, "L496-L504", [], "At-keywords must be whole words (@importx is not @import)."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorPart03Depth

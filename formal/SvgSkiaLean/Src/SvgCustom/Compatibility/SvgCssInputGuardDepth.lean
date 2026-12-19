import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgCssInputGuard.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssInputGuardDepth

/-- `Matches`. -/
def pairMatches (o c : Char) : Bool := (o = '(' ∧ c = ')') || (o = '[' ∧ c = ']') || (o = '{' ∧ c = '}')

theorem pair_matches_spec (o c : Char) :
    pairMatches o c = true ↔ (o, c) ∈ [('(', ')'), ('[', ']'), ('{', '}')] := by
  simp [pairMatches, or_assoc]

def isOpener (c : Char) : Bool := c = '(' || c = '[' || c = '{'
def isCloser (c : Char) : Bool := c = ')' || c = ']' || c = '}'

/-- One `ValidateNesting` step on the delimiter stack (top first); exceeding the depth fails. -/
def step (maxDepth : Nat) (stack : List Char) (c : Char) : Except Unit (List Char) :=
  if isOpener c then (if stack.length + 1 > maxDepth then .error () else .ok (c :: stack))
  else if isCloser c then
    match stack with
    | o :: r => if pairMatches o c then .ok r else .ok stack
    | [] => .ok []
  else .ok stack

theorem step_depth_bounded (m : Nat) (st : List Char) (c : Char) (st' : List Char)
    (hb : st.length ≤ m) (h : step m st c = .ok st') : st'.length ≤ m := by
  unfold step at h
  by_cases ho : isOpener c = true
  · simp only [ho, ↓reduceIte] at h
    by_cases hl : st.length + 1 > m
    · simp [hl] at h
    · simp only [hl, ↓reduceIte, Except.ok.injEq] at h; subst h; simp; omega
  · simp only [ho, Bool.false_eq_true, ↓reduceIte] at h
    by_cases hcl : isCloser c = true
    · simp only [hcl, ↓reduceIte] at h
      cases st with
      | nil => simp only [Except.ok.injEq] at h; subst h; simp
      | cons o t =>
        by_cases hm : pairMatches o c = true
        · simp only [hm, ↓reduceIte, Except.ok.injEq] at h; subst h; simp at hb; omega
        · simp only [hm, Bool.false_eq_true, ↓reduceIte, Except.ok.injEq] at h; subst h; exact hb
    · simp only [hcl, Bool.false_eq_true, ↓reduceIte, Except.ok.injEq] at h; subst h; exact hb

/-- A mismatched closer never pops an unrelated opener. -/
theorem step_mismatch_keeps (m : Nat) (o c : Char) (r : List Char) (hc : isCloser c = true)
    (ho : isOpener c = false) (hm : pairMatches o c = false) : step m (o :: r) c = .ok (o :: r) := by
  simp [step, hc, ho, hm]

/-- `ValidateRulePrelude`: selectors are validated unless empty or an at-rule. -/
def validatesSelector : List Char → Bool
  | [] => false
  | '@' :: _ => false
  | _ => true

theorem validates_selector_spec (l : List Char) :
    validatesSelector l = false ↔ l = [] ∨ l.head? = some '@' := by
  unfold validatesSelector
  split
  · simp
  · simp
  · rename_i h1 h2
    simp only [Bool.true_eq_false, false_iff, not_or]
    refine ⟨fun h => h1 h, fun h => ?_⟩
    rcases l with _ | ⟨x, t⟩
    · exact h1 rfl
    · simp at h; subst h; exact h2 t rfl

/-- `IsGroupingRule`: at-rules other than the four declaration-block rules group rules
    (unknown names included). -/
def isGroupingRule (isAt : Bool) (folded : String) : Bool :=
  isAt && !(folded ∈ ["font-face", "page", "counter-style", "property"])

theorem grouping_rule_spec (a : Bool) (n : String) :
    isGroupingRule a n = true ↔ a = true ∧ n ≠ "font-face" ∧ n ≠ "page" ∧ n ≠ "counter-style" ∧ n ≠ "property" := by
  cases a <;> simp [isGroupingRule]

/-- Selector tokens for the component limit. -/
inductive Tok | comma | comp | other

/-- `ValidateSelector(string)`: each top-level comma branch is limited independently. -/
def validate (limit : Nat) : List Tok → Nat → Bool
  | [], _ => true
  | .comma :: r, _ => validate limit r 0
  | .comp :: r, n => decide (n + 1 ≤ limit) && validate limit r (n + 1)
  | .other :: r, n => validate limit r n

theorem validate_branches (limit : Nat) (a b : List Tok) (n : Nat) :
    validate limit (a ++ .comma :: b) n = (validate limit a n && validate limit b 0) := by
  induction a generalizing n with
  | nil => simp [validate]
  | cons t r ih => cases t <;> simp [validate, ih, Bool.and_assoc]

/-- Selector trees for `ValidateSelector(ISelector)`. -/
inductive Sel | leaf | node (cs : List Sel)

def depthOk (maxDepth : Nat) : Nat → List Sel → Bool
  | _, [] => true
  | d, .leaf :: r => decide (d ≤ maxDepth) && depthOk maxDepth d r
  | d, .node cs :: r => decide (d ≤ maxDepth) && depthOk maxDepth (d + 1) cs && depthOk maxDepth d r

def nest : Nat → Sel
  | 0 => .leaf
  | n + 1 => .node [nest n]

/-- A selector nested `n` deep is accepted exactly when `d + n` stays within the limit. -/
theorem depth_ok_nest (maxDepth n d : Nat) : depthOk maxDepth d [nest n] = decide (d + n ≤ maxDepth) := by
  induction n generalizing d with
  | zero => simp [nest, depthOk]
  | succ k ih =>
    simp only [nest, depthOk, ih, Bool.and_true]
    by_cases h : d + 1 + k ≤ maxDepth <;> by_cases h' : d ≤ maxDepth <;> simp [h, h'] <;> (try omega)

/-- `IsNameCharacter`. -/
def isName (alnum : Char → Bool) (c : Char) : Bool := alnum c || c = '-' || c = '_' || decide (c.toNat ≥ 0x80)

theorem is_name_non_ascii (alnum : Char → Bool) (c : Char) (h : c.toNat ≥ 0x80) : isName alnum c = true := by
  simp [isName, h]

/-- String skipping after the opening quote: characters consumed before the terminator; an
    unescaped newline ends a bad string. -/
def skipStr (q : Char) : List Char → Nat
  | [] => 0
  | c :: r => if c = '\\' then min (r.length + 1) (2 + skipStr q (r.drop 1))
              else if c = q ∨ c = '\n' ∨ c = '\r' ∨ c = '\x0C' then 0
              else 1 + skipStr q r
termination_by l => l.length
decreasing_by all_goals (simp; try omega)

theorem skip_str_newline (q : Char) (r : List Char) : skipStr q ('\n' :: r) = 0 := by
  rw [skipStr]; simp

theorem skip_str_plain (q : Char) (m r : List Char) (hq : q ≠ '\\')
    (h : ∀ c ∈ m, c ≠ '\\' ∧ c ≠ q ∧ c ≠ '\n' ∧ c ≠ '\r' ∧ c ≠ '\x0C') :
    skipStr q (m ++ q :: r) = m.length := by
  induction m with
  | nil => rw [List.nil_append, skipStr]; simp [hq]
  | cons c t ih =>
    obtain ⟨h1, h2, h3, h4, h5⟩ := h c List.mem_cons_self
    rw [List.cons_append, skipStr]
    simp only [h1, ↓reduceIte, h2, h3, h4, h5, or_self, List.length_cons]
    rw [ih (fun x hx => h x (List.mem_cons_of_mem _ hx))]; omega

theorem skip_str_bounded (q : Char) : ∀ (n : Nat) (l : List Char), l.length ≤ n → skipStr q l ≤ l.length := by
  intro n
  induction n with
  | zero => intro l hl; cases l <;> simp_all [skipStr]
  | succ k ih =>
    intro l hl
    cases l with
    | nil => simp [skipStr]
    | cons c r =>
      rw [skipStr]
      simp only [List.length_cons] at hl ⊢
      split
      · omega
      · split
        · omega
        · have := ih r (by omega); omega

/-- `SkipWhitespaceAndComments` on a token list: whitespace and closed comments are skipped;
    an unterminated comment consumes the rest. -/
inductive Lex | ws | comment (closed : Bool) | other (c : Char)

def skipWs : List Lex → List Lex
  | [] => []
  | .ws :: r => skipWs r
  | .comment true :: r => skipWs r
  | .comment false :: _ => []
  | l => l

theorem skip_ws_suffix (l : List Lex) : ∃ p, l = p ++ skipWs l ∨ skipWs l = [] := by
  induction l with
  | nil => exact ⟨[], Or.inr rfl⟩
  | cons x r ih =>
    cases x with
    | ws => obtain ⟨p, h⟩ := ih; rcases h with h | h
            · exact ⟨.ws :: p, Or.inl (by simp only [skipWs]; rw [List.cons_append, ← h])⟩
            · exact ⟨[], Or.inr (by simp [skipWs, h])⟩
    | comment c =>
      cases c
      · exact ⟨[], Or.inr rfl⟩
      · obtain ⟨p, h⟩ := ih; rcases h with h | h
        · exact ⟨.comment true :: p, Or.inl (by simp only [skipWs]; rw [List.cons_append, ← h])⟩
        · exact ⟨[], Or.inr (by simp [skipWs, h])⟩
    | other c => exact ⟨[], Or.inl (by simp [skipWs])⟩

/-- `SkipEscape`: characters consumed after the backslash. -/
def hexRun (isHex : Char → Bool) : Nat → List Char → Nat
  | 0, _ => 0
  | _, [] => 0
  | k + 1, c :: r => if isHex c then 1 + hexRun isHex k r else 0

def escapeLen (isHex : Char → Bool) (isWs : Char → Bool) (l : List Char) : Nat :=
  match l with
  | [] => 0
  | c :: _ =>
    let h := hexRun isHex 6 l
    if h = 0 then (if c = '\r' ∧ l.drop 1 = '\n' :: l.drop 2 then 2 else 1)
    else h + (match l.drop h with | w :: _ => if isWs w then 1 else 0 | [] => 0)

theorem hex_run_le (isHex : Char → Bool) (k : Nat) (l : List Char) : hexRun isHex k l ≤ k := by
  induction k generalizing l with
  | zero => simp [hexRun]
  | succ n ih => cases l with
    | nil => simp [hexRun]
    | cons c r =>
      simp only [hexRun]
      split
      · have := ih r; omega
      · omega

/-- An escape consumes at most seven characters, keeping the guard linear. -/
theorem escape_len_bounded (isHex isWs : Char → Bool) (l : List Char) : escapeLen isHex isWs l ≤ 7 := by
  unfold escapeLen
  split
  · omega
  · rename_i c r
    have := hex_run_le isHex 6 (c :: r)
    simp only
    split <;> (repeat' split) <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssInputGuard"
  let f := "src/Svg.Custom/Compatibility/SvgCssInputGuard.cs"
  [ ⟨``step_depth_bounded, .impl, s, f, "L25-L104", [], "CSS nesting never exceeds the maximum depth without failing."⟩,
    ⟨``step_mismatch_keeps, .impl, s, f, "L25-L104", [], "Mismatched closers never pop an unrelated opener."⟩,
    ⟨``pair_matches_spec, .impl, s, f, "L106-L111", [], "Only (), [] and {} pairs match."⟩,
    ⟨``validates_selector_spec, .impl, s, f, "L113-L120", [], "Rule preludes are selector-checked unless empty or an at-rule."⟩,
    ⟨``grouping_rule_spec, .impl, s, f, "L122-L144", [], "Unknown at-rules are treated as grouping rules for the safety check."⟩,
    ⟨``validate_branches, .impl, s, f, "L157-L241", [], "Each top-level selector branch is limited independently."⟩,
    ⟨``depth_ok_nest, .impl, s, f, "L243-L288", [], "Selector trees are accepted exactly within the nesting limit."⟩,
    ⟨``is_name_non_ascii, .impl, s, f, "L295-L298", [], "Non-ASCII characters are CSS name characters."⟩,
    ⟨``skip_str_newline, .impl, s, f, "L300-L332", [], "An unescaped newline ends a bad string."⟩,
    ⟨``skip_str_plain, .impl, s, f, "L300-L332", [], "Plain string content is skipped up to the closing quote."⟩,
    ⟨``skip_str_bounded, .impl, s, f, "L300-L332", [], "String skipping never runs past the input."⟩,
    ⟨``skip_ws_suffix, .impl, s, f, "L334-L359", [], "Skipping whitespace and comments yields a suffix of the input."⟩,
    ⟨``escape_len_bounded, .impl, s, f, "L361-L396", [], "An escape consumes at most seven characters."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssInputGuardDepth

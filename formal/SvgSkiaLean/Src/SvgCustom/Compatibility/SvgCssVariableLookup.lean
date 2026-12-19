import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssVariableResolver.cs — custom properties and `var()`

  Custom properties (`--name`, CSS Variables 1) used by SVG style sheets (SVG 1.1 §6.4) are
  stored per element as cascade rules; the winner is decided by `!important`, then
  specificity, then source order. Lookup walks up the ancestors: `inherit`/`unset` defer to the
  parent, `initial` makes the variable invalid, a cycle is invalid. `var(--name, fallback)`
  uses the fallback (itself resolved) when the variable is missing. `var(` is found outside
  quotes and not inside a longer identifier; arguments split at the first top-level comma.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssVariableLookup

abbrev Str := List Char

def lower (s : Str) : Str := s.map Char.toLower

def trim (s : Str) : Str := ((s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

def isCustomName (n : Str) : Bool := decide (2 < n.length) && n.take 2 == "--".toList

/-! ## Rules and cascade (L22-L119, L385-L414) -/

inductive Kind where
  | value | inherit | initial
  deriving DecidableEq

/-- `GetCustomPropertyValueKind`. -/
def kindOf (v : Str) : Kind :=
  let t := lower (trim v)
  if t == "initial".toList then .initial
  else if t == "inherit".toList || t == "unset".toList then .inherit
  else .value

theorem kind_examples : kindOf " Unset ".toList = .inherit ∧ kindOf "initial".toList = .initial ∧ kindOf "red".toList = .value := by
  decide

/-- `NormalizeCustomPropertyValue`: a trailing `!important` (position given) is cut off. -/
def normalize (v : Str) (importantAt : Option Nat) : Str × Bool × Kind :=
  match importantAt with
  | some i => let n := ((v.take i).reverse.dropWhile Char.isWhitespace).reverse; (n, true, kindOf n)
  | none => (v, false, kindOf v)

theorem normalize_important : normalize "red !important".toList (some 4) = ("red".toList, true, .value) := by decide

structure Rule where
  value : Str
  kind : Kind
  specificity : Nat
  important : Bool
  order : Nat

/-- `CompareCascade`: positive when `l` wins over `r`. -/
def compare (l r : Rule) : Int :=
  if l.important != r.important then (if l.important then 1 else -1)
  else if l.specificity != r.specificity then (if l.specificity > r.specificity then 1 else -1)
  else (l.order : Int) - r.order

theorem important_beats_specificity (v : Str) (k : Kind) (o1 o2 : Nat) :
    0 < compare ⟨v, k, 0, true, o1⟩ ⟨v, k, 1000, false, o2⟩ := by simp [compare]

theorem later_wins_ties (v : Str) (k : Kind) (s : Nat) (b : Bool) : 0 < compare ⟨v, k, s, b, 2⟩ ⟨v, k, s, b, 1⟩ := by
  simp [compare]

/-- `GetWinningRule`: left fold keeping the winner. -/
def winner (first : Rule) (rest : List Rule) : Rule := rest.foldl (fun w c => if 0 < compare c w then c else w) first

theorem winner_single (r : Rule) : winner r [] = r := rfl

/-- `AddCustomProperty`: non-custom names are ignored; rules are appended in source order. -/
def addRule (n : Str) (rules : List Rule) (r : Rule) : List Rule := if isCustomName n then rules ++ [r] else rules

theorem add_rule_non_custom (rs : List Rule) (r : Rule) : addRule "fill".toList rs r = rs := by
  have : isCustomName "fill".toList = false := by decide
  simp only [addRule, this, Bool.false_eq_true, ite_false]

/-- `CreateSnapshot` / `RestoreSnapshot`: no rules give no snapshot; restoring replaces. -/
def snapshot (rules : List (Str × List Rule)) : Option (List (Str × List Rule)) := if rules.isEmpty then none else some rules

def restore (s : Option (List (Str × List Rule))) : List (Str × List Rule) := s.getD []

theorem snapshot_round_trip (rs : List (Str × List Rule)) : restore (snapshot rs) = rs := by
  unfold snapshot restore; split <;> simp_all

theorem snapshot_empty : snapshot [] = none := rfl

/-! ## Lookup through ancestors (L82-L87, L221-L265) -/

/-- Ancestor chain of winning rules (element first); `resolving` holds names being resolved. -/
def lookup (resolving : List Str) (n : Str) : List (Option Rule) → Option Str
  | [] => none
  | none :: up => lookup resolving n up
  | some r :: up =>
    if resolving.contains n then none
    else match r.kind with
      | .initial => none
      | .inherit => lookup resolving n up
      | .value => some r.value

def publicLookup (n : Str) (chain : List (Option Rule)) : Option Str := if isCustomName n then lookup [] n chain else none

theorem lookup_inherit_defers (v : Str) :
    lookup [] "--a".toList [some ⟨"x".toList, .inherit, 0, false, 0⟩, some ⟨v, .value, 0, false, 0⟩] = some v := rfl

theorem lookup_initial_invalid (c : List (Option Rule)) :
    lookup [] "--a".toList (some ⟨[], .initial, 0, false, 0⟩ :: c) = none := rfl

theorem lookup_cycle (r : Rule) (c : List (Option Rule)) : lookup ["--a".toList] "--a".toList (some r :: c) = none := by
  simp [lookup]

theorem public_lookup_requires_custom (c : List (Option Rule)) : publicLookup "fill".toList c = none := by
  have : isCustomName "fill".toList = false := by decide
  simp only [publicLookup, this, Bool.false_eq_true, ite_false]

/-! ## Scanning `var(` (L267-L383, L416-L467) -/

def isIdentChar (c : Char) : Bool := c.isAlphanum || c = '-' || c = '_'

theorem ident_chars : isIdentChar '-' = true ∧ isIdentChar '(' = false := by decide

/-- `TryFindFunctionEnd`. -/
def endAux : Str → Nat → Option Char → Bool → Int → Option Nat
  | [], _, _, _, _ => none
  | c :: cs, i, some q, esc, d =>
    if esc then endAux cs (i + 1) (some q) false d
    else if c = '\\' then endAux cs (i + 1) (some q) true d
    else endAux cs (i + 1) (if c = q then none else some q) false d
  | c :: cs, i, none, esc, d =>
    if c = '"' ∨ c = '\'' then endAux cs (i + 1) (some c) esc d
    else if c = '(' then endAux cs (i + 1) none esc (d + 1)
    else if c = ')' then (if d - 1 = 0 then some i else if d - 1 < 0 then none else endAux cs (i + 1) none esc (d - 1))
    else endAux cs (i + 1) none esc d

def functionEnd (s : Str) (o : Nat) : Option Nat := endAux (s.drop o) o none false 0

theorem function_end_quoted : functionEnd "var(--a, ')')".toList 3 = some 12 := by decide

/-- `TryFindNextVarFunction`: `(start, end)` of the first `var(` outside quotes. -/
def nextVarAux (s : Str) : Str → Nat → Option Char → Bool → Option Char → Option (Nat × Nat)
  | [], _, _, _, _ => none
  | c :: cs, i, some q, esc, _ =>
    if esc then nextVarAux s cs (i + 1) (some q) false (some c)
    else if c = '\\' then nextVarAux s cs (i + 1) (some q) true (some c)
    else nextVarAux s cs (i + 1) (if c = q then none else some q) false (some c)
  | c :: cs, i, none, esc, prev =>
    if c = '"' ∨ c = '\'' then nextVarAux s cs (i + 1) (some c) esc (some c)
    else if prev.any isIdentChar || lower ((c :: cs).take 3) != "var".toList || (c :: cs)[3]? != some '(' then
      nextVarAux s cs (i + 1) none esc (some c)
    else (functionEnd s (i + 3)).map (i, ·)

def nextVar (s : Str) : Option (Nat × Nat) := nextVarAux s s 0 none false none

theorem next_var_examples :
    nextVar "1px var(--a)".toList = some (4, 11) ∧ nextVar "xvar(--a)".toList = none ∧
    nextVar "'var(--a)'".toList = none ∧ nextVar "VAR(--b)".toList = some (0, 7) := by decide

/-- `TryFindTopLevelComma`. -/
def commaAux : Str → Nat → Option Char → Bool → Nat → Option Nat
  | [], _, _, _, _ => none
  | c :: cs, i, some q, esc, d =>
    if esc then commaAux cs (i + 1) (some q) false d
    else if c = '\\' then commaAux cs (i + 1) (some q) true d
    else commaAux cs (i + 1) (if c = q then none else some q) false d
  | c :: cs, i, none, esc, d =>
    if c = '"' ∨ c = '\'' then commaAux cs (i + 1) (some c) esc d
    else if c = '(' then commaAux cs (i + 1) none esc (d + 1)
    else if c = ')' then commaAux cs (i + 1) none esc (d - 1)
    else if c = ',' ∧ d = 0 then some i
    else commaAux cs (i + 1) none esc d

def topLevelComma (s : Str) : Option Nat := commaAux s 0 none false 0

theorem top_level_comma_examples :
    topLevelComma "--a, rgb(1,2,3)".toList = some 3 ∧ topLevelComma "--a".toList = none ∧
    topLevelComma "f(1,2)".toList = none := by decide

/-! ## var() resolution (L121-L141, L188-L219) -/

/-- `TryResolveVariableFunction` with variable lookup and fallback resolution as parameters. -/
def resolveVarFunction (lookupVar : Str → Option Str) (resolveFallback : Str → Option Str) (content : Str) : Option Str :=
  let ci := (topLevelComma content).getD content.length
  let name := trim (content.take ci)
  if !isCustomName name then none
  else match lookupVar name with
    | some v => some v
    | none => if ci ≥ content.length then none else resolveFallback (trim (content.drop (ci + 1)))

theorem var_fallback_used : resolveVarFunction (fun _ => none) some "--a, red".toList = some "red".toList := by decide

theorem var_missing_without_fallback : resolveVarFunction (fun _ => none) some "--a".toList = none := by decide

theorem var_non_custom_name : resolveVarFunction (fun _ => some []) some "a".toList = none := by decide

/-- `TryResolveValue` / `TryResolveFallbacks`: values without `var(` are left unchanged. -/
def resolveValue (core : Str → Option Str) (v : Str) : Option Str := if (nextVar v).isNone then none else core v

theorem resolve_value_plain (c : Str → Option Str) : resolveValue c "red".toList = none := by
  have : nextVar "red".toList = none := by decide
  simp only [resolveValue, this, Option.isNone_none, ite_true]

theorem resolve_fallbacks_plain (c : Str → Option Str) : resolveValue c "1px".toList = none := by
  have : nextVar "1px".toList = none := by decide
  simp only [resolveValue, this, Option.isNone_none, ite_true]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssVariableResolver"
  let f := "src/Svg.Custom/Compatibility/SvgCssVariableResolver.cs"
  let r := ["styling.StylingWithCSS"]
  [ ⟨``add_rule_non_custom, .impl, s, f, "L22-L43", r, "Only --names are stored."⟩,
    ⟨``snapshot_empty, .impl, s, f, "L50-L65", r, "No rules, no snapshot."⟩,
    ⟨``snapshot_round_trip, .impl, s, f, "L67-L80", r, "Snapshots restore the rules."⟩,
    ⟨``public_lookup_requires_custom, .impl, s, f, "L82-L87", r, "Lookups need a custom name."⟩,
    ⟨``normalize_important, .impl, s, f, "L89-L102", r, "!important is stripped."⟩,
    ⟨``kind_examples, .impl, s, f, "L104-L119", r, "unset behaves as inherit."⟩,
    ⟨``resolve_value_plain, .impl, s, f, "L121-L130", r, "Plain values are not rewritten."⟩,
    ⟨``resolve_fallbacks_plain, .impl, s, f, "L132-L141", r, "Plain fallbacks are not rewritten."⟩,
    ⟨``var_fallback_used, .impl, s, f, "L188-L219", r, "Missing variables use the fallback."⟩,
    ⟨``var_missing_without_fallback, .impl, s, f, "L188-L219", r, "Missing variables without fallback fail."⟩,
    ⟨``var_non_custom_name, .impl, s, f, "L188-L219", r, "var() needs a custom name."⟩,
    ⟨``lookup_inherit_defers, .impl, s, f, "L221-L265", ["styling.Inheritance"], "inherit defers to the parent."⟩,
    ⟨``lookup_initial_invalid, .impl, s, f, "L221-L265", r, "initial invalidates the variable."⟩,
    ⟨``lookup_cycle, .impl, s, f, "L221-L265", r, "Cycles are invalid."⟩,
    ⟨``next_var_examples, .impl, s, f, "L267-L321", r, "var( is found outside quotes."⟩,
    ⟨``function_end_quoted, .impl, s, f, "L323-L378", r, "Quoted parentheses are skipped."⟩,
    ⟨``ident_chars, .impl, s, f, "L380-L383", r, "Identifier characters."⟩,
    ⟨``winner_single, .impl, s, f, "L385-L398", r, "A single rule wins."⟩,
    ⟨``important_beats_specificity, .impl, s, f, "L400-L414", r, "!important wins first."⟩,
    ⟨``later_wins_ties, .impl, s, f, "L400-L414", r, "Later rules win ties."⟩,
    ⟨``top_level_comma_examples, .impl, s, f, "L416-L467", r, "The first top-level comma splits."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssVariableLookup

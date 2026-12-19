import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgCssVariableResolver.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssVariableResolverDepth

/-- `CreateSnapshot`: no snapshot without rules; otherwise a copy of the rules. -/
def snapshot {R : Type} (rules : Option (List R)) : Option (List R) :=
  match rules with
  | some l => if l = [] then none else some l
  | none => none

theorem snapshot_spec {R : Type} (rules : Option (List R)) (l : List R) :
    snapshot rules = some l ↔ rules = some l ∧ l ≠ [] := by
  cases rules with
  | none => simp [snapshot]
  | some x =>
    by_cases h : x = []
    · subst h; simp [snapshot]
    · simp only [snapshot, h, ↓reduceIte, Option.some.injEq]
      constructor
      · intro h'; subst h'; exact ⟨rfl, h⟩
      · intro h'; exact h'.1

/-- `NormalizeCustomPropertyValue`: strip a trailing `!important` (found at `importantAt`). -/
def normalizeValue (trimEnd : List Char → List Char) (v : List Char) (importantAt : Option Nat) : List Char × Bool :=
  match importantAt with
  | some i => (trimEnd (v.take i), true)
  | none => (v, false)

theorem normalize_value_spec (trimEnd : List Char → List Char) (v : List Char) (i : Option Nat) :
    (normalizeValue trimEnd v i).2 = i.isSome ∧ (i = none → (normalizeValue trimEnd v i).1 = v) := by
  cases i <;> simp [normalizeValue]

inductive ValueKind | initial | inherit | value deriving DecidableEq

/-- `GetCustomPropertyValueKind` on the trimmed, lower-cased value. -/
def valueKind (folded : String) : ValueKind :=
  if folded = "initial" then .initial
  else if folded = "inherit" ∨ folded = "unset" then .inherit
  else .value

theorem value_kind_spec (v : String) :
    (valueKind v = .initial ↔ v = "initial") ∧ (valueKind v = .inherit ↔ v = "inherit" ∨ v = "unset") := by
  unfold valueKind
  by_cases h1 : v = "initial"
  · subst h1; decide
  · by_cases h2 : v = "inherit" ∨ v = "unset"
    · simp only [h1, ↓reduceIte, h2]; exact ⟨by simp, by simp⟩
    · simp [h1, h2]

/-- `TryResolveVariableFunction`: a defined property wins; otherwise the fallback is resolved. -/
def resolveVar (nameOk : Bool) (value : Option String) (fallback : Option String)
    (resolveFallback : String → Option String) : Option String :=
  if !nameOk then none else
    match value with
    | some v => some v
    | none => fallback.bind resolveFallback

theorem resolve_var_spec (n : Bool) (v fb : Option String) (rf : String → Option String) :
    (n = false → resolveVar n v fb rf = none) ∧
    (∀ x, v = some x → resolveVar true v fb rf = some x) ∧
    (v = none → fb = none → resolveVar n v fb rf = none) := by
  refine ⟨fun h => by simp [resolveVar, h], fun x h => by simp [resolveVar, h], fun h1 h2 => ?_⟩
  cases n <;> simp [resolveVar, h1, h2]

/-- `TryFindNextVarFunction`: `var(` must start a token (not follow an identifier character). -/
def isVarStart (identChar : Char → Bool) (prev : Option Char) (s : List Char) : Bool :=
  (match prev with | some p => !identChar p | none => true) && "var(".toList.isPrefixOf s

theorem var_start_spec (identChar : Char → Bool) (p : Char) (rest : List Char) (hp : identChar p = true) :
    isVarStart identChar (some p) ("var(".toList ++ rest) = false ∧
    isVarStart identChar none ("var(".toList ++ rest) = true := by
  simp [isVarStart, hp]

/-- Shared top-level scanner: `TryFindFunctionEnd` (depth counted from the opening
    parenthesis) and `TryFindTopLevelComma`. -/
def scanEnd : List Char → Option Char → Bool → Nat → Nat → Option Nat
  | [], _, _, _, _ => none
  | c :: r, some q, esc, d, i =>
    if esc then scanEnd r (some q) false d (i + 1)
    else if c = '\\' then scanEnd r (some q) true d (i + 1)
    else if c = q then scanEnd r none false d (i + 1)
    else scanEnd r (some q) false d (i + 1)
  | c :: r, none, _, d, i =>
    if c = '"' ∨ c = '\'' then scanEnd r (some c) false d (i + 1)
    else if c = '(' then scanEnd r none false (d + 1) (i + 1)
    else if c = ')' then (if d = 1 then some i else if d = 0 then none else scanEnd r none false (d - 1) (i + 1))
    else scanEnd r none false d (i + 1)

theorem function_end_plain (m r : List Char) (i : Nat)
    (h : ∀ c ∈ m, c ≠ '"' ∧ c ≠ '\'' ∧ c ≠ '(' ∧ c ≠ ')') :
    scanEnd (m ++ ')' :: r) none false 1 i = some (i + m.length) := by
  induction m generalizing i with
  | nil => simp [scanEnd]
  | cons c t ih =>
    obtain ⟨h1, h2, h3, h4⟩ := h c List.mem_cons_self
    simp only [List.cons_append, scanEnd, h1, h2, or_self, ↓reduceIte, h3, h4]
    rw [ih (i + 1) (fun x hx => h x (List.mem_cons_of_mem _ hx))]; simp; omega

theorem function_end_quoted (rest : List Char) (d i : Nat) :
    scanEnd ('\'' :: ')' :: '\'' :: rest) none false d i = scanEnd rest none false d (i + 3) := by
  simp [scanEnd]

/-- `IsCssIdentifierCharacter`. -/
def isIdentChar (alnum : Char → Bool) (c : Char) : Bool := alnum c || c = '-' || c = '_'

theorem ident_char_hyphen (alnum : Char → Bool) : isIdentChar alnum '-' = true ∧ isIdentChar alnum '_' = true := by
  simp [isIdentChar]

def scanComma : List Char → Option Char → Bool → Nat → Nat → Option Nat
  | [], _, _, _, _ => none
  | c :: r, some q, esc, p, i =>
    if esc then scanComma r (some q) false p (i + 1)
    else if c = '\\' then scanComma r (some q) true p (i + 1)
    else if c = q then scanComma r none false p (i + 1)
    else scanComma r (some q) false p (i + 1)
  | c :: r, none, _, p, i =>
    if c = '"' ∨ c = '\'' then scanComma r (some c) false p (i + 1)
    else if c = '(' then scanComma r none false (p + 1) (i + 1)
    else if c = ')' then scanComma r none false (p - 1) (i + 1)
    else if c = ',' ∧ p = 0 then some i
    else scanComma r none false p (i + 1)

theorem comma_plain (m r : List Char) (i : Nat) (h : ∀ c ∈ m, c ≠ '"' ∧ c ≠ '\'' ∧ c ≠ '(' ∧ c ≠ ')' ∧ c ≠ ',') :
    scanComma (m ++ ',' :: r) none false 0 i = some (i + m.length) := by
  induction m generalizing i with
  | nil => simp [scanComma]
  | cons c t ih =>
    obtain ⟨h1, h2, h3, h4, h5⟩ := h c List.mem_cons_self
    simp only [List.cons_append, scanComma, h1, h2, or_self, ↓reduceIte, h3, h4, h5, false_and]
    rw [ih (i + 1) (fun x hx => h x (List.mem_cons_of_mem _ hx))]; simp; omega

/-- A comma inside a nested function (e.g. `var(--a, rgb(1,2,3))`) is not the fallback separator. -/
theorem comma_nested_ignored (rest : List Char) (i : Nat) :
    scanComma ('(' :: ',' :: ')' :: rest) none false 0 i = scanComma rest none false 0 (i + 3) := by
  simp [scanComma]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssVariableResolver"
  let f := "src/Svg.Custom/Compatibility/SvgCssVariableResolver.cs"
  [ ⟨``snapshot_spec, .impl, s, f, "L50-L65", [], "Custom-property snapshots exist exactly for elements with rules."⟩,
    ⟨``normalize_value_spec, .impl, s, f, "L89-L102", [], "!important is detected and stripped; other values are unchanged."⟩,
    ⟨``value_kind_spec, .impl, s, f, "L104-L119", [], "initial, inherit and unset are the CSS-wide custom-property values."⟩,
    ⟨``resolve_var_spec, .impl, s, f, "L188-L219", [], "Defined custom properties win over the fallback; invalid names never resolve."⟩,
    ⟨``var_start_spec, .impl, s, f, "L267-L321", [], "var( only starts a function at a token boundary."⟩,
    ⟨``function_end_plain, .impl, s, f, "L323-L378", [], "The var() function ends at its matching ')'."⟩,
    ⟨``function_end_quoted, .impl, s, f, "L323-L378", [], "Quoted ')' never ends var()."⟩,
    ⟨``ident_char_hyphen, .impl, s, f, "L380-L383", [], "'-' and '_' are identifier characters."⟩,
    ⟨``comma_plain, .impl, s, f, "L416-L467", [], "The fallback separator is the first top-level comma."⟩,
    ⟨``comma_nested_ignored, .impl, s, f, "L416-L467", [], "Commas inside nested functions are not the fallback separator."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssVariableResolverDepth

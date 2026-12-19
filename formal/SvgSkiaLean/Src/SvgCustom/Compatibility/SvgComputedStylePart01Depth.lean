import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgComputedStyle.Part01.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStylePart01Depth

/-- `IsValidSvgUnit` / `IsValidPositiveSvgUnit` over an abstract unit parser. -/
def validUnit {U : Type} (parse : String → Option U) (s : String) : Bool := (parse s).isSome

def validPositiveUnit (parse : String → Option Rat) (s : String) : Bool :=
  match parse s with
  | some v => decide (v > 0)
  | none => false

theorem valid_unit_spec {U : Type} (parse : String → Option U) (s : String) :
    validUnit parse s = true ↔ ∃ u, parse s = some u := by
  simp [validUnit, Option.isSome_iff_exists]

theorem valid_positive_unit_spec (parse : String → Option Rat) (s : String) :
    validPositiveUnit parse s = true ↔ ∃ v, parse s = some v ∧ 0 < v := by
  unfold validPositiveUnit
  split <;> simp_all

/-- `IsValidShapeImageThreshold`: a number in [0, 1]. -/
def validThreshold (n : Option Rat) : Bool :=
  match n with
  | some v => decide (0 ≤ v) && decide (v ≤ 1)
  | none => false

theorem valid_threshold_spec (n : Option Rat) :
    validThreshold n = true ↔ ∃ v, n = some v ∧ 0 ≤ v ∧ v ≤ 1 := by
  cases n <;> simp [validThreshold]

/-- `IsValidReferenceOrNone`. -/
theorem reference_or_none_spec (isNone isUrl : Bool) :
    (isNone || isUrl) = false ↔ isNone = false ∧ isUrl = false := by
  cases isNone <;> cases isUrl <;> decide

/-- Angle unit stripping on the reversed, lower-cased token (`grad` is tested before `rad`). -/
def stripAngleRev : List Char → List Char
  | 'g' :: 'e' :: 'd' :: r => r
  | 'd' :: 'a' :: 'r' :: 'g' :: r => r
  | 'd' :: 'a' :: 'r' :: r => r
  | 'n' :: 'r' :: 'u' :: 't' :: r => r
  | l => l

/-- `10grad` strips to `10`, never to `10g`. -/
theorem strip_grad_before_rad (m : List Char) : stripAngleRev ('d' :: 'a' :: 'r' :: 'g' :: m) = m := rfl

theorem strip_angle_units (m : List Char) :
    stripAngleRev ('g' :: 'e' :: 'd' :: m) = m ∧ stripAngleRev ('n' :: 'r' :: 'u' :: 't' :: m) = m := ⟨rfl, rfl⟩

/-- `IsValidCssDropShadowFilter`: two or three lengths and at most one colour, in any order. -/
def dropShadow : List (Bool × Bool) → Nat → Nat → Option (Nat × Nat)
  | [], l, c => some (l, c)
  | (isLen, isColor) :: r, l, c =>
    if l < 3 && isLen then dropShadow r (l + 1) c
    else if isColor && c < 1 then dropShadow r l (c + 1)
    else none

def validDropShadow (tokens : List (Bool × Bool)) : Bool :=
  decide (2 ≤ tokens.length) &&
  match dropShadow tokens 0 0 with
  | some (l, _) => decide (2 ≤ l)
  | none => false

theorem drop_shadow_bounds (ts : List (Bool × Bool)) (l c l' c' : Nat) (hl : l ≤ 3) (hc : c ≤ 1)
    (h : dropShadow ts l c = some (l', c')) : l' ≤ 3 ∧ c' ≤ 1 := by
  induction ts generalizing l c with
  | nil => simp [dropShadow] at h; omega
  | cons t r ih =>
    obtain ⟨a, b⟩ := t
    simp only [dropShadow] at h
    split at h
    · rename_i h1; simp at h1; exact ih _ _ (by omega) hc h
    · split at h
      · rename_i h2; simp at h2; exact ih _ _ hl (by omega) h
      · simp at h

theorem valid_drop_shadow_spec (ts : List (Bool × Bool)) (h : validDropShadow ts = true) :
    2 ≤ ts.length ∧ ∃ l c, dropShadow ts 0 0 = some (l, c) ∧ 2 ≤ l ∧ l ≤ 3 ∧ c ≤ 1 := by
  simp only [validDropShadow, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨h1, h2⟩ := h
  refine ⟨h1, ?_⟩
  split at h2
  · rename_i l c hd
    have := drop_shadow_bounds ts 0 0 l c (by omega) (by omega) hd
    exact ⟨l, c, hd, by simpa using h2, this.1, this.2⟩
  · simp at h2

/-- `IsValidCssHexColorWithAlpha`: `#` and four or eight hex digits. -/
def validHexAlpha (isHex : Char → Bool) : List Char → Bool
  | '#' :: ds => (ds.length == 4 || ds.length == 8) && ds.all isHex
  | _ => false

theorem valid_hex_alpha_spec (isHex : Char → Bool) (s : List Char) :
    validHexAlpha isHex s = true ↔ ∃ ds, s = '#' :: ds ∧ (ds.length = 4 ∨ ds.length = 8) ∧ ∀ d ∈ ds, isHex d = true := by
  unfold validHexAlpha
  split
  · simp
  · rename_i h
    simp only [Bool.false_eq_true, false_iff, not_exists, not_and]
    intro ds hs; exact absurd hs (h ds)

/-- `IsValidCssHslColorFunction`. -/
def validHsl (components : Option (List String)) (angle pct alpha : String → Bool) (a : String) : Bool :=
  match components with
  | some [h, s, l] => angle h && pct s && pct l && alpha a
  | _ => false

theorem valid_hsl_spec (cs : Option (List String)) (angle pct alpha : String → Bool) (a : String) :
    validHsl cs angle pct alpha a = true →
      ∃ h s l, cs = some [h, s, l] ∧ angle h = true ∧ pct s = true ∧ pct l = true ∧ alpha a = true := by
  unfold validHsl
  split
  · rename_i h s l; simp only [Bool.and_eq_true]; intro ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩; exact ⟨h, s, l, rfl, h1, h2, h3, h4⟩
  · simp

/-- `TryFindCssFunctionEnd` scanner (depth counted from the opening parenthesis). -/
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

def special (c : Char) : Bool := c = '"' || c = '\'' || c = '(' || c = ')'

/-- Plain content is skipped and the matching `)` found. -/
theorem scan_end_plain (m r : List Char) (i : Nat) (h : ∀ c ∈ m, special c = false) :
    scanEnd (m ++ ')' :: r) none false 1 i = some (i + m.length) := by
  induction m generalizing i with
  | nil => simp [scanEnd]
  | cons c t ih =>
    have hc := h c List.mem_cons_self
    simp only [special, Bool.or_eq_false_iff, decide_eq_false_iff_not] at hc
    obtain ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩ := hc
    simp only [List.cons_append, scanEnd, h1, h2, or_self, ↓reduceIte, h3, h4]
    rw [ih (i + 1) (fun x hx => h x (List.mem_cons_of_mem _ hx))]
    simp; omega

/-- A quoted `)` never closes the function. -/
theorem scan_end_skips_quoted_paren (rest : List Char) (d i : Nat) :
    scanEnd ('"' :: ')' :: '"' :: rest) none false d i = scanEnd rest none false d (i + 3) := by
  simp [scanEnd]

/-- `TrySplitCssColorComponents`: comma form (3/4 parts) or space form (3 tokens, or 3 / alpha). -/
def splitColor (commaParts tokens : List String) : Option (List String × Option String) :=
  match commaParts with
  | [a, b, c] => some ([a, b, c], none)
  | [a, b, c, al] => some ([a, b, c], some al)
  | [_] =>
    match tokens with
    | [a, b, c] => some ([a, b, c], none)
    | [a, b, c, "/", al] => some ([a, b, c], some al)
    | _ => none
  | _ => none

theorem split_color_three (cp ts : List String) (r : List String × Option String) (h : splitColor cp ts = some r) :
    r.1.length = 3 := by
  unfold splitColor at h
  split at h <;> (try split at h) <;> simp_all <;> (subst h; rfl)

/-- `SplitTopLevelCssArguments` without trimming. -/
def splitTop (sep : Char) : List Char → List Char → Nat → Option Char → List (List Char)
  | [], cur, _, _ => [cur]
  | c :: r, cur, d, some q => splitTop sep r (cur ++ [c]) d (if c = q then none else some q)
  | c :: r, cur, d, none =>
    if c = '"' ∨ c = '\'' then splitTop sep r (cur ++ [c]) d (some c)
    else if c = '(' then splitTop sep r (cur ++ [c]) (d + 1) none
    else if c = ')' ∧ d > 0 then splitTop sep r (cur ++ [c]) (d - 1) none
    else if c = sep ∧ d = 0 then cur :: splitTop sep r [] 0 none
    else splitTop sep r (cur ++ [c]) d none

theorem split_top_plain (sep : Char) (m cur : List Char) (h : ∀ c ∈ m, special c = false ∧ c ≠ sep) :
    splitTop sep m cur 0 none = [cur ++ m] := by
  induction m generalizing cur with
  | nil => simp [splitTop]
  | cons c t ih =>
    obtain ⟨hc, hs⟩ := h c List.mem_cons_self
    simp only [special, Bool.or_eq_false_iff, decide_eq_false_iff_not] at hc
    obtain ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩ := hc
    simp only [splitTop, h1, h2, or_self, ↓reduceIte, h3, h4, false_and, hs]
    rw [ih _ (fun x hx => h x (List.mem_cons_of_mem _ hx))]
    simp

theorem split_top_separates (sep : Char) (a b : List Char) (ha : ∀ c ∈ a, special c = false ∧ c ≠ sep)
    (hb : ∀ c ∈ b, special c = false ∧ c ≠ sep) (hsep : special sep = false) :
    splitTop sep (a ++ sep :: b) [] 0 none = [a, b] := by
  have key : ∀ cur, splitTop sep (a ++ sep :: b) cur 0 none = [cur ++ a, b] := by
    induction a with
    | nil =>
      intro cur
      simp only [special, Bool.or_eq_false_iff, decide_eq_false_iff_not] at hsep
      obtain ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩ := hsep
      simp only [List.nil_append, splitTop, h1, h2, or_self, ↓reduceIte, h3, h4, false_and, and_self,
        List.append_nil]
      rw [split_top_plain sep b [] hb]; simp
    | cons c t ih =>
      intro cur
      obtain ⟨hc, hs⟩ := ha c List.mem_cons_self
      simp only [special, Bool.or_eq_false_iff, decide_eq_false_iff_not] at hc
      obtain ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩ := hc
      simp only [List.cons_append, splitTop, h1, h2, or_self, ↓reduceIte, h3, h4, false_and, hs]
      rw [ih (fun x hx => ha x (List.mem_cons_of_mem _ hx))]
      simp
  simpa using key []

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle.Part01"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.Part01.cs"
  [ ⟨``valid_unit_spec, .impl, s, f, "L13-L24", [], "A value is a valid unit exactly when the unit parser accepts it."⟩,
    ⟨``valid_threshold_spec, .impl, s, f, "L39-L44", [], "shape-image-threshold accepts numbers in [0, 1]."⟩,
    ⟨``valid_positive_unit_spec, .impl, s, f, "L46-L57", [], "Positive units parse to a strictly positive value."⟩,
    ⟨``reference_or_none_spec, .impl, s, f, "L87-L90", [], "Only none or a url() reference is accepted."⟩,
    ⟨``strip_grad_before_rad, .impl, s, f, "L251-L284", [], "grad is stripped whole, never mistaken for rad."⟩,
    ⟨``strip_angle_units, .impl, s, f, "L251-L284", [], "deg and turn suffixes are stripped."⟩,
    ⟨``valid_drop_shadow_spec, .impl, s, f, "L286-L319", [], "drop-shadow takes two or three lengths and at most one colour."⟩,
    ⟨``valid_hex_alpha_spec, .impl, s, f, "L342-L363", [], "Hex colours with alpha are # plus four or eight hex digits."⟩,
    ⟨``valid_hsl_spec, .impl, s, f, "L386-L399", [], "hsl() needs an angle, two percentages and a valid alpha."⟩,
    ⟨``scan_end_plain, .impl, s, f, "L423-L479", [], "The function end is the matching top-level ')'."⟩,
    ⟨``scan_end_skips_quoted_paren, .impl, s, f, "L423-L479", [], "Quoted parentheses never close a function."⟩,
    ⟨``split_color_three, .impl, s, f, "L481-L522", [], "Colour components always split into exactly three channels."⟩,
    ⟨``split_top_plain, .impl, s, f, "L531-L577", [], "Arguments without separators stay whole."⟩,
    ⟨``split_top_separates, .impl, s, f, "L531-L577", [], "A top-level separator splits arguments."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStylePart01Depth

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part22.cs — inline-size line-break rules and guards

  The punctuation tables of `IsLineBreakAllowedAfterPunctuation`, `IsLineBreakProhibitedBefore`
  (closing punctuation, plus `IsStrictLineBreakProhibitedBefore` small kana under
  `line-break: strict`), `IsLineBreakProhibitedAfter` (opening punctuation),
  `IsCjkInlineBreakCodepoint`, `CanBreakAfterInlineSizeCodepoint`, `IsCssIdentifier`,
  `GetInlineSizeLineBreakOptions`, `HasExplicitLineBreakRun`, `CanUseInlineSizeTextOverflowLayout`,
  `CanPrepareInlineSizeTextRun`, `HasNonNoneCssTextProperty` and the finite-bounds checks. Code
  points are `Nat` scalars; `IsCombiningOrJoiningCodepoint` is an opaque predicate.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerInlineBreakRules

/-- The `IsLineBreakAllowedAfterPunctuation` table. -/
def allowedAfterTable : List Nat :=
  [0x21, 0x25, 0x29, 0x2C, 0x2E, 0x3A, 0x3B, 0x3F, 0x5D, 0x7D, 0x2019, 0x201D,
   0x3001, 0x3002, 0x3005, 0x3009, 0x300B, 0x300D, 0x300F,
   0x3011, 0x3015, 0x3017, 0x3019, 0x301B, 0x301E, 0x301F,
   0xFF01, 0xFF05, 0xFF09, 0xFF0C, 0xFF0E, 0xFF1A, 0xFF1B, 0xFF1F, 0xFF3D, 0xFF5D]

/-- The non-strict `IsLineBreakProhibitedBefore` table. -/
def prohibitedBeforeTable : List Nat :=
  [0x21, 0x25, 0x29, 0x2C, 0x2E, 0x3A, 0x3B, 0x3F, 0x5D, 0x7D, 0x2019, 0x201D,
   0x3001, 0x3002, 0x3005, 0x3009, 0x300B, 0x300D, 0x300F,
   0x3011, 0x3015, 0x3017, 0x3019, 0x301B, 0x301E, 0x301F,
   0xFF01, 0xFF05, 0xFF09, 0xFF0C, 0xFF0E, 0xFF1A, 0xFF1B, 0xFF1F, 0xFF3D, 0xFF5D]

/-- `IsLineBreakProhibitedAfter` (opening punctuation). -/
def prohibitedAfterTable : List Nat :=
  [0x28, 0x5B, 0x7B, 0x2018, 0x201C, 0x3008, 0x300A, 0x300C, 0x300E, 0x3010, 0x3014, 0x3016,
   0x3018, 0x301A, 0xFF08, 0xFF3B, 0xFF5B]

/-- `IsStrictLineBreakProhibitedBefore` (small kana). -/
def strictTable : List Nat :=
  [0x3041, 0x3043, 0x3045, 0x3047, 0x3049, 0x3063, 0x3083, 0x3085, 0x3087, 0x308E, 0x3095, 0x3096,
   0x30A1, 0x30A3, 0x30A5, 0x30A7, 0x30A9, 0x30C3, 0x30E3, 0x30E5, 0x30E7, 0x30EE, 0x30F5, 0x30F6,
   0x31F0, 0x31F1, 0x31F2, 0x31F3, 0x31F4, 0x31F5, 0x31F6, 0x31F7, 0x31F8, 0x31F9, 0x31FA, 0x31FB,
   0x31FC, 0x31FD, 0x31FE, 0x31FF, 0xFF67, 0xFF68, 0xFF69, 0xFF6A, 0xFF6B, 0xFF6C, 0xFF6D, 0xFF6E, 0xFF6F]

def prohibitedBefore (s : Nat) (strict : Bool) : Bool :=
  prohibitedBeforeTable.contains s || (strict && strictTable.contains s)

def prohibitedAfter (s : Nat) : Bool := prohibitedAfterTable.contains s

/-- A break is allowed after exactly the punctuation that may not start a line. -/
theorem allowed_after_is_closing (s : Nat) : allowedAfterTable.contains s = prohibitedBefore s false := by
  simp [prohibitedBefore, allowedAfterTable, prohibitedBeforeTable]

/-- Opening and closing punctuation are disjoint, so no code point both forbids a break before
    and after itself. -/
theorem opening_closing_disjoint (s : Nat) (strict : Bool) :
    ¬ (prohibitedBefore s strict = true ∧ prohibitedAfter s = true) := by
  have h : ∀ x ∈ prohibitedAfterTable, x ∉ prohibitedBeforeTable ∧ x ∉ strictTable := by decide
  rintro ⟨h1, h2⟩
  simp only [prohibitedAfter, List.contains_iff_mem] at h2
  have := h s h2
  simp only [prohibitedBefore, Bool.or_eq_true, List.contains_iff_mem, Bool.and_eq_true] at h1
  grind

/-- `line-break: strict` only adds prohibitions. -/
theorem strict_monotone (s : Nat) (h : prohibitedBefore s false = true) : prohibitedBefore s true = true := by
  simp_all [prohibitedBefore]

/-- `IsCjkInlineBreakCodepoint`. -/
def isCjk (s : Nat) : Bool :=
  (0x3040 ≤ s && s ≤ 0x30FF) || (0x31F0 ≤ s && s ≤ 0x31FF) || (0x3400 ≤ s && s ≤ 0x4DBF) ||
  (0x4E00 ≤ s && s ≤ 0x9FFF) || (0xAC00 ≤ s && s ≤ 0xD7AF) || (0xF900 ≤ s && s ≤ 0xFAFF) ||
  (0x20000 ≤ s && s ≤ 0x2A6DF) || (0x2A700 ≤ s && s ≤ 0x2B73F) || (0x2B740 ≤ s && s ≤ 0x2B81F) ||
  (0x2B820 ≤ s && s ≤ 0x2CEAF) || (0x2CEB0 ≤ s && s ≤ 0x2EBEF) || (0x30000 ≤ s && s ≤ 0x3134F)

/-- No ASCII or Latin-1 code point is treated as CJK; all strict small kana are CJK. -/
theorem cjk_not_latin (s : Nat) (h : s < 0x3040) : isCjk s = false := by
  simp [isCjk]; omega

theorem strict_kana_cjk : strictTable.all (fun s => isCjk s || (0xFF67 ≤ s && s ≤ 0xFF6F)) = true := by decide

/-- `CanBreakAfterInlineSizeCodepoint` (`comb` = `IsCombiningOrJoiningCodepoint`). -/
def canBreakAfter (comb : Nat → Bool) (cps : List Nat) (i : Nat) (ignore : Bool) : Bool :=
  match cps[i]? with
  | none => false
  | some cur =>
    if comb cur || (!ignore && prohibitedAfter cur) then false
    else match cps[i + 1]? with
      | none => true
      | some next => !comb next && (ignore || !prohibitedBefore next false)

/-- The end of the text is always a break opportunity after a plain character; a break is never
    allowed before a closing mark unless prohibitions are ignored. -/
theorem can_break_after_rules (comb : Nat → Bool) (cps : List Nat) (i : Nat) (hi : i + 1 = cps.length)
    (hc : comb (cps[i]'(by omega)) = false) (hp : prohibitedAfter (cps[i]'(by omega)) = false) (ig : Bool) :
    canBreakAfter comb cps i ig = true := by
  have h1 : cps[i]? = some (cps[i]'(by omega)) := by simp
  have h2 : cps[i + 1]? = none := by simp; omega
  simp [canBreakAfter, h1, h2, hc, hp]

theorem no_break_before_closing (comb : Nat → Bool) (a : Nat) (hc : comb a = false) (hp : prohibitedAfter a = false) :
    canBreakAfter comb [a, 0x29] 0 false = false := by
  simp [canBreakAfter, hc, hp, prohibitedBefore, prohibitedBeforeTable]

/-- `IsCssIdentifier` (identifiers lower-cased, value case-folded). -/
def isIdent (value : Option String) (ids : List String) : Bool :=
  match value with | some v => ids.contains v.toLower | none => false

theorem is_ident_none_and_member (ids : List String) (v : String) (h : v.toLower ∈ ids) :
    isIdent none ids = false ∧ isIdent (some v) ids = true := by
  simp [isIdent, h]

structure BreakOptions where
  overflowAnywhere : Bool
  breakAll : Bool
  keepAll : Bool
  lineAnywhere : Bool
  loose : Bool
  strict : Bool
  deriving DecidableEq, Repr

/-- `GetInlineSizeLineBreakOptions`. -/
def breakOptions (overflowWrap wordBreak lineBreak : Option String) : BreakOptions :=
  ⟨isIdent overflowWrap ["anywhere", "break-word"] || isIdent wordBreak ["break-word"],
   isIdent wordBreak ["break-all"], isIdent wordBreak ["keep-all"], isIdent lineBreak ["anywhere"],
   isIdent lineBreak ["loose"], isIdent lineBreak ["strict"]⟩

/-- The deprecated `word-break: break-word` acts as `overflow-wrap: anywhere`; `keep-all` and
    `break-all` are exclusive. -/
theorem break_options_rules (ow lb : Option String) :
    (breakOptions ow (some "break-word") lb).overflowAnywhere = true ∧
    ∀ wb, ¬ ((breakOptions ow wb lb).breakAll = true ∧ (breakOptions ow wb lb).keepAll = true) := by
  have hb : "break-word".toLower = "break-word" := by decide +kernel
  refine ⟨by simp [breakOptions, isIdent, hb], ?_⟩
  intro wb ⟨h1, h2⟩
  cases wb with
  | none => simp [breakOptions, isIdent] at h1
  | some v =>
    simp only [breakOptions, isIdent, List.contains_cons, List.contains_nil, Bool.or_false,
      beq_iff_eq] at h1 h2
    rw [h1] at h2; simp at h2

/-- `HasExplicitLineBreakRun`. -/
def hasExplicitBreak (texts : List (List Char)) : Bool := texts.any (·.contains '\n')

theorem explicit_break_iff (ts : List (List Char)) : hasExplicitBreak ts = true ↔ ∃ t ∈ ts, '\n' ∈ t := by
  simp [hasExplicitBreak]

/-- `CanUseInlineSizeTextOverflowLayout`, first guard: a wrapping root `textLength` without an
    explicit line break belongs to the wrapped textLength layout. -/
def overflowGuard (inlineLayout : Bool) (runs : Nat) (ownTextLength wraps explicitBreak : Bool) : Bool :=
  !(!inlineLayout || runs == 0 || (ownTextLength && wraps && !explicitBreak))

theorem overflow_guard_defers_text_length (r : Nat) : overflowGuard true r true true false = false := by
  simp [overflowGuard]

/-- `CanPrepareInlineSizeTextRun`, vertical case. -/
def canPrepareVertical (ownTextLength ignore spacing : Bool) : Bool := (!ownTextLength || ignore) && !spacing

theorem prepare_vertical_iff (o i s : Bool) :
    canPrepareVertical o i s = true ↔ (o = false ∨ i = true) ∧ s = false := by
  cases o <;> cases i <;> cases s <;> decide

/-- `HasNonNoneCssTextProperty` over the trimmed, lower-cased value. -/
def nonNone (v : Option String) : Bool :=
  match v with | some t => !t.isEmpty && t != "none" && t != "auto" | none => false

theorem non_none_vectors : nonNone (some "none") = false ∧ nonNone (some "auto") = false ∧
    nonNone none = false ∧ nonNone (some "circle(10px)") = true := by decide

/-- `HasFiniteVerticalBounds` / `HasFiniteHorizontalBounds` (`none` = NaN or infinite). -/
def finitePair (a b : Option Rat) : Bool := a.isSome && b.isSome

theorem finite_pair_iff (a b : Option Rat) : finitePair a b = true ↔ ∃ x y, a = some x ∧ b = some y := by
  cases a <;> cases b <;> simp [finitePair]

theorem finite_pair_symm (a b : Option Rat) : finitePair a b = finitePair b a := by
  simp [finitePair, Bool.and_comm]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part22.cs"
  [ ⟨``overflow_guard_defers_text_length, .impl, s, f, "L21-L59", ["attribute.textLength"], "A wrapping root textLength without explicit breaks is not an overflow layout."⟩,
    ⟨``explicit_break_iff, .impl, s, f, "L61-L72", [], "HasExplicitLineBreakRun finds a newline in some run."⟩,
    ⟨``break_options_rules, .impl, s, f, "L110-L123", [], "word-break: break-word acts as overflow-wrap: anywhere."⟩,
    ⟨``is_ident_none_and_member, .impl, s, f, "L125-L136", [], "CSS identifiers compare case-insensitively against the list."⟩,
    ⟨``non_none_vectors, .impl, s, f, "L270-L280", [], "HasNonNoneCssTextProperty rejects blank, none and auto."⟩,
    ⟨``can_break_after_rules, .impl, s, f, "L146-L166", [], "The end of text is a break opportunity after a plain character."⟩,
    ⟨``cjk_not_latin, .impl, s, f, "L173-L191", [], "IsCjkInlineBreakCodepoint excludes everything below U+3040."⟩,
    ⟨``allowed_after_is_closing, .impl, s, f, "L193-L204", [], "Breaks are allowed after exactly the closing punctuation."⟩,
    ⟨``strict_monotone, .impl, s, f, "L206-L217", [], "line-break: strict only adds prohibitions."⟩,
    ⟨``opening_closing_disjoint, .impl, s, f, "L219-L229", [], "Opening and closing punctuation tables are disjoint."⟩,
    ⟨``strict_kana_cjk, .impl, s, f, "L231-L243", [], "Strict small kana are CJK or halfwidth kana."⟩,
    ⟨``prepare_vertical_iff, .impl, s, f, "L250-L263", ["property.writing-mode"], "Vertical inline-size runs need no own textLength and no spacing."⟩,
    ⟨``no_break_before_closing, .impl, s, f, "L146-L166", [], "No break is allowed before a closing parenthesis."⟩,
    ⟨``finite_pair_iff, .impl, s, f, "L282-L288", [], "Finite vertical bounds need finite top and bottom."⟩,
    ⟨``finite_pair_symm, .impl, s, f, "L290-L296", [], "Finite horizontal bounds need finite left and right."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerInlineBreakRules

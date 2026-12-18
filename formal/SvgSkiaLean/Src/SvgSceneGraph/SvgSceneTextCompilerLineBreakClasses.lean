import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.LineBreaking.cs — inline-size line-break classes (UAX #14 subset)

  `GetInlineSizeLineBreakClass` (combining/ZWJ, CJK, complex context, Hangul jamo and syllables,
  regional indicators, glue, word joiners, punctuation, then the Unicode category),
  `ClassifyInlineSizeCjkLineBreakClass`, `IsInlineSizeBreakProhibitedBefore`, the pair rules
  (`IsInlineSizeAlphabeticNoBreak`, `IsInlineSizeWordInitialHyphenBreak`,
  `IsInlineSizeNumericExpressionNoBreak`, `IsInlineSizeNonEastAsianClosingToAlnumNoBreak`,
  `IsInlineSizeAlnumToNonEastAsianOpeningNoBreak`, `IsInlineSizeHangulSyllableNoBreak`,
  `IsInlineSizeRegionalIndicatorPairNoBreak`), `GetInlineSizeCodepointScalar`,
  `IsInlineSizeNumericScalar`, `IsWhitespaceScalar` and the Hangul LV/LVT syllable tests.
  Combining marks, digits, white space and Unicode categories are opaque predicates.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerLineBreakClasses

inductive LB | combining | zwj | opening | closing | closingParen | infix | exclamation | breakAfter
  | nonstarter | ideographic | complex | hangulL | hangulV | hangulT | hangulLv | hangulLvt | regional
  | glue | wordJoiner | hyphen | symbolBreakAfter | postfix | prefix | breakBefore | breakBoth | numeric
  | alphabetic | other
  deriving DecidableEq, Repr

def inR (s a b : Nat) : Bool := a ≤ s && s ≤ b

def isCjk (s : Nat) : Bool :=
  inR s 0x3040 0x30FF || inR s 0x31F0 0x31FF || inR s 0x3400 0x4DBF || inR s 0x4E00 0x9FFF ||
  inR s 0xAC00 0xD7AF || inR s 0xF900 0xFAFF || inR s 0x20000 0x2A6DF || inR s 0x2A700 0x2B73F ||
  inR s 0x2B740 0x2B81F || inR s 0x2B820 0x2CEAF || inR s 0x2CEB0 0x2EBEF || inR s 0x30000 0x3134F

def strictKana (s : Nat) : Bool :=
  s ∈ [0x3041, 0x3043, 0x3045, 0x3047, 0x3049, 0x3063, 0x3083, 0x3085, 0x3087, 0x308E, 0x3095, 0x3096,
   0x30A1, 0x30A3, 0x30A5, 0x30A7, 0x30A9, 0x30C3, 0x30E3, 0x30E5, 0x30E7, 0x30EE, 0x30F5, 0x30F6,
   0xFF67, 0xFF68, 0xFF69, 0xFF6A, 0xFF6B, 0xFF6C, 0xFF6D, 0xFF6E, 0xFF6F] || inR s 0x31F0 0x31FF

/-- `ClassifyInlineSizeCjkLineBreakClass`. -/
def cjkClass (s : Nat) : LB :=
  if s ∈ [0x3008, 0x300A, 0x300C, 0x300E, 0x3010, 0x3014, 0x3016, 0x3018, 0x301A, 0xFF08, 0xFF3B, 0xFF5B] then .opening
  else if s ∈ [0x3009, 0x300B, 0x300D, 0x300F, 0x3011, 0x3015, 0x3017, 0x3019, 0x301B, 0x301E, 0x301F, 0xFF09, 0xFF3D, 0xFF5D] then .closing
  else if s ∈ [0x3001, 0x3002, 0xFF0C, 0xFF0E] then .infix
  else if s ∈ [0xFF01, 0xFF1F, 0xFF1A, 0xFF1B] then .exclamation
  else if s ∈ [0x30FB, 0xFF65] then .breakAfter
  else if strictKana s then .nonstarter
  else .ideographic

/-- `IsInlineSizeHangulLvSyllable` / `IsInlineSizeHangulLvtSyllable`. -/
def isLv (s : Nat) : Bool := inR s 0xAC00 0xD7A3 && (s - 0xAC00) % 28 == 0
def isLvt (s : Nat) : Bool := inR s 0xAC00 0xD7A3 && (s - 0xAC00) % 28 != 0

theorem lv_lvt_partition (s : Nat) (h : 0xAC00 ≤ s ∧ s ≤ 0xD7A3) : isLv s = !isLvt s := by
  have h1 : decide (0xAC00 ≤ s) = true := by simp; omega
  have h2 : decide (s ≤ 0xD7A3) = true := by simp; omega
  simp only [isLv, isLvt, inR, h1, h2, Bool.true_and]
  generalize (s - 0xAC00) % 28 = k
  cases k <;> simp

inductive Cat | digit | openP | closeP | dashP | otherP | currency | letter | other
  deriving DecidableEq, Repr

/-- `GetInlineSizeLineBreakClass` (`comb` = combining or joining, `cat` = Unicode category). -/
def lbClass (comb : Nat → Bool) (cat : Nat → Cat) (s : Nat) : LB :=
  if comb s then (if s = 0x200D then .zwj else .combining)
  else if isCjk s || inR s 0x3000 0x303F || inR s 0xFF00 0xFFEF then cjkClass s
  else if inR s 0x0E00 0x0E7F || inR s 0x0E80 0x0EFF || inR s 0x1000 0x109F || inR s 0x1780 0x17FF then .complex
  else if inR s 0x1100 0x115F || inR s 0xA960 0xA97C then .hangulL
  else if inR s 0x1160 0x11A7 || inR s 0xD7B0 0xD7C6 then .hangulV
  else if inR s 0x11A8 0x11FF || inR s 0xD7CB 0xD7FB then .hangulT
  else if isLv s then .hangulLv
  else if isLvt s then .hangulLvt
  else if inR s 0x1F1E6 0x1F1FF then .regional
  else if s = 0xA0 ∨ s = 0x2007 ∨ s = 0x202F then .glue
  else if s = 0x2060 ∨ s = 0xFEFF then .wordJoiner
  else if s = 0x2D then .hyphen
  else if s = 0x2F then .symbolBreakAfter
  else if s ∈ [0x2C, 0x2E, 0x3A, 0x3B] then .infix
  else if s ∈ [0x21, 0x3F, 0x203C, 0x2047, 0x2048, 0x2049] then .exclamation
  else if s ∈ [0x28, 0x5B, 0x7B] then .opening
  else if s ∈ [0x29, 0x5D, 0x7D] then .closingParen
  else if s ∈ [0x25, 0xA2, 0xB0, 0x2030, 0x2031] then .postfix
  else if s ∈ [0x24, 0xA3, 0xA5, 0x20AC] then .prefix
  else if s = 0x26 ∨ s = 0x2B then .breakBefore
  else if s = 0x7C then .breakBoth
  else match cat s with
    | .digit => .numeric | .openP => .opening | .closeP => .closing | .dashP => .hyphen
    | .otherP => .breakAfter | .currency => .prefix | .letter => .alphabetic | .other => .other

/-- DEFECT: every Hangul syllable (U+AC00–U+D7A3) lies in the CJK range tested first, so it is
    classified as ideographic; the `HangulLv`/`HangulLvt` branches and the LB26/LB27 syllable
    rules that depend on them are unreachable (an LV syllable followed by a trailing jamo may
    break, contrary to UAX #14 LB27). -/
theorem defect_hangul_syllables_ideographic (comb : Nat → Bool) (cat : Nat → Cat) (s : Nat)
    (hc : comb s = false) (h : 0xAC00 ≤ s ∧ s ≤ 0xD7A3) :
    lbClass comb cat s = cjkClass s ∧ (isLv s = true ∨ isLvt s = true) := by
  have hcjk : isCjk s = true := by simp [isCjk, inR]; omega
  refine ⟨by simp [lbClass, hc, hcjk], ?_⟩
  cases hl : isLv s
  · right; have := lv_lvt_partition s h; simp_all
  · left; rfl

theorem lvt_vector : isLvt 0xAC01 = true ∧ isLv 0xAC00 = true := by decide

theorem hangul_syllable_cjk_class : cjkClass 0xAC00 = .ideographic := by decide

theorem lb_class_vectors : lbClass (fun _ => false) (fun _ => .other) 0x2D = .hyphen ∧
    lbClass (fun _ => false) (fun _ => .other) 0xA0 = .glue ∧ lbClass (fun s => s = 0x200D) (fun _ => .other) 0x200D = .zwj ∧
    lbClass (fun _ => false) (fun _ => .other) 0x3002 = .infix := by decide

/-- `IsInlineSizeBreakProhibitedBefore`. -/
def prohibitedBefore (c : LB) (strict strictKanaScalar : Bool) : Bool :=
  c ∈ [.combining, .zwj, .glue, .wordJoiner, .closing, .closingParen, .exclamation, .infix, .symbolBreakAfter, .postfix] ||
  (strict && (c = .nonstarter || strictKanaScalar))

theorem prohibited_before_nonstarter : prohibitedBefore .nonstarter false false = false ∧
    prohibitedBefore .nonstarter true false = true ∧ prohibitedBefore .glue false false = true := by decide

/-- `IsInlineSizeAlphabeticLike` and `IsInlineSizeAlphabeticNoBreak`. -/
def alphaLike (c : LB) : Bool := c = .alphabetic || c = .numeric || c = .prefix || c = .postfix

def alphaNoBreak (a b : LB) : Bool := alphaLike a && alphaLike b

theorem alpha_no_break_symm (a b : LB) : alphaNoBreak a b = alphaNoBreak b a := by
  simp [alphaNoBreak, Bool.and_comm]

/-- `IsInlineSizeWordInitialHyphenBreak` (`prev` = none at the start). -/
def wordInitialHyphen (prevStart : Bool) (prevWs prevOpening : Bool) (cur next : LB) : Bool :=
  cur = .hyphen && alphaLike next && (prevStart || prevWs || prevOpening)

theorem word_initial_hyphen_start (n : LB) (h : alphaLike n = true) (w o : Bool) :
    wordInitialHyphen true w o .hyphen n = true := by simp [wordInitialHyphen, h]

/-- `IsInlineSizeNumericExpressionNoBreak`. -/
def joiner (c : LB) : Bool := c = .infix || c = .symbolBreakAfter || c = .hyphen

def numericNoBreak (prevDigit nextDigit curSlash : Bool) (cur next : LB) : Bool :=
  (prevDigit && joiner cur && nextDigit) || (cur = .numeric && joiner next) || (curSlash && prevDigit && nextDigit)

theorem numeric_no_break_decimal : numericNoBreak true true false .infix .numeric = true ∧
    numericNoBreak false false false .numeric .infix = true ∧ numericNoBreak false false false .alphabetic .infix = false := by
  decide

/-- `IsInlineSizeNumericScalar` / `IsWhitespaceScalar` / `GetInlineSizeCodepointScalar`: the
    empty code point has scalar −1, which is neither digit nor white space. -/
def scalarOf (cp : Option Nat) : Int := match cp with | some s => s | none => -1

def numericScalar (digit : Nat → Bool) (s : Int) : Bool := if s < 0 then false else digit s.toNat
def wsScalar (ws : Nat → Bool) (s : Int) : Bool := decide (0 ≤ s) && ws s.toNat

theorem empty_scalar_neither (d w : Nat → Bool) :
    scalarOf none = -1 ∧ numericScalar d (scalarOf none) = false ∧ wsScalar w (scalarOf none) = false := by
  simp [scalarOf, numericScalar, wsScalar]

theorem numeric_scalar_digit (d : Nat → Bool) (n : Nat) : numericScalar d n = d n := by simp [numericScalar]

theorem ws_scalar_space (w : Nat → Bool) (n : Nat) : wsScalar w n = w n := by simp [wsScalar]

/-- `IsInlineSizeNonEastAsianClosingToAlnumNoBreak` / `IsInlineSizeAlnumToNonEastAsianOpeningNoBreak`. -/
def closingToAlnum (a b : LB) : Bool := a = .closingParen && alphaLike b
def alnumToOpening (a b : LB) : Bool := alphaLike a && b = .opening

theorem paren_rules : closingToAlnum .closingParen .alphabetic = true ∧ alnumToOpening .numeric .opening = true ∧
    closingToAlnum .closing .alphabetic = false := by decide

theorem paren_rules_opening : alnumToOpening .alphabetic .opening = true ∧ alnumToOpening .other .opening = false := by
  decide

/-- `IsInlineSizeHangulSyllableNoBreak` (UAX #14 LB26). -/
def hangulNoBreak (a b : LB) : Bool :=
  (a = .hangulL && (b = .hangulL || b = .hangulV || b = .hangulLv || b = .hangulLvt)) ||
  ((a = .hangulV || a = .hangulLv) && (b = .hangulV || b = .hangulT)) ||
  ((a = .hangulT || a = .hangulLvt) && b = .hangulT)

theorem hangul_jamo_sequence : hangulNoBreak .hangulL .hangulV = true ∧ hangulNoBreak .hangulV .hangulT = true ∧
    hangulNoBreak .hangulT .hangulL = false := by decide

/-- `IsInlineSizeRegionalIndicatorPairNoBreak`: no break inside a pair (odd run length so far). -/
def riNoBreak (runBefore : List Bool) : Bool := ((runBefore.takeWhile id).length + 1) % 2 == 1

theorem ri_pairs : riNoBreak [] = true ∧ riNoBreak [true] = false ∧ riNoBreak [true, true] = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.LineBreaking.cs"
  [ ⟨``empty_scalar_neither, .impl, s, f, "L58-L61", [], "The empty code point has scalar −1."⟩,
    ⟨``defect_hangul_syllables_ideographic, .impl, s, f, "L81-L208", [],
      "DEFECT: Hangul syllables are classified as CJK, so the LV/LVT line-break classes are unreachable."⟩,
    ⟨``lb_class_vectors, .impl, s, f, "L81-L208", [], "Line-break class vectors for hyphen, glue, ZWJ and ideographic full stop."⟩,
    ⟨``hangul_syllable_cjk_class, .impl, s, f, "L210-L245", [], "Hangul syllables fall through to the ideographic CJK class."⟩,
    ⟨``prohibited_before_nonstarter, .impl, s, f, "L247-L269", [], "Nonstarters prohibit a preceding break only under strict line breaking."⟩,
    ⟨``alpha_no_break_symm, .impl, s, f, "L287-L293", [], "No break between two alphanumeric classes."⟩,
    ⟨``word_initial_hyphen_start, .impl, s, f, "L309-L322", [], "A word-initial hyphen before letters allows a break."⟩,
    ⟨``numeric_no_break_decimal, .impl, s, f, "L324-L354", [], "Numeric expressions such as 1.5 are not broken."⟩,
    ⟨``numeric_scalar_digit, .impl, s, f, "L363-L371", [], "Non-negative scalars are numeric iff they are decimal digits."⟩,
    ⟨``ws_scalar_space, .impl, s, f, "L373-L376", ["text.WhiteSpace"], "Non-negative scalars are white space iff the character is."⟩,
    ⟨``paren_rules, .impl, s, f, "L386-L392", [], "No break between a closing parenthesis and an alphanumeric."⟩,
    ⟨``paren_rules_opening, .impl, s, f, "L394-L400", [], "No break between an alphanumeric and an opening parenthesis."⟩,
    ⟨``hangul_jamo_sequence, .impl, s, f, "L402-L412", [], "Hangul jamo sequences are not broken."⟩,
    ⟨``ri_pairs, .impl, s, f, "L414-L439", [], "Regional indicators break only between pairs."⟩,
    ⟨``lv_lvt_partition, .impl, s, f, "L464-L468", [], "Hangul syllables are exactly one of LV or LVT."⟩,
    ⟨``lvt_vector, .impl, s, f, "L470-L474", [], "U+AC01 is an LVT syllable."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerLineBreakClasses

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBoundaryResolver.Part01.cs — line break classes and pair rules

  `GetLineBreakClass` / `ClassifyCjkLineBreakClass` (Unicode categories are inputs),
  `IsBreakProhibitedBefore`, `IsComplexContextBreak`, `IsAlphabeticNoBreak`, `IsKeepAllBreakClass`,
  `IsWordInitialHyphenBreak`, `IsNumericExpressionNoBreak`, `IsApostropheNoBreak`, the scalar
  predicates (`IsNumericScalar`, `IsAlphabeticScalar`, `IsWhitespaceScalar`,
  `IsWhitespaceCodepoint`), `IsNonEastAsianClosingToAlnumNoBreak`,
  `IsAlnumToNonEastAsianOpeningNoBreak`, `IsRegionalIndicatorPairNoBreak`, `IsHangulLvSyllable` /
  `IsHangulLvtSyllable`, `IsCjkBreakCodepoint`, `IsStrictLineBreakProhibitedBefore`,
  `IsClusterBoundaryAroundInvisibleBreak` and `IsCodepointClusterExtender`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBoundaryClasses

inductive LB where
  | combining | zwj | ideographic | nonstarter | complex | hangulL | hangulV | hangulT | hangulLv | hangulLvt
  | regional | glue | wordJoiner | hyphen | symbolAfter | infix | exclamation | opening | closingParen
  | closing | postfix | prefix | breakBefore | breakBoth | breakAfter | numeric | alphabetic | other
  deriving DecidableEq

/-- `IsCjkBreakCodepoint` (BMP part of the table). -/
def cjk (s : Nat) : Bool :=
  (0x3040 ≤ s && s ≤ 0x30FF) || (0x31F0 ≤ s && s ≤ 0x31FF) || (0x3400 ≤ s && s ≤ 0x4DBF) ||
  (0x4E00 ≤ s && s ≤ 0x9FFF) || (0xAC00 ≤ s && s ≤ 0xD7AF) || (0xF900 ≤ s && s ≤ 0xFAFF) ||
  (0x20000 ≤ s && s ≤ 0x2A6DF)

/-- `IsStrictLineBreakProhibitedBefore` (small kana and similar). -/
def strictProhibited (s : Nat) : Bool :=
  [0x3041, 0x3043, 0x3045, 0x3047, 0x3049, 0x3063, 0x3083, 0x3085, 0x3087, 0x308E, 0x3095, 0x3096,
   0x30A1, 0x30A3, 0x30A5, 0x30A7, 0x30A9, 0x30C3, 0x30E3, 0x30E5, 0x30E7, 0x30EE, 0x30F5, 0x30F6].contains s ||
  (0x31F0 ≤ s && s ≤ 0x31FF) || (0xFF67 ≤ s && s ≤ 0xFF6F)

/-- `ClassifyCjkLineBreakClass`. -/
def classifyCjk (s : Nat) : LB :=
  if [0x3008, 0x300A, 0x300C, 0x300E, 0x3010, 0x3014, 0x3016, 0x3018, 0x301A, 0xFF08, 0xFF3B, 0xFF5B].contains s then .opening
  else if [0x3009, 0x300B, 0x300D, 0x300F, 0x3011, 0x3015, 0x3017, 0x3019, 0x301B, 0x301E, 0x301F, 0xFF09, 0xFF3D, 0xFF5D].contains s then .closing
  else if [0x3001, 0x3002, 0xFF0C, 0xFF0E].contains s then .infix
  else if [0xFF01, 0xFF1F, 0xFF1A, 0xFF1B].contains s then .exclamation
  else if s = 0x30FB || s = 0xFF65 then .breakAfter
  else if strictProhibited s then .nonstarter
  else .ideographic

/-- `IsHangulLvSyllable` / `IsHangulLvtSyllable`. -/
def hangulLv (s : Nat) : Bool := 0xAC00 ≤ s && s ≤ 0xD7A3 && (s - 0xAC00) % 28 == 0

def hangulLvt (s : Nat) : Bool := 0xAC00 ≤ s && s ≤ 0xD7A3 && (s - 0xAC00) % 28 != 0

theorem hangul_lv_lvt_disjoint (s : Nat) : !(hangulLv s && hangulLvt s) = true := by
  simp [hangulLv, hangulLvt]; intros; omega

theorem hangul_lv_vector : hangulLv 0xAC00 = true ∧ hangulLvt 0xAC01 = true ∧ hangulLv 0xAC1C = true := by decide

/-- `GetLineBreakClass` (with the Unicode category fallback as an input). -/
def lbClass (combining : Bool) (fallback : LB) (s : Nat) : LB :=
  if combining then (if s = 0x200D then .zwj else .combining)
  else if cjk s || (0x3000 ≤ s && s ≤ 0x303F) || (0xFF00 ≤ s && s ≤ 0xFFEF) then classifyCjk s
  else if (0x0E00 ≤ s && s ≤ 0x0EFF) || (0x1000 ≤ s && s ≤ 0x109F) || (0x1780 ≤ s && s ≤ 0x17FF) then .complex
  else if (0x1100 ≤ s && s ≤ 0x115F) then .hangulL
  else if (0x1160 ≤ s && s ≤ 0x11A7) then .hangulV
  else if (0x11A8 ≤ s && s ≤ 0x11FF) then .hangulT
  else if hangulLv s then .hangulLv
  else if hangulLvt s then .hangulLvt
  else if s = 0x00A0 || s = 0x2007 || s = 0x202F then .glue
  else if s = 0x2060 || s = 0xFEFF then .wordJoiner
  else if s = 0x2D then .hyphen
  else if s = 0x2F then .symbolAfter
  else if s = 0x2C || s = 0x2E || s = 0x3A || s = 0x3B then .infix
  else fallback

theorem lb_class_vectors : lbClass false .other 0x4E00 = .ideographic ∧ lbClass false .other 0x3002 = .infix ∧
    lbClass false .other 0xA0 = .glue ∧ lbClass false .other 0x2D = .hyphen ∧ lbClass true .other 0x200D = .zwj ∧
    lbClass false .other 0x0E01 = .complex := by decide

/-- DEFECT: Hangul syllables (U+AC00–U+D7A3) fall into the CJK range tested first, so the
    `HangulLv` / `HangulLvt` classes (and the Korean syllable no-break pair rules) are unreachable. -/
theorem defect_hangul_syllables_ideographic : lbClass false .other 0xAC00 = .ideographic ∧
    lbClass false .other 0xAC01 = .ideographic := by decide

theorem classify_cjk_vectors : classifyCjk 0x300C = .opening ∧ classifyCjk 0x3063 = .nonstarter ∧
    classifyCjk 0x30FB = .breakAfter := by decide

/-- `IsBreakProhibitedBefore`. -/
def prohibitedBefore (c : LB) (loose strict strictScalar : Bool) : Bool :=
  [LB.combining, .zwj, .glue, .wordJoiner, .closing, .closingParen, .exclamation, .infix, .symbolAfter, .postfix].contains c ||
  (!loose && strict && (c == .nonstarter || strictScalar))

theorem prohibited_before_closing (l s x : Bool) : prohibitedBefore .closing l s x = true := by
  cases l <;> cases s <;> cases x <;> decide

theorem prohibited_before_loose (s x : Bool) : prohibitedBefore .nonstarter true s x = false := by
  cases s <;> cases x <;> decide

/-- `IsComplexContextBreak`: without a dictionary, complex scripts do not break. -/
def complexBreak (current next : LB) (dictionary : Option Bool) : Option Bool :=
  if current != .complex && next != .complex then none else some (dictionary.getD false)

theorem complex_without_dictionary (n : LB) : complexBreak .complex n none = some false := rfl

theorem complex_not_involved : complexBreak .alphabetic .numeric (some true) = none := rfl

/-- `IsAlphabeticNoBreak` / `IsAlphabeticLike`. -/
def alphaLike (c : LB) : Bool := [LB.alphabetic, .numeric, .prefix, .postfix].contains c

def alphabeticNoBreak (a b : LB) : Bool := alphaLike a && alphaLike b

theorem alphabetic_no_break_word : alphabeticNoBreak .alphabetic .numeric = true := rfl

/-- `IsKeepAllBreakClass`. -/
def keepAll (c : LB) : Bool := [LB.ideographic, .nonstarter, .hangulL, .hangulV, .hangulT, .hangulLv, .hangulLvt].contains c

theorem keep_all_vectors : keepAll .hangulLv = true ∧ keepAll .alphabetic = false := ⟨rfl, rfl⟩

/-- `IsWordInitialHyphenBreak`: a hyphen at the start of a word keeps to the word. -/
def wordInitialHyphen (prevStart prevSpaceOrOpen : Bool) (cur next : LB) : Bool :=
  cur == .hyphen && alphaLike next && (prevStart || prevSpaceOrOpen)

theorem word_initial_hyphen_vector : wordInitialHyphen true false .hyphen .alphabetic = true := rfl

/-- `IsNumericExpressionNoBreak`: digits joined by `,` `.` `/` `-` stay together. -/
def joiner (c : LB) : Bool := c == .infix || c == .symbolAfter || c == .hyphen

def numericNoBreak (prevDigit curSlash nextDigit : Bool) (cur next : LB) : Bool :=
  (prevDigit && joiner cur && nextDigit) || (cur == .numeric && joiner next) || (curSlash && prevDigit && nextDigit)

theorem numeric_decimal_point : numericNoBreak true false true .infix .numeric = true := rfl

/-- `IsApostropheNoBreak`. -/
def apostropheNoBreak (isApostrophe prevLetter : Bool) (cur next : LB) : Bool :=
  isApostrophe && alphaLike next && prevLetter && (cur == .breakAfter || cur == .other)

theorem apostrophe_contraction : apostropheNoBreak true true .other .alphabetic = true := rfl

/-- Scalar predicates: negative scalars (missing code points) are neither digits, letters nor
    whitespace. -/
def scalarPred (category : Nat → Bool) (s : Int) : Bool := if s < 0 then false else category s.toNat

theorem numeric_scalar_missing (c : Nat → Bool) : scalarPred c (-1) = false := rfl

theorem alphabetic_scalar_missing (c : Nat → Bool) : scalarPred c (-2) = false := rfl

theorem whitespace_scalar_missing (c : Nat → Bool) : scalarPred c (-3) = false := rfl

def whitespaceCodepoint (s : String) : Bool := match s.toList with | c :: _ => c.isWhitespace | [] => false

theorem whitespace_codepoint_empty : whitespaceCodepoint "" = false := rfl

/-- Non-east-Asian bracket rules. -/
def closingToAlnum (a b : LB) : Bool := a == .closingParen && alphaLike b

def alnumToOpening (a b : LB) : Bool := alphaLike a && b == .opening

theorem closing_to_alnum_vector : closingToAlnum .closingParen .alphabetic = true := rfl

theorem alnum_to_opening_vector : alnumToOpening .numeric .opening = true := rfl

/-- `IsRegionalIndicatorPairNoBreak`: no break inside a flag (odd run so far). -/
def regionalNoBreak (current next : LB) (run : Nat) : Bool := current == .regional && next == .regional && run % 2 == 1

theorem regional_pair : regionalNoBreak .regional .regional 1 = true ∧ regionalNoBreak .regional .regional 2 = false := ⟨rfl, rfl⟩

theorem cjk_vectors : cjk 0x3042 = true ∧ cjk 0x41 = false ∧ cjk 0x20000 = true := by decide

theorem strict_prohibited_vectors : strictProhibited 0x3063 = true ∧ strictProhibited 0x3042 = false := by decide

/-- `IsClusterBoundaryAroundInvisibleBreak`: no extender on either side. -/
def aroundInvisible (prevExtender nextExtender : Bool) : Bool := !prevExtender && !nextExtender

theorem around_invisible_extender (n : Bool) : aroundInvisible true n = false := rfl

/-- `IsCodepointClusterExtender`: empty code points are not extenders. -/
def codepointExtender (extender : Nat → Bool) (s : Option Nat) : Bool := match s with | some x => extender x | none => false

theorem codepoint_extender_empty (e : Nat → Bool) : codepointExtender e none = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBoundaryResolver"
  let f := "src/Svg.SceneGraph/SvgTextBoundaryResolver.Part01.cs"
  [ ⟨``lb_class_vectors, .impl, s, f, "L10-L137", [], "Line break classes follow the explicit tables."⟩,
    ⟨``defect_hangul_syllables_ideographic, .impl, s, f, "L10-L137", [], "DEFECT: Hangul syllables are classified as ideographs, so the Hangul syllable classes are unreachable."⟩,
    ⟨``classify_cjk_vectors, .impl, s, f, "L139-L174", [], "CJK punctuation and small kana get their classes."⟩,
    ⟨``prohibited_before_closing, .impl, s, f, "L176-L203", [], "Closing punctuation never starts a line."⟩,
    ⟨``prohibited_before_loose, .impl, s, f, "L176-L203", [], "Loose line breaking allows small kana to start a line."⟩,
    ⟨``complex_without_dictionary, .impl, s, f, "L221-L242", [], "Complex scripts do not break without a dictionary."⟩,
    ⟨``complex_not_involved, .impl, s, f, "L221-L242", [], "Other scripts are not complex-context breaks."⟩,
    ⟨``alphabetic_no_break_word, .impl, s, f, "L244-L248", [], "Letters and digits do not break."⟩,
    ⟨``keep_all_vectors, .impl, s, f, "L263-L271", [], "keep-all covers CJK and Hangul."⟩,
    ⟨``word_initial_hyphen_vector, .impl, s, f, "L273-L285", [], "Word-initial hyphens keep to the word."⟩,
    ⟨``numeric_decimal_point, .impl, s, f, "L287-L312", [], "Decimal numbers do not break."⟩,
    ⟨``apostrophe_contraction, .impl, s, f, "L314-L331", [], "Contractions do not break."⟩,
    ⟨``numeric_scalar_missing, .impl, s, f, "L340-L344", [], "Missing scalars are not digits."⟩,
    ⟨``alphabetic_scalar_missing, .impl, s, f, "L346-L360", [], "Missing scalars are not letters."⟩,
    ⟨``whitespace_scalar_missing, .impl, s, f, "L367-L370", [], "Missing scalars are not whitespace."⟩,
    ⟨``whitespace_codepoint_empty, .impl, s, f, "L372-L375", [], "Empty code points are not whitespace."⟩,
    ⟨``closing_to_alnum_vector, .impl, s, f, "L385-L389", [], "No break between ) and a letter."⟩,
    ⟨``alnum_to_opening_vector, .impl, s, f, "L391-L395", [], "No break between a letter and (."⟩,
    ⟨``regional_pair, .impl, s, f, "L407-L432", [], "Flags are pairs of regional indicators."⟩,
    ⟨``hangul_lv_vector, .impl, s, f, "L474-L478", [], "LV syllables are multiples of 28 from U+AC00."⟩,
    ⟨``hangul_lv_lvt_disjoint, .impl, s, f, "L480-L484", [], "A syllable is LV or LVT, not both."⟩,
    ⟨``cjk_vectors, .impl, s, f, "L486-L504", [], "CJK ranges are recognised."⟩,
    ⟨``strict_prohibited_vectors, .impl, s, f, "L511-L523", [], "Small kana are strictly prohibited at line start."⟩,
    ⟨``around_invisible_extender, .impl, s, f, "L530-L538", [], "Invisible breaks next to extenders are not cluster boundaries."⟩,
    ⟨``codepoint_extender_empty, .impl, s, f, "L540-L548", [], "Empty code points are not extenders."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBoundaryClasses

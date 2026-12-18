import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerLineBreakClasses

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.LineBreaking.cs — inline-size line breaking, general theorems

  `SvgSceneTextCompilerLineBreakClasses.lean` models the UAX #14 subset with worked examples. These
  theorems hold for every class and scalar:

  * `IsInlineSizeBreakProhibitedBefore`: the closing/glue/joiner classes are always prohibited;
    without the strict option nothing else is, and with it exactly the non-starters and strict kana
    are added;
  * `IsInlineSizeNumericExpressionNoBreak`: a number followed by an infix, symbol or hyphen never
    breaks, and a joiner between two digits never breaks;
  * the parenthesis rules hold exactly for a closing parenthesis before an alphanumeric and an
    alphanumeric before an opening bracket;
  * `IsInlineSizeHangulSyllableNoBreak` (LB26) only ever joins Hangul classes, and joins every jamo
    sequence the rule lists;
  * `IsInlineSizeRegionalIndicatorPairNoBreak` keeps a regional indicator with the previous one
    exactly when an even number precede it (pairs), and `IsInlineSizeHangulLvtSyllable` holds
    exactly inside the syllable block off the LV positions;
  * `ClassifyInlineSizeCjkLineBreakClass` yields `ideographic` for every scalar outside its
    punctuation lists and the strict kana.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerLineBreakGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerLineBreakClasses

/-- The always-prohibited classes. -/
def baseProhibited : List LB :=
  [.combining, .zwj, .glue, .wordJoiner, .closing, .closingParen, .exclamation, .infix, .symbolBreakAfter, .postfix]

/-- Closing, glue and joiner classes are prohibited before, with or without the strict option. -/
theorem prohibited_base (c : LB) (h : c ∈ baseProhibited) (strict k : Bool) : prohibitedBefore c strict k = true := by
  simp only [prohibitedBefore, Bool.or_eq_true, decide_eq_true_eq]
  exact Or.inl h

/-- Without the strict option, exactly the always-prohibited classes are prohibited. -/
theorem prohibited_nonstrict (c : LB) (k : Bool) : prohibitedBefore c false k = decide (c ∈ baseProhibited) := by
  simp [prohibitedBefore, baseProhibited]

/-- With the strict option, non-starters and strict kana are prohibited too. -/
theorem prohibited_strict (c : LB) (k : Bool) :
    prohibitedBefore c true k = (decide (c ∈ baseProhibited) || c == .nonstarter || k) := by
  cases k <;> cases c <;> simp [prohibitedBefore, baseProhibited]

/-- A number followed by an infix, symbol or hyphen never breaks. -/
theorem numeric_then_joiner (p n s : Bool) (next : LB) (h : joiner next = true) :
    numericNoBreak p n s .numeric next = true := by
  simp [numericNoBreak, h]

/-- A joiner between two digits never breaks. -/
theorem joiner_between_digits (s : Bool) (cur next : LB) (h : joiner cur = true) :
    numericNoBreak true true s cur next = true := by
  simp [numericNoBreak, h]

/-- A closing parenthesis before an alphanumeric never breaks, and nothing else matches the rule. -/
theorem closing_to_alnum_iff (a b : LB) : closingToAlnum a b = true ↔ a = .closingParen ∧ alphaLike b = true := by
  simp [closingToAlnum]

/-- An alphanumeric before an opening bracket never breaks, and nothing else matches the rule. -/
theorem alnum_to_opening_iff (a b : LB) : alnumToOpening a b = true ↔ alphaLike a = true ∧ b = .opening := by
  simp [alnumToOpening]

/-- The Hangul classes. -/
def isHangul (c : LB) : Bool := c = .hangulL || c = .hangulV || c = .hangulT || c = .hangulLv || c = .hangulLvt

/-- LB26 only ever joins Hangul classes. -/
theorem hangul_no_break_hangul (a b : LB) (h : hangulNoBreak a b = true) : isHangul a = true ∧ isHangul b = true := by
  cases a <;> cases b <;> simp_all [hangulNoBreak, isHangul]

/-- LB26 joins every listed jamo sequence. -/
theorem hangul_sequences :
    (∀ b ∈ [LB.hangulL, .hangulV, .hangulLv, .hangulLvt], hangulNoBreak .hangulL b = true) ∧
    (∀ a ∈ [LB.hangulV, .hangulLv], ∀ b ∈ [LB.hangulV, .hangulT], hangulNoBreak a b = true) ∧
    (∀ a ∈ [LB.hangulT, .hangulLvt], hangulNoBreak a .hangulT = true) := by
  decide

/-- A regional indicator stays with the previous one exactly when an even number precede it. -/
theorem ri_no_break_iff (run : List Bool) : riNoBreak run = true ↔ (run.takeWhile id).length % 2 = 0 := by
  simp only [riNoBreak, beq_iff_eq]
  omega

/-- `IsInlineSizeHangulLvtSyllable` holds exactly inside the syllable block off the LV positions. -/
theorem is_lvt_iff (s : Nat) : isLvt s = true ↔ 0xAC00 ≤ s ∧ s ≤ 0xD7A3 ∧ (s - 0xAC00) % 28 ≠ 0 := by
  simp [isLvt, inR, and_assoc]

/-- Outside the punctuation lists and the strict kana, every CJK scalar is ideographic. -/
theorem cjk_default_ideographic (s : Nat)
    (h1 : s ∉ [0x3008, 0x300A, 0x300C, 0x300E, 0x3010, 0x3014, 0x3016, 0x3018, 0x301A, 0xFF08, 0xFF3B, 0xFF5B])
    (h2 : s ∉ [0x3009, 0x300B, 0x300D, 0x300F, 0x3011, 0x3015, 0x3017, 0x3019, 0x301B, 0x301E, 0x301F, 0xFF09, 0xFF3D, 0xFF5D])
    (h3 : s ∉ [0x3001, 0x3002, 0xFF0C, 0xFF0E]) (h4 : s ∉ [0xFF01, 0xFF1F, 0xFF1A, 0xFF1B])
    (h5 : s ∉ [0x30FB, 0xFF65]) (h6 : strictKana s = false) : cjkClass s = .ideographic := by
  unfold cjkClass
  simp only [h1, h2, h3, h4, h5, h6, ite_false]
  rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.LineBreaking.cs"
  [ ⟨``cjk_default_ideographic, .impl, s, f, "L210-L245", [], "Outside its punctuation lists, every CJK scalar is ideographic."⟩,
    ⟨``prohibited_base, .impl, s, f, "L247-L269", [], "Closing, glue and joiner classes are always prohibited before."⟩,
    ⟨``prohibited_nonstrict, .impl, s, f, "L247-L269", [], "Without strict breaking, exactly those classes are prohibited."⟩,
    ⟨``prohibited_strict, .impl, s, f, "L247-L269", [], "Strict breaking adds non-starters and strict kana."⟩,
    ⟨``numeric_then_joiner, .impl, s, f, "L324-L354", [], "A number followed by an infix, symbol or hyphen never breaks."⟩,
    ⟨``joiner_between_digits, .impl, s, f, "L324-L354", [], "A joiner between two digits never breaks."⟩,
    ⟨``closing_to_alnum_iff, .impl, s, f, "L386-L392", [], "Exactly a closing parenthesis before an alphanumeric is kept."⟩,
    ⟨``alnum_to_opening_iff, .impl, s, f, "L394-L400", [], "Exactly an alphanumeric before an opening bracket is kept."⟩,
    ⟨``hangul_no_break_hangul, .impl, s, f, "L402-L412", [], "LB26 only joins Hangul classes."⟩,
    ⟨``hangul_sequences, .impl, s, f, "L402-L412", [], "LB26 joins every listed jamo sequence."⟩,
    ⟨``ri_no_break_iff, .impl, s, f, "L414-L439", [], "Regional indicators pair up: no break after an even run."⟩,
    ⟨``is_lvt_iff, .impl, s, f, "L470-L474", [], "LVT syllables are the block positions off the LV grid."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerLineBreakGeneral

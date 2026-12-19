import SvgSkiaLean.Src.SvgSceneGraph.SvgTextBoundaryClasses

/-!
  # src/Svg.SceneGraph/SvgTextBoundaryResolver.Part01.cs — general laws of the line break classes

  Quantified companions of `SvgTextBoundaryClasses` (UAX #14 subset):
  * every CJK unified ideograph is a CJK break code point and classifies as ideographic;
    the full CJK table (all twelve ranges) extends the BMP model;
  * strictly prohibited code points all lie in the kana and half-width blocks, and every
    small katakana extension and half-width small kana is prohibited;
  * combining code points are ZWJ or combining marks; Hangul LV syllables classify as LV;
    Thai, Lao, Myanmar and Khmer are complex-context scripts;
  * the pair rules (alphabetic, keep-all, word-initial hyphen, numeric expression, apostrophe,
    bracket and regional-indicator rules) are characterised; regional indicators alternate.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBoundaryClassesGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgTextBoundaryClasses

/-! ## CJK code points -/

/-- `IsCjkBreakCodepoint`, all twelve ranges. -/
def cjkFull (s : Nat) : Bool :=
  cjk s || (0x2A700 ≤ s && s ≤ 0x2B73F) || (0x2B740 ≤ s && s ≤ 0x2B81F) || (0x2B820 ≤ s && s ≤ 0x2CEAF) ||
  (0x2CEB0 ≤ s && s ≤ 0x2EBEF) || (0x30000 ≤ s && s ≤ 0x3134F)

theorem cjk_full_extends (s : Nat) (h : cjk s = true) : cjkFull s = true := by
  simp [cjkFull, h]

theorem cjk_unified_ideographs (s : Nat) (h1 : 0x4E00 ≤ s) (h2 : s ≤ 0x9FFF) : cjkFull s = true := by
  simp [cjkFull, cjk]; omega

/-- Nothing below the Hiragana block is a CJK break code point. -/
theorem cjk_full_below_kana (s : Nat) (h : s < 0x3040) : cjkFull s = false := by
  simp [cjkFull, cjk]; omega

/-! ## Strict line breaking -/

/-- Strictly prohibited code points all lie in the kana and half-width blocks. -/
theorem strict_prohibited_range (s : Nat) (h : strictProhibited s = true) : 0x3041 ≤ s ∧ s ≤ 0xFF6F := by
  simp [strictProhibited] at h
  omega

theorem strict_small_katakana_extension (s : Nat) (h1 : 0x31F0 ≤ s) (h2 : s ≤ 0x31FF) :
    strictProhibited s = true := by
  simp [strictProhibited]; omega

theorem strict_halfwidth_small_kana (s : Nat) (h1 : 0xFF67 ≤ s) (h2 : s ≤ 0xFF6F) :
    strictProhibited s = true := by
  simp [strictProhibited]; omega

/-- Every unified ideograph classifies as ideographic. -/
theorem classify_cjk_ideograph (s : Nat) (h1 : 0x4E00 ≤ s) (h2 : s ≤ 0x9FFF) : classifyCjk s = .ideographic := by
  have hs : strictProhibited s = false := by simp [strictProhibited]; omega
  simp [classifyCjk, hs]
  repeat' (split <;> (try omega))
  all_goals first | rfl | omega

/-- Small katakana extensions are nonstarters. -/
theorem classify_cjk_small_kana (s : Nat) (h1 : 0x31F0 ≤ s) (h2 : s ≤ 0x31FF) : classifyCjk s = .nonstarter := by
  have hs := strict_small_katakana_extension s h1 h2
  simp [classifyCjk, hs]
  repeat' (split <;> (try omega))
  all_goals first | rfl | omega

/-! ## Line break classes -/

theorem lb_class_combining (fb : LB) (s : Nat) : lbClass true fb s = .zwj ∨ lbClass true fb s = .combining := by
  simp only [lbClass, ite_true]
  split <;> simp

theorem lb_class_hangul_lv (fb : LB) (s : Nat) (h : hangulLv s = true) : lbClass false fb s = .hangulLv := by
  have hr : 0xAC00 ≤ s := by simp [hangulLv] at h; omega
  simp [lbClass, h]
  repeat' (split <;> (try omega))
  all_goals first | rfl | omega

theorem lb_class_ideograph (fb : LB) (s : Nat) (h1 : 0x4E00 ≤ s) (h2 : s ≤ 0x9FFF) :
    lbClass false fb s = .ideographic := by
  have hlv : hangulLv s = false := by simp [hangulLv]; omega
  have hlvt : hangulLvt s = false := by simp [hangulLvt]; omega
  have hc : cjk s = true := by simp [cjk]; omega
  simp [lbClass, hlv, hlvt, hc, classify_cjk_ideograph s h1 h2]
  repeat' (split <;> (try omega))
  all_goals first | rfl | omega

theorem lb_class_thai_lao (fb : LB) (s : Nat) (h1 : 0x0E00 ≤ s) (h2 : s ≤ 0x0EFF) : lbClass false fb s = .complex := by
  have hlv : hangulLv s = false := by simp [hangulLv]; omega
  have hlvt : hangulLvt s = false := by simp [hangulLvt]; omega
  have hc : cjk s = false := by simp [cjk]; omega
  simp [lbClass, hlv, hlvt, hc]
  repeat' (split <;> (try omega))
  all_goals first | rfl | omega

theorem hangul_lv_iff (s : Nat) : hangulLv s = true ↔ ∃ k, k ≤ 398 ∧ s = 0xAC00 + 28 * k := by
  simp only [hangulLv, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq]
  constructor
  · rintro ⟨⟨h1, h2⟩, h3⟩
    exact ⟨(s - 0xAC00) / 28, by omega, by omega⟩
  · rintro ⟨k, hk, rfl⟩
    omega

/-! ## Pair rules -/

theorem alphabetic_no_break_symm (a b : LB) : alphabeticNoBreak a b = alphabeticNoBreak b a := by
  simp [alphabeticNoBreak, Bool.and_comm]

theorem keep_all_hangul (c : LB) (h : isHangulClass c = true) : keepAll c = true := by
  cases c <;> simp_all [isHangulClass, keepAll]

theorem word_initial_hyphen_iff (ps po : Bool) (c n : LB) :
    wordInitialHyphen ps po c n = true ↔ c = .hyphen ∧ alphaLike n = true ∧ (ps = true ∨ po = true) := by
  simp [wordInitialHyphen, and_assoc]

theorem numeric_digit_joiner (prev slash next : Bool) (c n : LB) (hp : prev = true) (hj : joiner c = true)
    (hn : next = true) : numericNoBreak prev slash next c n = true := by
  simp [numericNoBreak, hp, hj, hn]

theorem numeric_number_before_joiner (prev slash next : Bool) (n : LB) (hj : joiner n = true) :
    numericNoBreak prev slash next .numeric n = true := by
  simp [numericNoBreak, hj]

theorem apostrophe_no_break_iff (ap pl : Bool) (c n : LB) :
    apostropheNoBreak ap pl c n = true ↔
      ap = true ∧ alphaLike n = true ∧ pl = true ∧ (c = .breakAfter ∨ c = .other) := by
  simp [apostropheNoBreak, and_assoc]

theorem closing_to_alnum_iff (a b : LB) : closingToAlnum a b = true ↔ a = .closingParen ∧ alphaLike b = true := by
  simp [closingToAlnum]

theorem alnum_to_opening_iff (a b : LB) : alnumToOpening a b = true ↔ alphaLike a = true ∧ b = .opening := by
  simp [alnumToOpening]

/-- Regional indicators pair up: the no-break decision alternates along a run. -/
theorem regional_alternates (n : Nat) :
    regionalNoBreak .regional .regional (n + 1) = !regionalNoBreak .regional .regional n := by
  simp only [regionalNoBreak, beq_self_eq_true, Bool.true_and]
  rcases Nat.mod_two_eq_zero_or_one n with h | h <;> simp [h, Nat.add_mod]

theorem regional_requires_both (a b : LB) (n : Nat) (h : regionalNoBreak a b n = true) :
    a = .regional ∧ b = .regional := by
  simp [regionalNoBreak] at h
  exact ⟨h.1.1, h.1.2⟩

theorem whitespace_codepoint_iff (s : String) :
    whitespaceCodepoint s = true ↔ ∃ c cs, s.toList = c :: cs ∧ c.isWhitespace = true := by
  unfold whitespaceCodepoint
  split <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBoundaryResolver"
  let f := "src/Svg.SceneGraph/SvgTextBoundaryResolver.Part01.cs"
  [ ⟨``lb_class_combining, .impl, s, f, "L10-L139", [], "Combining code points are ZWJ or combining marks."⟩,
    ⟨``lb_class_hangul_lv, .impl, s, f, "L10-L139", [], "Hangul LV syllables classify as LV."⟩,
    ⟨``lb_class_ideograph, .impl, s, f, "L10-L139", [], "Unified ideographs classify as ideographic."⟩,
    ⟨``lb_class_thai_lao, .impl, s, f, "L10-L139", [], "Thai and Lao are complex-context scripts."⟩,
    ⟨``classify_cjk_ideograph, .impl, s, f, "L141-L176", [], "Unified ideographs are ideographic in the CJK classifier."⟩,
    ⟨``classify_cjk_small_kana, .impl, s, f, "L141-L176", [], "Small katakana extensions are nonstarters."⟩,
    ⟨``alphabetic_no_break_symm, .impl, s, f, "L246-L250", [], "The alphabetic no-break rule is symmetric."⟩,
    ⟨``keep_all_hangul, .impl, s, f, "L265-L273", [], "word-break: keep-all keeps every Hangul class."⟩,
    ⟨``word_initial_hyphen_iff, .impl, s, f, "L275-L287", [], "Word-initial hyphens are characterised."⟩,
    ⟨``numeric_digit_joiner, .impl, s, f, "L289-L314", [], "Digits joined by a separator never break."⟩,
    ⟨``numeric_number_before_joiner, .impl, s, f, "L289-L314", [], "A number never breaks before a joiner."⟩,
    ⟨``apostrophe_no_break_iff, .impl, s, f, "L316-L333", [], "Apostrophe contractions are characterised."⟩,
    ⟨``whitespace_codepoint_iff, .impl, s, f, "L374-L377", [], "Whitespace code points start with whitespace."⟩,
    ⟨``closing_to_alnum_iff, .impl, s, f, "L387-L391", [], "Closing parentheses keep to following words."⟩,
    ⟨``alnum_to_opening_iff, .impl, s, f, "L393-L397", [], "Words keep to following opening brackets."⟩,
    ⟨``regional_alternates, .impl, s, f, "L409-L434", [], "Regional indicators pair up along a run."⟩,
    ⟨``regional_requires_both, .impl, s, f, "L409-L434", [], "The flag rule needs two regional indicators."⟩,
    ⟨``hangul_lv_iff, .impl, s, f, "L476-L480", [], "LV syllables are exactly every 28th syllable."⟩,
    ⟨``cjk_full_extends, .impl, s, f, "L488-L506", [], "The full CJK table extends the BMP ranges."⟩,
    ⟨``cjk_unified_ideographs, .impl, s, f, "L488-L506", [], "Every unified ideograph is a CJK break code point."⟩,
    ⟨``cjk_full_below_kana, .impl, s, f, "L488-L506", [], "Nothing below Hiragana is a CJK break code point."⟩,
    ⟨``strict_prohibited_range, .impl, s, f, "L513-L525", [], "Strictly prohibited code points are kana or half-width."⟩,
    ⟨``strict_small_katakana_extension, .impl, s, f, "L513-L525", [], "Small katakana extensions are strictly prohibited."⟩,
    ⟨``strict_halfwidth_small_kana, .impl, s, f, "L513-L525", [], "Half-width small kana are strictly prohibited."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBoundaryClassesGeneral

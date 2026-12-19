import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part22.cs — quantified laws

  Strict line breaking before small kana, and non-`none` CSS text properties.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart22Depth

/-- `IsStrictLineBreakProhibitedBefore`: small hiragana/katakana (CSS `line-break: strict`). -/
def strictProhibitedBefore (c : Nat) : Bool :=
  [0x3041, 0x3043, 0x3045, 0x3047, 0x3049, 0x3063, 0x3083, 0x3085, 0x3087, 0x308E, 0x3095, 0x3096,
   0x30A1, 0x30A3, 0x30A5, 0x30A7, 0x30A9, 0x30C3, 0x30E3, 0x30E5, 0x30E7, 0x30EE, 0x30F5, 0x30F6].contains c ||
  (0x31F0 ≤ c && c ≤ 0x31FF) || (0xFF67 ≤ c && c ≤ 0xFF6F)

/-- Only small kana in the Hiragana/Katakana blocks (incl. the phonetic extensions) and
    half-width small katakana are affected; every katakana phonetic extension is. -/
theorem strict_prohibited_before_ranges (c : Nat) :
    (strictProhibitedBefore c = true → (0x3041 ≤ c ∧ c ≤ 0x31FF) ∨ (0xFF67 ≤ c ∧ c ≤ 0xFF6F)) ∧
    (0x31F0 ≤ c → c ≤ 0x31FF → strictProhibitedBefore c = true) ∧
    (0xFF67 ≤ c → c ≤ 0xFF6F → strictProhibitedBefore c = true) := by
  refine ⟨fun h => ?_, fun h1 h2 => ?_, fun h1 h2 => ?_⟩
  · simp only [strictProhibitedBefore, List.contains_cons, List.contains_nil, Bool.or_eq_true,
      beq_iff_eq, Bool.and_eq_true, decide_eq_true_eq, Bool.or_false] at h
    omega
  · simp [strictProhibitedBefore, h1, h2]
  · simp [strictProhibitedBefore, h1, h2]

/-- `HasNonNoneCssTextProperty` (`norm` is `Trim()` + case folding). -/
def hasNonNone (blank : String → Bool) (norm : String → String) (v : Option String) : Bool :=
  match v with
  | none => false
  | some s => if blank s then false else norm s != "none" && norm s != "auto"

theorem has_non_none_iff (blank : String → Bool) (norm : String → String) (v : Option String) :
    hasNonNone blank norm v = true ↔
      ∃ s, v = some s ∧ blank s = false ∧ norm s ≠ "none" ∧ norm s ≠ "auto" := by
  cases v with
  | none => simp [hasNonNone]
  | some s => cases hb : blank s <;> simp [hasNonNone, hb]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part22"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part22.cs"
  [ ⟨``strict_prohibited_before_ranges, .impl, s, f, "L231-L243", [], "Strict line breaking forbids breaks before small kana only."⟩,
    ⟨``has_non_none_iff, .impl, s, f, "L270-L280", [], "A CSS text property is set when non-blank and neither none nor auto."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart22Depth

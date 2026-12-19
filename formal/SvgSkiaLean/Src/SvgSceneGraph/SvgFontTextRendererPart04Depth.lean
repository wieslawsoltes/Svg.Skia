import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part04.cs — quantified laws

  Right-joining Arabic code points (Unicode `Joining_Type=R`) used by SVG font glyph forms.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererPart04Depth

/-- `IsRightJoiningCodepoint`. -/
def isRightJoining (c : Nat) : Bool :=
  (0x0622 ≤ c && c ≤ 0x0625) || c == 0x0627 || c == 0x0629 || (0x062F ≤ c && c ≤ 0x0632) ||
  c == 0x0648 || (0x0671 ≤ c && c ≤ 0x0673) || (0x0675 ≤ c && c ≤ 0x0677) ||
  (0x0688 ≤ c && c ≤ 0x0699) || c == 0x06C0 || (0x06C3 ≤ c && c ≤ 0x06CB) || c == 0x06CD ||
  c == 0x06CF || (0x06D2 ≤ c && c ≤ 0x06D3) || c == 0x06D5 || (0x06EE ≤ c && c ≤ 0x06EF) ||
  (0x0759 ≤ c && c ≤ 0x075B) || (0x076B ≤ c && c ≤ 0x076C) || c == 0x0771 ||
  (0x0773 ≤ c && c ≤ 0x0774) || (0x0778 ≤ c && c ≤ 0x0779) || (0x0870 ≤ c && c ≤ 0x0882) ||
  c == 0x088E || (0x08AA ≤ c && c ≤ 0x08AC) || c == 0x08AE || (0x08B1 ≤ c && c ≤ 0x08B2) ||
  c == 0x08B9

/-- Right-joining letters all lie in the Arabic blocks U+0622–U+08B9; among the basic Arabic
    letters U+0622–U+064A, alef forms, teh marbuta, dal/thal/reh/zain and waw join right only,
    while beh, teh, theh, jeem…khah and seen…ghain and feh…yeh (dual-joining) do not. -/
theorem right_joining_classification (c : Nat) :
    (isRightJoining c = true → 0x0622 ≤ c ∧ c ≤ 0x08B9) ∧
    (0x0622 ≤ c → c ≤ 0x064A →
      (isRightJoining c = true ↔
        (c ≤ 0x0625 ∨ c = 0x0627 ∨ c = 0x0629 ∨ (0x062F ≤ c ∧ c ≤ 0x0632) ∨ c = 0x0648))) := by
  unfold isRightJoining
  constructor
  · intro h
    simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq] at h
    omega
  · intro h1 h2
    simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq]
    omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer.Part04"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.Part04.cs"
  [ ⟨``right_joining_classification, .impl, s, f, "L76-L106", [], "Right-joining code points lie in the Arabic blocks and match Joining_Type R for basic letters."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontTextRendererPart04Depth

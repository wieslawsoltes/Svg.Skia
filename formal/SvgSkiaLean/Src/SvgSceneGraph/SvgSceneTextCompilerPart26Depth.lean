import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part26.cs — quantified laws

  Letter/word spacing in measured codepoint advances.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart26Depth

structure CP where
  adv : Int
  letterOk : Bool
  isWs : Bool

/-- Spacing added after one codepoint (`letter`/`word` resolve the spacing values). -/
def extra (hasLetter hasWord : Bool) (letter word : Int → Int) (c : CP) : Int :=
  (if hasLetter && c.letterOk then letter c.adv else 0) + (if hasWord && c.isWs then word c.adv else 0)

/-- The loop of `MeasureCodepointSpacingAdvance`: spacing after every codepoint except the
    last, which gets it only when trailing spacing is included. -/
def measure (hasLetter hasWord : Bool) (letter word : Int → Int) (trailing : Bool) : List CP → Int
  | [] => 0
  | [c] => c.adv + (if trailing then extra hasLetter hasWord letter word c else 0)
  | c :: d :: rest => c.adv + extra hasLetter hasWord letter word c + measure hasLetter hasWord letter word trailing (d :: rest)

/-- Including trailing spacing adds exactly the last codepoint's spacing; without any spacing
    the advance is the sum of natural advances; empty text measures 0. -/
theorem measure_spacing_laws (hl hw : Bool) (letter word : Int → Int) (cps : List CP) :
    measure hl hw letter word true cps =
      measure hl hw letter word false cps + ((cps.getLast?.map (extra hl hw letter word)).getD 0) ∧
    (hl = false → hw = false → measure hl hw letter word false cps = (cps.map CP.adv).sum) ∧
    measure hl hw letter word true [] = 0 := by
  refine ⟨?_, ?_, rfl⟩
  · induction cps with
    | nil => simp [measure]
    | cons c rest ih =>
      cases rest with
      | nil => simp [measure]
      | cons d rest' =>
        simp only [measure] at ih ⊢
        rw [ih]
        simp only [List.getLast?_cons_cons]
        omega
  · rintro rfl rfl
    induction cps with
    | nil => rfl
    | cons c rest ih =>
      cases rest with
      | nil => simp [measure]
      | cons d rest' =>
        simp only [measure] at ih ⊢
        rw [ih]
        simp [extra]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part26"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part26.cs"
  [ ⟨``measure_spacing_laws, .impl, s, f, "L550-L585", [], "Trailing spacing adds only the last codepoint's spacing; no spacing gives the natural sum."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart26Depth

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs — quantified laws

  The text-run drawing strategy chain, multi-span drawing order, and CSS vertical writing modes.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart09Depth

inductive Strategy
  | rotatedShaped | vertical | mixedScript | scaledTextLength | perGlyph | svgFont | smallCaps | fullRun | spans
  deriving DecidableEq

/-- Which attempt each `Try…` step of `DrawTextRuns` would succeed with. -/
structure Attempts where
  rotatedShaped : Bool
  isVertical : Bool
  verticalPlacements : Bool
  mixedScript : Bool
  scaledTextLength : Bool
  perGlyphAdjustments : Bool
  alignedPlacements : Bool
  svgFont : Bool
  smallCaps : Bool
  fullRunPaint : Bool

/-- The strategy `DrawTextRuns` uses: the first successful step in order. -/
def strategy (a : Attempts) : Strategy :=
  if a.rotatedShaped then .rotatedShaped
  else if a.isVertical && a.verticalPlacements then .vertical
  else if a.mixedScript then .mixedScript
  else if a.scaledTextLength then .scaledTextLength
  else if (a.isVertical || a.perGlyphAdjustments) && a.alignedPlacements then .perGlyph
  else if a.svgFont then .svgFont
  else if a.smallCaps then .smallCaps
  else if a.fullRunPaint then .fullRun
  else .spans

/-- The multi-span loop: spans are drawn in logical order, or reversed for right-to-left text,
    each at the running pen position. -/
def spanDraws {T : Type} (start : Int) : List (T × Int) → List (T × Int)
  | [] => []
  | (t, adv) :: rest => (t, start) :: spanDraws (start + adv) rest

def multiSpan {T : Type} (rtl : Bool) (start : Int) (spans : List (T × Int)) : List (T × Int) × Int :=
  (spanDraws start (if rtl then spans.reverse else spans), (spans.map (·.2)).sum)

theorem span_draws_texts {T : Type} (start : Int) (spans : List (T × Int)) :
    (spanDraws start spans).map (·.1) = spans.map (·.1) := by
  induction spans generalizing start with
  | nil => rfl
  | cons s rest ih => obtain ⟨t, a⟩ := s; simp [spanDraws, ih]

/-- A rotated shaped run always wins; vertical placement is used only for vertical text and
    per-glyph placement only for vertical text or text with per-glyph adjustments; multi-span
    text is drawn in visual order and advances by the sum of the span advances either way. -/
theorem draw_text_runs_strategy {T : Type} (a : Attempts) (rtl : Bool) (start : Int) (spans : List (T × Int)) :
    (a.rotatedShaped = true → strategy a = .rotatedShaped) ∧
    (strategy a = .vertical → a.isVertical = true ∧ a.verticalPlacements = true) ∧
    (strategy a = .perGlyph → (a.isVertical = true ∨ a.perGlyphAdjustments = true) ∧ a.alignedPlacements = true) ∧
    ((multiSpan rtl start spans).1.map (·.1) = (if rtl then spans.reverse else spans).map (·.1)) ∧
    (multiSpan rtl start spans).2 = ((if rtl then spans.reverse else spans).map (·.2)).sum := by
  refine ⟨fun h => by simp [strategy, h], fun h => ?_, fun h => ?_, span_draws_texts _ _, ?_⟩
  · unfold strategy at h
    repeat' split at h
    all_goals simp_all
  · unfold strategy at h
    repeat' split at h
    all_goals simp_all
  · cases rtl <;> simp [multiSpan, List.sum_reverse]

/-- `UsesCssVerticalWritingMode` (`norm` is `Trim()` + case folding). -/
def usesCssVertical (norm : String → String) (wm : Option String) : Bool :=
  match wm with
  | some v => norm v == "vertical-rl" || norm v == "vertical-lr"
  | none => false

theorem uses_css_vertical_iff (norm : String → String) (wm : Option String) :
    usesCssVertical norm wm = true ↔ ∃ v, wm = some v ∧ (norm v = "vertical-rl" ∨ norm v = "vertical-lr") := by
  cases wm <;> simp [usesCssVertical]

inductive Baseline | central | alphabetic
  deriving DecidableEq

/-- `GetDefaultDominantBaseline`. -/
def defaultBaseline (norm : String → String) (wm : Option String) : Baseline :=
  if usesCssVertical norm wm then .central else .alphabetic

/-- Only `vertical-rl`/`vertical-lr` select the central baseline; legacy values such as `tb`
    keep the alphabetic one. -/
theorem default_baseline_central_iff (norm : String → String) (wm : Option String) :
    (defaultBaseline norm wm = .central ↔ ∃ v, wm = some v ∧ (norm v = "vertical-rl" ∨ norm v = "vertical-lr")) ∧
    (∀ v, wm = some v → norm v = "tb" → defaultBaseline norm wm = .alphabetic) := by
  constructor
  · rw [← uses_css_vertical_iff]; unfold defaultBaseline; split <;> simp_all
  · rintro v rfl h; simp [defaultBaseline, usesCssVertical, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part09"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part09.cs"
  [ ⟨``draw_text_runs_strategy, .impl, s, f, "L349-L509", [], "Text runs use the first successful strategy; spans are drawn in visual order and sum their advances."⟩,
    ⟨``uses_css_vertical_iff, .impl, s, f, "L546-L552", [], "CSS vertical writing mode means writing-mode vertical-rl or vertical-lr."⟩,
    ⟨``default_baseline_central_iff, .impl, s, f, "L554-L557", [], "The default baseline is central only for CSS vertical writing modes."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart09Depth

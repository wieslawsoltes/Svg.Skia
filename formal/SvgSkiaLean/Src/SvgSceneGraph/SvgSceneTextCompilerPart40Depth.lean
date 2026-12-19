import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part40.cs — quantified laws

  Uncached natural advance measurement and browser-compatible run typefaces.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart40Depth

/-- The measurement sources of `MeasureNaturalTextAdvanceHorizontalUncached`, in priority
    order; `ew` is `EnsureWhitespaceAdvance`. -/
def measureNatural (ew : Int → Int) (svgFont smallCaps fullRun : Option Int) (spans : List Int)
    (measured : Int) : Int :=
  match svgFont with
  | some a => ew a
  | none =>
    match smallCaps with
    | some a => a
    | none =>
      match fullRun with
      | some a => ew a
      | none => if spans.isEmpty then ew measured else ew spans.sum

/-- An SVG font wins; synthetic small caps are not whitespace-adjusted; typeface spans are
    summed; plain measurement is the last resort. -/
theorem measure_natural_priority (ew : Int → Int) (svgFont smallCaps fullRun : Option Int)
    (spans : List Int) (measured : Int) :
    (∀ a, svgFont = some a → measureNatural ew svgFont smallCaps fullRun spans measured = ew a) ∧
    (∀ a, svgFont = none → smallCaps = some a → measureNatural ew svgFont smallCaps fullRun spans measured = a) ∧
    (svgFont = none → smallCaps = none → fullRun = none → spans ≠ [] →
      measureNatural ew svgFont smallCaps fullRun spans measured = ew spans.sum) ∧
    (svgFont = none → smallCaps = none → fullRun = none → spans = [] →
      measureNatural ew svgFont smallCaps fullRun spans measured = ew measured) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · rintro a rfl; rfl
  · rintro a rfl rfl; rfl
  · rintro rfl rfl rfl h; cases spans with
    | nil => exact absurd rfl h
    | cons x xs => simp [measureNatural]
  · rintro rfl rfl rfl rfl; rfl

/-- `ShouldUseBrowserCompatibleRunTypeface`. -/
def useBrowserRunTypeface (empty rtl bidiNotNormal containsRunCodepoint : Bool) : Bool :=
  if empty then false else rtl || bidiNotNormal || containsRunCodepoint

theorem use_browser_run_typeface_iff (e r b c : Bool) :
    useBrowserRunTypeface e r b c = true ↔ e = false ∧ (r = true ∨ b = true ∨ c = true) := by
  cases e <;> cases r <;> cases b <;> cases c <;> simp [useBrowserRunTypeface]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part40"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part40.cs"
  [ ⟨``measure_natural_priority, .impl, s, f, "L21-L63", [], "Natural advances prefer SVG fonts, then small caps, full runs, span sums, then measurement."⟩,
    ⟨``use_browser_run_typeface_iff, .impl, s, f, "L127-L137", [], "Non-empty RTL, non-normal bidi or special-codepoint text uses the browser run typeface."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart40Depth

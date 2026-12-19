import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgSceneGraph.SvgTextBaselineResolver

/-!
  # SVG 1.1 §10.9.2 Baseline alignment of mixed scripts

  When runs in different scripts (with different baseline tables) share a line, each run is
  shifted so that its alignment baseline coincides with the same baseline of the parent's
  dominant baseline table. Stated against Svg.Skia's synthesised baseline offsets
  (`SvgTextBaselineResolver.offset`).
-/

namespace SvgSkiaLean.Spec.Text.BaselineAlignmentProperties
open SvgSkiaLean.Src.SvgSceneGraph.SvgTextBaselineResolver

/-- Vertical shift applied to a child run aligned on baseline `b` of its parent. -/
def alignmentShift (parent child : Metrics) (b : Baseline) : Rat := offset parent b - offset child b

theorem mixed_scripts_aligned (parent child : Metrics) (b : Baseline) (y : Rat) :
    y + alignmentShift parent child b + offset child b = y + offset parent b ∧
    alignmentShift parent parent b = 0 := by
  simp only [alignmentShift]; constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``mixed_scripts_aligned, .spec, "Spec/Text", "spec:text.html#BaselineAlignmentProperties", "-",
      ["text.BaselineAlignmentProperties#1", "property.alignment-baseline"],
      "Runs in different scripts are shifted so their alignment baselines coincide."⟩ ]

end SvgSkiaLean.Spec.Text.BaselineAlignmentProperties

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBaselineResolver.cs — dominant-baseline offsets.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBaselineResolver

structure Metrics where
  top : Rat
  ascent : Rat
  descent : Rat
  bottom : Rat

inductive Baseline | alphabetic | ideographic | hanging | mathematical | middle | central | textAfterEdge | textBeforeEdge
  deriving DecidableEq

def offset (m : Metrics) : Baseline → Rat
  | .ideographic => m.descent
  | .hanging => m.ascent * (4 / 5)
  | .mathematical | .middle => (m.ascent + m.descent) / 2
  | .central => (m.top + m.bottom) / 2
  | .textAfterEdge => m.bottom
  | .textBeforeEdge => m.top
  | .alphabetic => 0

/-- Alphabetic baseline is the reference (zero shift). -/
theorem alphabetic_zero (m : Metrics) : offset m .alphabetic = 0 := rfl

/-- For well-formed metrics (`top ≤ ascent ≤ 0 ≤ descent ≤ bottom`) every baseline lies within the
    em box `[top, bottom]`. -/
theorem baseline_within_em_box (m : Metrics) (h1 : m.top ≤ m.ascent) (h2 : m.ascent ≤ 0) (h3 : 0 ≤ m.descent)
    (h4 : m.descent ≤ m.bottom) (b : Baseline) : m.top ≤ offset m b ∧ offset m b ≤ m.bottom := by
  cases b <;> simp only [offset] <;> constructor <;> grind

/-- `hanging` sits between the alphabetic baseline and the ascent (heuristic 0.8·ascent). -/
theorem hanging_between (m : Metrics) (h : m.ascent ≤ 0) : m.ascent ≤ offset m .hanging ∧ offset m .hanging ≤ 0 := by
  simp only [offset]; constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBaselineResolver"
  [
    ⟨``alphabetic_zero, .impl, s, "src/Svg.SceneGraph/SvgTextBaselineResolver.cs", "L49-L61", ["property.dominant-baseline", "property.dominant-baseline"],
      "Alphabetic baseline is the zero reference."⟩,
    ⟨``baseline_within_em_box, .impl, s, "src/Svg.SceneGraph/SvgTextBaselineResolver.cs", "L49-L61", ["text.BaselineAlignmentProperties", "property.alignment-baseline", "text.TextLayoutIntroduction#4"],
      "All baseline offsets lie within the font's em box."⟩,
    ⟨``hanging_between, .impl, s, "src/Svg.SceneGraph/SvgTextBaselineResolver.cs", "L49-L61", ["property.dominant-baseline", "text.TextLayoutIntroduction#4"],
      "Hanging baseline lies between alphabetic and ascent."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBaselineResolver

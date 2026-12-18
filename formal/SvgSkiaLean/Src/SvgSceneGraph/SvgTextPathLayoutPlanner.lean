import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextPathLayoutPlanner.cs — glyph placement along `textPath`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextPathLayoutPlanner

/-- Open paths: a glyph is rendered iff its midpoint offset lies strictly inside `(0, length)`
    (SVG 1.1 §10.13.3: glyphs whose midpoint falls off either end are not rendered). -/
def rendered (startOffset advanceBefore advance len : Rat) : Bool :=
  let mid := startOffset + advanceBefore + advance / 2
  decide (0 < mid) && decide (mid < len)

theorem off_end_not_rendered (s b a len : Rat) (h : len ≤ s + b + a / 2) : rendered s b a len = false := by
  simp [rendered]; intro _; grind

theorem before_start_not_rendered (s b a len : Rat) (h : s + b + a / 2 ≤ 0) : rendered s b a len = false := by
  simp [rendered]; grind

/-- Closed paths (`NormalizeClosedPathDistance`): distances wrap modulo the path length into
    `[0, len)` — modelled on integer path units. -/
def normalizeClosed (d len : Int) : Int := if len ≤ 0 then d else d % len

theorem normalize_closed_in_range (d len : Int) (h : 0 < len) :
    0 ≤ normalizeClosed d len ∧ normalizeClosed d len < len := by
  unfold normalizeClosed; simp [show ¬ len ≤ 0 by omega]
  exact ⟨Int.emod_nonneg _ (by omega), Int.emod_lt_of_pos _ h⟩

theorem normalize_closed_periodic (d len : Int) (h : 0 < len) :
    normalizeClosed (d + len) len = normalizeClosed d len := by
  unfold normalizeClosed; simp [show ¬ len ≤ 0 by omega]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextPathLayoutPlanner"
  [
    ⟨``off_end_not_rendered, .impl, s, "src/Svg.SceneGraph/SvgTextPathLayoutPlanner.cs", "L86-L184", ["text.TextPathElement", "element.textPath", "attribute.startOffset"],
      "Glyphs whose midpoint is past the path end are not rendered."⟩,
    ⟨``before_start_not_rendered, .impl, s, "src/Svg.SceneGraph/SvgTextPathLayoutPlanner.cs", "L86-L184", ["text.TextpathLayoutRules"],
      "Glyphs whose midpoint precedes the path start are not rendered."⟩,
    ⟨``normalize_closed_in_range, .impl, s, "src/Svg.SceneGraph/SvgTextPathLayoutPlanner.Part01.cs", "L407-L418", ["text.TextPathElement"],
      "Closed-path offsets wrap into [0, length)."⟩,
    ⟨``normalize_closed_periodic, .impl, s, "src/Svg.SceneGraph/SvgTextPathLayoutPlanner.Part01.cs", "L407-L418", [],
      "Closed-path offset normalisation is periodic in the length."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextPathLayoutPlanner

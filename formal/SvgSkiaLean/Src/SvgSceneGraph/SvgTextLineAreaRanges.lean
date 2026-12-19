import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLineAreaProvider.cs — shape exclusion overlap test.

  `RangesOverlap(a1, a2, b1, b2) = a2 > b1 && a1 < b2` decides whether a shape's extent
  intersects the current line band. Open-interval semantics: touching edges do not overlap.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineAreaRanges

def rangesOverlap (a1 a2 b1 b2 : Rat) : Bool := decide (a2 > b1) && decide (a1 < b2)

theorem overlap_symmetric (a1 a2 b1 b2 : Rat) : rangesOverlap a1 a2 b1 b2 = rangesOverlap b1 b2 a1 a2 := by
  unfold rangesOverlap
  rw [Bool.and_comm]

theorem touching_ranges_do_not_overlap (a1 m b2 : Rat) : rangesOverlap a1 m m b2 = false := by
  simp [rangesOverlap]

/-- A point strictly inside both ranges witnesses overlap. -/
theorem common_interior_point_overlaps (a1 a2 b1 b2 p : Rat)
    (ha : a1 < p ∧ p < a2) (hb : b1 < p ∧ p < b2) : rangesOverlap a1 a2 b1 b2 = true := by
  simp only [rangesOverlap, Bool.and_eq_true, decide_eq_true_eq]
  constructor <;> grind

/-- Disjoint sorted ranges never overlap. -/
theorem separated_ranges_do_not_overlap (a1 a2 b1 b2 : Rat) (h : a2 ≤ b1) :
    rangesOverlap a1 a2 b1 b2 = false := by
  simp only [rangesOverlap, Bool.and_eq_false_iff, decide_eq_false_iff_not]
  left; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLineAreaProvider"
  [
    ⟨``overlap_symmetric, .impl, s, "src/Svg.SceneGraph/SvgTextLineAreaProvider.Part01.cs", "L43-L46", [],
      "Range overlap is symmetric."⟩,
    ⟨``touching_ranges_do_not_overlap, .impl, s, "src/Svg.SceneGraph/SvgTextLineAreaProvider.Part01.cs", "L43-L46", [],
      "Ranges that only touch do not overlap."⟩,
    ⟨``common_interior_point_overlaps, .impl, s, "src/Svg.SceneGraph/SvgTextLineAreaProvider.Part01.cs", "L43-L46", [],
      "A shared interior point implies overlap."⟩,
    ⟨``separated_ranges_do_not_overlap, .impl, s, "src/Svg.SceneGraph/SvgTextLineAreaProvider.cs", "L600-L660", [],
      "Shapes entirely before the band are excluded."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineAreaRanges

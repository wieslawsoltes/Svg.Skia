import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.cs — text selection geometry.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDom

open SvgSkiaLean.Core.Models.Rat

/-- `AreSameSelectionLine` vertical-overlap measure `min(b1,b2) - max(t1,t2)` is symmetric. -/
def overlap (t1 b1 t2 b2 : Rat) : Rat := rmin b1 b2 - rmax t1 t2

theorem overlap_symmetric (t1 b1 t2 b2 : Rat) : overlap t1 b1 t2 b2 = overlap t2 b2 t1 b1 := by
  simp [overlap, rmin_comm, rmax_comm]

/-- Horizontal gap `max(0, max(l1,l2) - min(r1,r2))` is symmetric and non-negative. -/
def gap (l1 r1 l2 r2 : Rat) : Rat := rmax 0 (rmax l1 l2 - rmin r1 r2)

theorem gap_symmetric_nonneg (l1 r1 l2 r2 : Rat) : gap l1 r1 l2 r2 = gap l2 r2 l1 r1 ∧ 0 ≤ gap l1 r1 l2 r2 := by
  refine ⟨by simp [gap, rmin_comm, rmax_comm], le_rmax_left _ _⟩

/-- Overlapping intervals have zero gap. -/
theorem overlapping_zero_gap {l1 r1 l2 r2 : Rat} (_s1 : l1 ≤ r1) (_s2 : l2 ≤ r2) (h1 : l2 ≤ r1) (h2 : l1 ≤ r2) :
    gap l1 r1 l2 r2 = 0 := by
  unfold gap rmax rmin; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompilerTextDom"
  [
    ⟨``overlap_symmetric, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.cs", "L412-L423", ["text.TextSelection"],
      "Selection-line overlap is symmetric."⟩,
    ⟨``gap_symmetric_nonneg, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.cs", "L412-L423", ["text.TextSelection"],
      "Selection gap is symmetric and non-negative."⟩,
    ⟨``overlapping_zero_gap, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.TextDom.cs", "L412-L423", [],
      "Overlapping selection boxes have zero gap."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextDom

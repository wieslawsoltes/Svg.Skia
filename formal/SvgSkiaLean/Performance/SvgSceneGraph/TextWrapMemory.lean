import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlanner

/-!
  # Memory: wrapped text layout (`src/Svg.SceneGraph/SvgTextLayoutPlanner.cs`)

  Greedy wrapping produces at most one line per cluster (and at least one line for non-empty text),
  so line buffers are linear in the input.
-/

namespace SvgSkiaLean.Performance.SvgSceneGraph.TextWrapMemory
open SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlanner

theorem lines_le_clusters (cap : Nat) (xs : List Nat) : (wrap cap xs).length ≤ xs.length := by
  induction xs with
  | nil => simp [wrap]
  | cons a as ih =>
      simp only [wrap]; split
      · simp
      · rename_i l ls h; rw [h] at ih; split <;> simp at ih ⊢ <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``lines_le_clusters, .memory, "Performance/Svg.SceneGraph/TextWrapMemory",
      "src/Svg.SceneGraph/SvgTextLayoutPlanner.cs", "L457-L688", ["text.TextLayout"],
      "Wrapped layout produces at most one line per cluster (linear memory)."⟩ ]

end SvgSkiaLean.Performance.SvgSceneGraph.TextWrapMemory

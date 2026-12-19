import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # src/Svg.SceneGraph/SvgSceneNode.cs, SvgSceneMutationResult.cs — retained nodes.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNode

open SvgSkiaLean.Core.Models.Affine

/-- `TotalTransform = parentTotal.PreConcat(transform)` along a node path. -/
def total : List Mat → Mat
  | [] => Mat.id
  | m :: ms => m.concat (total ms)

/-- Re-parenting a subtree only changes the prefix: total of path `a ++ b` = total a · total b. -/
theorem total_append (a b : List Mat) : total (a ++ b) = (total a).concat (total b) := by
  induction a with
  | nil => simp [total, concat_id_left]
  | cons m ms ih => simp [total, ih, concat_assoc]

/-- Retained mutation: updating a node's local transform recomputes descendants' totals by
    re-concatenation (incremental update equals recompilation). -/
theorem incremental_total_update (pre post : List Mat) (new : Mat) :
    total (pre ++ new :: post) = (total pre).concat (new.concat (total post)) := by
  rw [total_append]; rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneNode"
  [
    ⟨``total_append, .impl, s, "src/Svg.SceneGraph/SvgSceneNode.cs", "L1-L120", ["coords.NestedTransformations"],
      "Node total transforms compose along the tree path."⟩,
    ⟨``incremental_total_update, .impl, s, "src/Svg.SceneGraph/SvgSceneMutationResult.cs", "L1-L17", ["coords.NestedTransformations"],
      "Incremental transform mutation equals full recompilation of totals."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNode

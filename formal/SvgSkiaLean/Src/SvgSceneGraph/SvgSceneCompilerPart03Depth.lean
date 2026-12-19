import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs — quantified laws

  Structural bounds finalisation refreshes child transforms only when the total transform moved.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart03Depth

/-- `FinalizeDirectStructuralBounds`: new total transform `parent ∘ transform` and whether the
    children's total transforms are refreshed. -/
def finalizeBounds {M : Type} [DecidableEq M] (preConcat : M → M → M) (previous parent transform : M) :
    M × Bool :=
  let total := preConcat parent transform
  (total, decide (total ≠ previous))

/-- Children are refreshed exactly when the total transform changes, so finalising the same
    node twice with the same inputs never refreshes the subtree the second time. -/
theorem finalize_bounds_refresh_iff_changed {M : Type} [DecidableEq M] (pc : M → M → M)
    (prev parent t : M) :
    ((finalizeBounds pc prev parent t).2 = true ↔ pc parent t ≠ prev) ∧
    (finalizeBounds pc prev parent t).1 = pc parent t ∧
    (finalizeBounds pc (finalizeBounds pc prev parent t).1 parent t).2 = false := by
  simp [finalizeBounds]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler.Part03"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs"
  [ ⟨``finalize_bounds_refresh_iff_changed, .impl, s, f, "L105-L122", [], "Child transforms are refreshed only when the node's total transform changes."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart03Depth

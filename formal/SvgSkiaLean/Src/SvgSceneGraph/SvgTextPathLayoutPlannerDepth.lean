import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.SceneGraph/SvgTextPathLayoutPlanner.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextPathLayoutPlannerDepth

/-- `TryWarpTextOutlinePathOrFallback`: the warped outline, else the stretched fallback box. -/
inductive Outcome | warped | fallback | none deriving DecidableEq

def warpOrFallback (warpOk rectRenderable rectOk rectNonEmpty : Bool) : Outcome :=
  if warpOk then .warped
  else if rectRenderable && rectOk && rectNonEmpty then .fallback
  else .none

theorem warp_or_fallback_spec (w r o n : Bool) :
    (warpOrFallback w r o n = .warped ↔ w = true) ∧
    (warpOrFallback w r o n = .fallback ↔ w = false ∧ r = true ∧ o = true ∧ n = true) := by
  cases w <;> cases r <;> cases o <;> cases n <;> decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``warp_or_fallback_spec, .impl, "Svg.SceneGraph/SvgTextPathLayoutPlanner",
      "src/Svg.SceneGraph/SvgTextPathLayoutPlanner.cs", "L506-L527", [],
      "A glyph uses its warped outline, else a non-empty stretched fallback box, else nothing."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextPathLayoutPlannerDepth

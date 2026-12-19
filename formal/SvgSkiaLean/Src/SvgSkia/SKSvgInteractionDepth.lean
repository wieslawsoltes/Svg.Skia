import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.Interaction.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgInteractionDepth

/-- `HitTestSceneNodes`: the scene's own hit list, or nothing without a retained scene. -/
def hitNodes {N : Type} (sceneReady : Bool) (hits : List N) : List N := if sceneReady then hits else []

theorem hit_nodes_spec {N : Type} (ready : Bool) (hits : List N) :
    hitNodes ready hits = (if ready then hits else []) ∧ (ready = false → hitNodes ready hits = []) := by
  cases ready <;> simp [hitNodes]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``hit_nodes_spec, .impl, "Svg.Skia/SKSvg.Interaction", "src/Svg.Skia/SKSvg.Interaction.cs", "L9-L18", [],
      "Scene-node hit-testing forwards the retained scene's hits, or none without a scene."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgInteractionDepth

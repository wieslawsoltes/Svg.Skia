import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.Part02.cs — radial gradient focal point (Chrome-aligned)

  pservers.RadialGradients#2 asks the user agent to move a focal point that lies outside the
  circle (`cx`, `cy`, `r`) onto that circle. Chrome does not: checked over HTTP for both
  `objectBoundingBox` and `userSpaceOnUse`, it keeps the authored focal point and Skia draws the
  two-point conical gradient (a cone, transparent outside it). `CreateTwoPointConicalGradient`
  (here and in `PaintingService.Part01.cs`) now passes the authored focal point through for every
  unit mode, so Svg.Skia renders exactly as Chrome (#652).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRadialFocalPoint

inductive Units
  | objectBoundingBox
  | userSpaceOnUse
  deriving DecidableEq, Repr

/-- The focal point handed to the shader: the authored one, whatever the units. -/
def shaderFocal (_units : Units) (focal : Int × Int) : Int × Int := focal

theorem focal_kept (u : Units) (f : Int × Int) : shaderFocal u f = f := rfl

/-- The two unit modes agree (the old code clamped only for `userSpaceOnUse`). -/
theorem units_agree (f : Int × Int) :
    shaderFocal .objectBoundingBox f = shaderFocal .userSpaceOnUse f := rfl

/-- Probe from the Chrome comparison: centre 50, r 25, focal 95 lies outside and is kept. -/
theorem outside_focal_probe : shaderFocal .userSpaceOnUse (95, 50) = (95, 50) ∧ (95 - 50) * (95 - 50) > 25 * 25 := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  let r := ["pservers.RadialGradients#2", "attribute.fx", "attribute.fy"]
  [ ⟨``focal_kept, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part02.cs", "L289-L291", r,
      "The authored focal point is used, as in Chrome (Chrome-aligned, #652)."⟩,
    ⟨``units_agree, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part02.cs", "L289-L291", r,
      "objectBoundingBox and userSpaceOnUse treat an outside focal point the same way."⟩,
    ⟨``outside_focal_probe, .impl, "Svg.Model/PaintingService", "src/Svg.Model/Services/PaintingService.Part01.cs", "L138-L139", r,
      "The legacy painting path keeps an outside focal point too."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRadialFocalPoint

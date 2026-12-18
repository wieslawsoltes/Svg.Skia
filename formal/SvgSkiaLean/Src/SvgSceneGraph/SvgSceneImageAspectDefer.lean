import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs — `preserveAspectRatio="defer …"` on images

  SVG 1.1 §7.8: if an `image`'s `preserveAspectRatio` starts with `defer` and the image references
  SVG content, the referenced root's own `preserveAspectRatio` is used; for raster images `defer` is
  ignored. `GetEffectiveImageAspectRatio` picks the value, and `TryCompileDirectImageNode` lays the
  referenced document out in its own viewport unless the effective alignment is `none` (#628).
  The four combinations below were checked against Chrome.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneImageAspectDefer

inductive Align | none | aligned
  deriving DecidableEq

structure PAR where
  align : Align
  defer : Bool
  deriving DecidableEq

inductive Content | raster | svg (root : PAR)
  deriving DecidableEq

/-- `GetEffectiveImageAspectRatio`. -/
def effective (image : PAR) : Content → PAR
  | .svg root => if image.defer then root else image
  | .raster => image

/-- `usesReferencedSvgViewport` in `TryCompileDirectImageNode` (the referenced root has a viewBox). -/
def usesReferencedViewport (image : PAR) (content : Content) : Bool :=
  match content with
  | .svg _ => (effective image content).align != .none
  | .raster => false

theorem raster_ignores_defer (p : PAR) : effective p .raster = p := rfl

theorem defer_uses_referenced (p root : PAR) (h : p.defer = true) : effective p (.svg root) = root := by
  simp [effective, h]

theorem no_defer_keeps_own (p root : PAR) (h : p.defer = false) : effective p (.svg root) = p := by
  simp [effective, h]

/-- Chrome: `defer none` with a root `meet` letterboxes, as the root's own alignment applies. -/
theorem defer_none_uses_root_meet :
    usesReferencedViewport ⟨.none, true⟩ (.svg ⟨.aligned, false⟩) = true := by decide

/-- Chrome: plain `none` stretches the referenced content over the image rectangle. -/
theorem plain_none_stretches (root : PAR) : usesReferencedViewport ⟨.none, false⟩ (.svg root) = false := by
  simp [usesReferencedViewport, effective]

/-- Chrome: `defer xMidYMid meet` with a root `none` stretches (the root's `none` wins). -/
theorem defer_meet_root_none_stretches :
    usesReferencedViewport ⟨.aligned, true⟩ (.svg ⟨.none, false⟩) = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs"
  let r := ["coords.PreserveAspectRatioAttribute#2"]
  [ ⟨``defer_uses_referenced, .impl, s, f, "L586-L589", r, "defer uses the referenced SVG root's preserveAspectRatio (#628)."⟩,
    ⟨``no_defer_keeps_own, .impl, s, f, "L586-L589", r, "Without defer the image's own value applies."⟩,
    ⟨``raster_ignores_defer, .impl, s, f, "L586-L589", r, "defer is ignored for raster images."⟩,
    ⟨``defer_none_uses_root_meet, .impl, s, f, "L101-L312", r, "defer none letterboxes with the root's meet (Chrome)."⟩,
    ⟨``plain_none_stretches, .impl, s, f, "L101-L312", r, "Plain none stretches SVG images (Chrome)."⟩,
    ⟨``defer_meet_root_none_stretches, .impl, s, f, "L101-L312", r, "defer with a root none stretches (Chrome)."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneImageAspectDefer

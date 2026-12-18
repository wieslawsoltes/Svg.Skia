import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §16.7 Zoom and pan control: `zoomAndPan`

  User agents in interaction-capable environments must support magnify and pan. With
  `zoomAndPan="disable"` all magnification and panning controls are disabled and user zoom/pan
  requests leave the view unchanged; with `magnify` (the default) the controls are provided and
  requests are honoured.
-/

namespace SvgSkiaLean.Spec.Interact.EnableZoomAndPanControls

inductive ZoomAndPan | disable | magnify
  deriving DecidableEq, Repr

structure View where
  scale : Rat
  tx : Rat
  ty : Rat
  deriving DecidableEq, Repr

inductive Request | zoom (factor : Rat) | pan (dx dy : Rat)
  deriving DecidableEq, Repr

def controlsShown (interactive : Bool) (z : ZoomAndPan) : Bool := interactive && z == .magnify

def apply (interactive : Bool) (z : ZoomAndPan) (v : View) : Request → View
  | .zoom f => if controlsShown interactive z then ⟨v.scale * f, v.tx * f, v.ty * f⟩ else v
  | .pan dx dy => if controlsShown interactive z then ⟨v.scale, v.tx + dx, v.ty + dy⟩ else v

theorem interactive_supports_magnify_and_pan (v : View) (f dx dy : Rat) :
    controlsShown true .magnify = true ∧
    (apply true .magnify v (.zoom f)).scale = v.scale * f ∧
    apply true .magnify v (.pan dx dy) = ⟨v.scale, v.tx + dx, v.ty + dy⟩ := by
  simp [controlsShown, apply]

theorem disable_blocks_all (i : Bool) (v : View) (rs : List Request) :
    controlsShown i .disable = false ∧ rs.foldl (apply i .disable) v = v := by
  refine ⟨by simp [controlsShown], ?_⟩
  induction rs generalizing v with
  | nil => rfl
  | cons r rs ih => cases r <;> simp [apply, controlsShown, ih]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Interact"
  let a := "spec:interact.html#EnableZoomAndPanControls"
  [ ⟨``interactive_supports_magnify_and_pan, .spec, s, a, "-",
      ["interact.EnableZoomAndPanControls#1", "interact.EnableZoomAndPanControls#3",
       "attribute.zoomAndPan"],
      "Interactive agents provide magnify/pan controls for zoomAndPan=magnify and honour them."⟩,
    ⟨``disable_blocks_all, .spec, s, a, "-", ["interact.EnableZoomAndPanControls#2"],
      "zoomAndPan=disable hides the controls and no sequence of requests changes the view."⟩ ]

end SvgSkiaLean.Spec.Interact.EnableZoomAndPanControls

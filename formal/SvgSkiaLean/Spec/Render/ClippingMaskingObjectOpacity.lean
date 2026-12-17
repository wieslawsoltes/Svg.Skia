import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §3.4–3.6 Filtering, clipping, masking and opacity in the painters model

  * filters apply to an intermediate canvas initialised to transparent black, onto which the
    element was painted;
  * painting within a clipping region affects only device pixels inside the region;
  * all painting and filtering behaves as if performed on an intermediate transparent canvas
    that is then composited.
-/

namespace SvgSkiaLean.Spec.Render.ClippingMaskingObjectOpacity

/-- Paint `ops` on a fresh transparent canvas, then apply `filter`. -/
def offscreen {C : Type} (transparent : C) (ops : List (C → C)) (filter : C → C) : C :=
  filter (ops.foldl (fun c op => op c) transparent)

theorem filter_on_transparent_canvas {C : Type} (transparent : C) (filter : C → C) (op : C → C) :
    offscreen transparent [] filter = filter transparent ∧
    offscreen transparent [op] id = op transparent := ⟨rfl, rfl⟩

/-- Clipped painting of one pixel: inside the clip region the paint applies, outside the
    destination is unchanged. -/
def clippedPaint {P C : Type} (inClip : P → Bool) (paint : P → C → C) (dst : P → C) (p : P) : C :=
  if inClip p then paint p (dst p) else dst p

theorem clip_limits_painting {P C : Type} (inClip : P → Bool) (paint : P → C → C) (dst : P → C)
    (p : P) (h : inClip p = false) : clippedPaint inClip paint dst p = dst p := by
  simp [clippedPaint, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Render"
  [ ⟨``filter_on_transparent_canvas, .spec, s, "spec:render.html#FilteringPaintRegions", "-",
      ["render.FilteringPaintRegions#1", "render.ClippingMaskingObjectOpacity#2"],
      "Painting and filtering act on an intermediate canvas initialised to transparent black."⟩,
    ⟨``clip_limits_painting, .spec, s, "spec:render.html#ClippingMaskingObjectOpacity", "-",
      ["render.ClippingMaskingObjectOpacity#1"],
      "Painting inside a clip affects only device pixels within the clipping region."⟩ ]

end SvgSkiaLean.Spec.Render.ClippingMaskingObjectOpacity

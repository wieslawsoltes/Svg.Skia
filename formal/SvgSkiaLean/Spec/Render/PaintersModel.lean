import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Masking.Compositing

/-!
  # SVG 1.1 Chapter 3 Rendering model

  Per pixel (premultiplied):
  * painter's model: elements are painted in document order, each on top of the previous ones;
  * a group paints its children onto a transparent temporary canvas, applies its filter, then
    clipping, masking and opacity, and composites the result onto its parent;
  * each graphics element behaves as its own group; shapes paint fill, then stroke, then
    markers;
  * without filter/clip/mask/opacity a group is invisible to the result (associativity of
    source-over), but the order "filter before opacity" matters.
-/

namespace SvgSkiaLean.Spec.Render.PaintersModel
open SvgSkiaLean.Core.Models.Color
open SvgSkiaLean.Spec.Masking.Compositing

/-- Paint a sequence of layers (document order) onto a canvas. -/
def paintAll (canvas : Premul) (layers : List Premul) : Premul :=
  layers.foldl (fun acc l => srcOver l acc) canvas

/-- Later elements are painted over earlier ones. -/
theorem painters_order (c a b : Premul) : paintAll c [a, b] = srcOver b (srcOver a c) := rfl

/-- Group effects applied to the offscreen group result. -/
structure Effects where
  filter : Premul → Premul := id
  clip : Rat := 1
  mask : Rat := 1
  opacity : Rat := 1

def groupResult (e : Effects) (children : List Premul) : Premul :=
  ((e.filter (paintAll Premul.transparent children)).scale e.clip |>.scale e.mask).scale e.opacity

/-- Composite a group onto its parent canvas. -/
def compositeGroup (canvas : Premul) (e : Effects) (children : List Premul) : Premul :=
  srcOver (groupResult e children) canvas

theorem paint_all_append (c : Premul) (xs ys : List Premul) :
    paintAll c (xs ++ ys) = paintAll (paintAll c xs) ys := by
  simp [paintAll, List.foldl_append]

/-- A group without effects renders exactly like its children painted directly. -/
theorem plain_group_transparent (canvas : Premul) (children : List Premul) :
    compositeGroup canvas {} children = paintAll canvas children := by
  simp only [compositeGroup, groupResult, id, premul_scale_one]
  induction children generalizing canvas with
  | nil => simp [paintAll, (src_over_transparent canvas).2]
  | cons x xs ih =>
    have h1 : paintAll Premul.transparent (x :: xs) = paintAll x xs := by
      simp [paintAll, (src_over_transparent x).1]
    rw [h1]
    clear h1 ih
    induction xs generalizing x with
    | nil => rfl
    | cons y ys ih2 =>
      simp only [paintAll, List.foldl_cons] at *
      rw [ih2 (srcOver y x), src_over_assoc]

/-- Clip, mask and opacity commute with each other (all are scalings) … -/
theorem clip_mask_opacity_commute (p : Premul) (c m o : Rat) :
    ((p.scale c).scale m).scale o = ((p.scale o).scale m).scale c := by
  simp only [premul_scale_compose]; congr 1; grind

/-- … but the filter must run first: a filter that forces alpha to 1 (e.g. an `feFlood`-like
    or alpha-table effect) does not commute with opacity. -/
theorem filter_before_opacity :
    let f : Premul → Premul := fun p => ⟨p.r, p.g, p.b, 1⟩
    let p : Premul := ⟨0, 0, 0, 1⟩
    (f (p.scale (1 / 2))).a ≠ ((f p).scale (1 / 2)).a := by
  simp only [Premul.scale]; grind

/-- Shapes: fill, then stroke, then markers (each a layer). -/
def shapeLayers (fill stroke : Premul) (markers : List Premul) : List Premul := fill :: stroke :: markers

theorem fill_stroke_marker_order (c f s : Premul) (ms : List Premul) :
    paintAll c (shapeLayers f s ms) = paintAll (srcOver s (srcOver f c)) ms := rfl

/-- Raster images paint their (premultiplied) pixels inside the image rectangle and nothing
    outside it. -/
def imagePixel (inside : Bool) (px : Premul) : Premul := if inside then px else Premul.transparent

theorem image_outside_transparent (c px : Premul) :
    srcOver (imagePixel false px) c = c := (src_over_transparent c).2

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Render"
  [ ⟨``painters_order, .spec, s, "spec:render.html#PaintersModel", "-",
      ["render.Introduction#1", "render.PaintersModel", "render.RenderingOrder", "render.Introduction", "render.Chapter"],
      "Elements are painted in document order, later ones on top."⟩,
    ⟨``paint_all_append, .spec, s, "spec:render.html#RenderingOrder", "-", ["render.RenderingOrder"],
      "Painting a concatenation equals painting the parts in sequence."⟩,
    ⟨``plain_group_transparent, .spec, s, "spec:render.html#Grouping", "-",
      ["render.Grouping", "render.Elements", "render.ParentCompositing"],
      "A group without filter/clip/mask/opacity equals painting its children directly."⟩,
    ⟨``clip_mask_opacity_commute, .spec, s, "spec:render.html#ClippingMaskingObjectOpacity", "-",
      ["render.ClippingMaskingObjectOpacity"], "Clip, mask and opacity scalings commute."⟩,
    ⟨``filter_before_opacity, .spec, s, "spec:render.html#FilteringPaintRegions", "-",
      ["render.FilteringPaintRegions", "render.ParentCompositing"],
      "Filters are applied before opacity; the order is observable."⟩,
    ⟨``fill_stroke_marker_order, .spec, s, "spec:render.html#PaintingShapesAndText", "-",
      ["render.PaintingShapesAndText", "render.TypesOfGraphicsElements"],
      "Shapes paint fill, then stroke, then markers."⟩,
    ⟨``image_outside_transparent, .spec, s, "spec:render.html#PaintingRasterImages", "-",
      ["render.PaintingRasterImages"],
      "Raster images leave the canvas unchanged outside the image rectangle."⟩ ]

end SvgSkiaLean.Spec.Render.PaintersModel

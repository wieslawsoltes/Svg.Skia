import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Coords.PreserveAspectRatio

/-!
  # SVG 1.1 §5.7 `image`: the viewBox of the referenced content

  Referenced content that clearly identifies a viewBox (an SVG document whose outermost `svg`
  has `viewBox`) is fitted using that viewBox; raster content (and SVG without `viewBox`) uses
  the implicit viewBox `0 0 width height` of its intrinsic size.
-/

namespace SvgSkiaLean.Spec.Struct.ImageElement
open SvgSkiaLean.Spec.Coords.PreserveAspectRatio

inductive ImageContent
  | raster (w h : Rat)
  | svg (viewBox : Option ViewBox) (w h : Rat)

/-- The viewBox used to fit the referenced content into the image rectangle. -/
def contentViewBox : ImageContent → ViewBox
  | .raster w h => ⟨0, 0, w, h⟩
  | .svg (some vb) _ _ => vb
  | .svg none w h => ⟨0, 0, w, h⟩

theorem image_content_view_box (vb : ViewBox) (w h : Rat) :
    contentViewBox (.svg (some vb) w h) = vb ∧ contentViewBox (.raster w h) = ⟨0, 0, w, h⟩ ∧
    contentViewBox (.svg none w h) = ⟨0, 0, w, h⟩ := ⟨rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``image_content_view_box, .spec, "Spec/Struct", "spec:struct.html#ImageElement", "-",
      ["struct.ImageElement#1", "struct.ImageElement#2", "element.image"],
      "image: SVG content uses its own viewBox; raster content the implicit 0 0 w h."⟩ ]

end SvgSkiaLean.Spec.Struct.ImageElement

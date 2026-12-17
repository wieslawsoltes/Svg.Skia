import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §14.3.5 Clipping paths do not change the bounding box

  The bounding box of a clipped element (or of a child of the referencing element) is the one
  of its unclipped geometry; clipping only restricts painting.
-/

namespace SvgSkiaLean.Spec.Masking.ClipPathGeometry

structure Box where
  x0 : Rat
  y0 : Rat
  x1 : Rat
  y1 : Rat
  deriving DecidableEq, Repr

structure Element where
  geometryBox : Box
  clip : Option Box

/-- Bounding box used for `getBBox` and `objectBoundingBox` units. -/
def bbox (e : Element) : Box := e.geometryBox

/-- Painted region: geometry intersected with the clip. -/
def paintedBox (e : Element) : Box :=
  match e.clip with
  | none => e.geometryBox
  | some c => ⟨max e.geometryBox.x0 c.x0, max e.geometryBox.y0 c.y0,
                min e.geometryBox.x1 c.x1, min e.geometryBox.y1 c.y1⟩

theorem clip_keeps_bbox (g c : Box) :
    bbox ⟨g, some c⟩ = bbox ⟨g, none⟩ ∧
    paintedBox ⟨⟨0, 0, 10, 10⟩, some ⟨0, 0, 5, 5⟩⟩ = ⟨0, 0, 5, 5⟩ ∧
    bbox ⟨⟨0, 0, 10, 10⟩, some ⟨0, 0, 5, 5⟩⟩ = ⟨0, 0, 10, 10⟩ := by
  refine ⟨rfl, ?_, rfl⟩
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``clip_keeps_bbox, .spec, "Spec/Masking", "spec:masking.html#clipPath-geometry", "-",
      ["masking.clipPath-geometry#1"],
      "Clipping restricts painting but leaves the element's bounding box unchanged."⟩ ]

end SvgSkiaLean.Spec.Masking.ClipPathGeometry

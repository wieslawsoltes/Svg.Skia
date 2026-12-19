import SvgSkiaLean.Core.Models.Affine
import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §7.11 Object bounding box units: degenerate boxes

  `objectBoundingBox` maps the unit square onto the bounding box with the matrix
  `[w 0 0 h x y]`. The bounding box ignores stroke width, so a horizontal or vertical line has
  zero height or width even when stroked; the matrix is then singular (determinant `w · h = 0`),
  so distinct unit-space points collapse — the reason the keyword should not be used there.
-/

namespace SvgSkiaLean.Spec.Coords.ObjectBoundingBoxUnits

open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Core.Models.Geometry

def bboxMatrix (x y w h : Rat) : Mat := ⟨w, 0, x, 0, h, y⟩

/-- Bounding box `(x, y, w, h)` of a line; stroke width is deliberately ignored. -/
def lineBBox (x1 y1 x2 y2 _strokeWidth : Rat) : Rat × Rat × Rat × Rat :=
  (min x1 x2, min y1 y2, max x1 x2 - min x1 x2, max y1 y2 - min y1 y2)

theorem bbox_det (x y w h : Rat) : (bboxMatrix x y w h).det = w * h := by
  simp only [Mat.det, bboxMatrix]; grind

theorem horizontal_line_degenerate (x1 x2 y sw sw' : Rat) :
    (lineBBox x1 y x2 y sw).2.2.2 = 0 ∧ lineBBox x1 y x2 y sw = lineBBox x1 y x2 y sw' := by
  simp only [lineBBox]; exact ⟨by grind, trivial⟩

theorem zero_extent_singular (x y w h : Rat) (hz : w = 0 ∨ h = 0) :
    (bboxMatrix x y w h).det = 0 ∧ (bboxMatrix x y w h).inv? = none ∧
    ∃ p q : Point, p ≠ q ∧ (bboxMatrix x y w h).map p = (bboxMatrix x y w h).map q := by
  have hd : (bboxMatrix x y w h).det = 0 := by
    rw [bbox_det]; rcases hz with rfl | rfl <;> simp
  refine ⟨hd, (inv_none_iff _).2 hd, ?_⟩
  rcases hz with rfl | rfl
  · exact ⟨⟨0, 0⟩, ⟨1, 0⟩, by simp, by simp [Mat.map, bboxMatrix]⟩
  · exact ⟨⟨0, 0⟩, ⟨0, 1⟩, by simp, by simp [Mat.map, bboxMatrix]⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:coords.html#ObjectBoundingBoxUnits"
  [ ⟨``horizontal_line_degenerate, .spec, "Spec/Coords", a, "-", ["coords.ObjectBoundingBoxUnits#1"],
      "A horizontal line's bounding box has zero height whatever its stroke width."⟩,
    ⟨``zero_extent_singular, .spec, "Spec/Coords", a, "-", ["coords.ObjectBoundingBoxUnits#1"],
      "Zero width or height makes the objectBoundingBox matrix singular and collapses content."⟩ ]

end SvgSkiaLean.Spec.Coords.ObjectBoundingBoxUnits

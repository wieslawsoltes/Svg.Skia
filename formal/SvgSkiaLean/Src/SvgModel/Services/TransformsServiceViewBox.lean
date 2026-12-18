import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # src/Svg.Model/Services/TransformsService.cs — `ToMatrix(SvgViewBox, SvgAspectRatio, x, y, w, h)`

  The implementation builds `T(x,y) · T(fMinX, fMinY) · S(sx, sy)` with
  `sx = sy = min/max(w/vbw, h/vbh)` for meet/slice and alignment offsets added to
  `fMinX = -minX·s`. We prove the alignment, meet-fit and slice-cover properties.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.TransformsServiceViewBox
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

inductive Align | min | mid | max
  deriving DecidableEq, Repr

/-- Offset added to `fMinX` for one axis: `0`, `w/2 - vbw/2·s`, `w - vbw·s`. -/
def alignOffset (a : Align) (w vbw s : Rat) : Rat :=
  match a with
  | .min => 0
  | .mid => w / 2 - vbw / 2 * s
  | .max => w - vbw * s

/-- One-axis mapping produced by the matrix: `p ↦ x + (-minX·s + offset) + s·p`. -/
def axisMap (a : Align) (x w minX vbw s p : Rat) : Rat := x + (-minX * s + alignOffset a w vbw s) + s * p

/-- The full matrix, as the implementation composes it. -/
def viewBoxMatrix (ax ay : Align) (x y w h minX minY vbw vbh s : Rat) : Mat :=
  (Mat.translate x y).concat
    ((Mat.translate (-minX * s + alignOffset ax w vbw s) (-minY * s + alignOffset ay h vbh s)).concat
      (Mat.scale s s))

theorem view_box_matrix_map (ax ay : Align) (x y w h minX minY vbw vbh s : Rat) (p : Point) :
    (viewBoxMatrix ax ay x y w h minX minY vbw vbh s).map p =
      ⟨axisMap ax x w minX vbw s p.x, axisMap ay y h minY vbh s p.y⟩ := by
  simp only [viewBoxMatrix, Mat.map, Mat.concat, Mat.translate, Mat.scale, axisMap, Point.mk.injEq]
  constructor <;> grind

/-- Alignment: `xMin` maps the viewBox left edge to the viewport left edge, `xMid` maps the
    viewBox centre to the viewport centre, `xMax` maps the right edge to the right edge. -/
theorem align_edges (x w minX vbw s : Rat) :
    axisMap .min x w minX vbw s minX = x ∧
    axisMap .mid x w minX vbw s (minX + vbw / 2) = x + w / 2 ∧
    axisMap .max x w minX vbw s (minX + vbw) = x + w := by
  simp only [axisMap, alignOffset]; refine ⟨?_, ?_, ?_⟩ <;> grind

/-- The meet scale `min(w/vbw, h/vbh)` satisfies both fit inequalities. -/
theorem meet_scale_fits {w h vbw vbh : Rat} (hw : 0 < vbw) (hh : 0 < vbh) :
    let s := if w / vbw ≤ h / vbh then w / vbw else h / vbh
    s * vbw ≤ w ∧ s * vbh ≤ h := by
  intro s
  have e1 : w / vbw * vbw = w := Rat.div_mul_cancel (by grind)
  have e2 : h / vbh * vbh = h := Rat.div_mul_cancel (by grind)
  simp only [s]
  split
  · rename_i hle
    refine ⟨by rw [e1]; grind, ?_⟩
    have := Rat.mul_le_mul_of_nonneg_right hle (Rat.le_of_lt hh); rw [e2] at this; exact this
  · rename_i hlt
    have hle : h / vbh ≤ w / vbw := by grind
    refine ⟨?_, by rw [e2]; grind⟩
    have := Rat.mul_le_mul_of_nonneg_right hle (Rat.le_of_lt hw); rw [e1] at this; exact this

/-- The slice scale `max(w/vbw, h/vbh)` covers the viewport in both directions. -/
theorem slice_scale_covers {w h vbw vbh : Rat} (hw : 0 < vbw) (hh : 0 < vbh) :
    let s := if w / vbw ≤ h / vbh then h / vbh else w / vbw
    w ≤ s * vbw ∧ h ≤ s * vbh := by
  intro s
  have e1 : w / vbw * vbw = w := Rat.div_mul_cancel (by grind)
  have e2 : h / vbh * vbh = h := Rat.div_mul_cancel (by grind)
  simp only [s]
  split
  · rename_i hle
    refine ⟨?_, by rw [e2]; grind⟩
    have := Rat.mul_le_mul_of_nonneg_right hle (Rat.le_of_lt hw); rw [e1] at this; exact this
  · rename_i hlt
    have hle : h / vbh ≤ w / vbw := by grind
    refine ⟨by rw [e1]; grind, ?_⟩
    have := Rat.mul_le_mul_of_nonneg_right hle (Rat.le_of_lt hh); rw [e2] at this; exact this

/-- `none`: independent scales map the viewBox exactly onto the viewport (both corners). -/
theorem none_maps_corners {w vbw : Rat} (hw : vbw ≠ 0) (x minX : Rat) :
    axisMap .min x w minX vbw (w / vbw) minX = x ∧
    axisMap .min x w minX vbw (w / vbw) (minX + vbw) = x + w := by
  have e : w / vbw * vbw = w := Rat.div_mul_cancel hw
  simp only [axisMap, alignOffset]; constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/TransformsService/ViewBox"
  let f := "src/Svg.Model/Services/TransformsService.cs"
  [ ⟨``view_box_matrix_map, .impl, s, f, "L418-L506", ["coords.ViewBoxAttribute", "attribute.viewBox"],
      "viewBox matrix T(x,y)·T(minXY)·S(s) maps points by the per-axis affine formula."⟩,
    ⟨``align_edges, .impl, s, f, "L440-L492", ["coords.PreserveAspectRatioAttribute", "attribute.preserveAspectRatio"],
      "xMin/xMid/xMax align the viewBox left edge/centre/right edge with the viewport."⟩,
    ⟨``meet_scale_fits, .impl, s, f, "L434-L438", ["coords.PreserveAspectRatioAttribute"],
      "meet scale min(w/vbw, h/vbh) makes the viewBox fit in the viewport."⟩,
    ⟨``slice_scale_covers, .impl, s, f, "L428-L433", ["coords.PreserveAspectRatioAttribute"],
      "slice scale max(w/vbw, h/vbh) makes the viewBox cover the viewport."⟩,
    ⟨``none_maps_corners, .impl, s, f, "L423-L426", ["coords.PreserveAspectRatioAttribute"],
      "preserveAspectRatio=none maps viewBox corners exactly onto the viewport."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.TransformsServiceViewBox

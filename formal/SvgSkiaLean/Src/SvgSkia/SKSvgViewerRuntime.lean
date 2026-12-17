import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # src/Svg.Skia/SKSvg.ViewerRuntime.cs — zoom/pan viewer transform (`currentScale`, `currentTranslate`).
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgViewerRuntime

open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

/-- `CreateViewerTransformLocked`: `T(tx, ty) · S(s, s)`. -/
def viewer (s tx ty : Rat) : Mat := (Mat.translate tx ty).concat (Mat.scale s s)

/-- Valid scales are positive, so the viewer transform is always invertible and
    `TryGetViewerPicturePoint` succeeds and round-trips `PictureToViewerPoint`. -/
theorem viewer_invertible {s : Rat} (h : 0 < s) (tx ty : Rat) : (viewer s tx ty).inv? ≠ none := by
  rw [ne_eq, inv_none_iff]
  simp only [viewer, Mat.det, Mat.concat, Mat.translate, Mat.scale]
  have := Rat.mul_pos h h; grind

theorem viewer_round_trip {s : Rat} (h : 0 < s) (tx ty : Rat) (p : Point) :
    ∃ i, (viewer s tx ty).inv? = some i ∧ i.map ((viewer s tx ty).map p) = p := by
  cases hi : (viewer s tx ty).inv? with
  | none => exact absurd hi (viewer_invertible h tx ty)
  | some i => exact ⟨i, rfl, inv_map_roundtrip hi p⟩

/-- `ZoomBy(f)` multiplies the scale; `PanBy(d)` adds the delta. -/
theorem zoom_by_compose (s f g : Rat) : s * f * g = s * (f * g) := by grind

theorem pan_by_compose (t d e : Rat) : t + d + e = t + (d + e) := by grind

/-- `ResetViewerTransform` (scale 1, translate 0) is the identity matrix. -/
theorem reset_is_identity : viewer 1 0 0 = Mat.id := by
  apply Mat.ext' <;> simp only [viewer, Mat.concat, Mat.translate, Mat.scale, Mat.id] <;> grind

/-- `zoomAndPan="disable"` rejects every non-identity transform. -/
def accepts (enabled : Bool) (s tx ty : Rat) : Bool := enabled || (s == 1 && tx == 0 && ty == 0)

theorem disabled_only_identity (s tx ty : Rat) (h : accepts false s tx ty = true) : s = 1 ∧ tx = 0 ∧ ty = 0 := by
  simp [accepts] at h; exact ⟨h.1.1, h.1.2, h.2⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvgViewerRuntime"
  [
    ⟨``viewer_invertible, .impl, s, "src/Svg.Skia/SKSvg.ViewerRuntime.cs", "L325-L340", ["interact.EnableZoomAndPanControls", "attribute.zoomAndPan"],
      "Viewer transforms with valid (positive) scale are invertible."⟩,
    ⟨``viewer_round_trip, .impl, s, "src/Svg.Skia/SKSvg.ViewerRuntime.cs", "L281-L289", ["struct.InterfaceSVGSVGElement"],
      "Viewer -> picture point mapping round-trips."⟩,
    ⟨``zoom_by_compose, .impl, s, "src/Svg.Skia/SKSvg.ViewerRuntime.cs", "L219-L236", [],
      "Successive ZoomBy calls compose multiplicatively."⟩,
    ⟨``pan_by_compose, .impl, s, "src/Svg.Skia/SKSvg.ViewerRuntime.cs", "L247-L264", [],
      "Successive PanBy calls compose additively."⟩,
    ⟨``reset_is_identity, .impl, s, "src/Svg.Skia/SKSvg.ViewerRuntime.cs", "L276-L279", [],
      "ResetViewerTransform yields the identity."⟩,
    ⟨``disabled_only_identity, .impl, s, "src/Svg.Skia/SKSvg.ViewerRuntime.cs", "L305-L353", ["interact.EnableZoomAndPanControls"],
      "zoomAndPan=disable only accepts the identity transform."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgViewerRuntime

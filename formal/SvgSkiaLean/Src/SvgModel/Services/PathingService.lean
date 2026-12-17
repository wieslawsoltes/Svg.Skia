import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgModel.Services.SvgGeometryService

/-!
  # src/Svg.Model/Services/PathingService.cs — path data conversion and clip-path shapes

  * `Reflect(point, mirror)` computes the smooth-curve control point (S/T commands).
  * `ToAbsolute` resolves relative coordinates against the current point.
  * `ToPath(SvgRectangle)` (used by clip paths in `MaskingService` and `SvgSceneClipCompiler`)
    reads radii through `SvgRectangle.CornerRadiusX/Y`, whose getters treat an explicit `0` as
    "unset" and substitute the other radius. Rendering goes through
    `SvgGeometryService.CreateRectanglePath`, which distinguishes `auto` from `0`.
    DEFECT: `<rect rx="0" ry="5">` renders with square corners but clips with rounded ones.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PathingService
open SvgSkiaLean.Src.SvgModel.Services.SvgGeometryService

/-- `Reflect`: `m + (m ≥ p ? |m-p| : -|m-p|)`. -/
def reflect (p m : Rat) : Rat :=
  let d := if m - p < 0 then -(m - p) else m - p
  m + (if m ≥ p then d else -d)

/-- The reflected control point is the point mirror of `p` about `m`: `2m - p` (SVG 1.1 §8.3.6). -/
theorem reflect_is_point_mirror (p m : Rat) : reflect p m = 2 * m - p := by
  unfold reflect; split <;> split <;> grind

/-- `ToAbsolute` (non-NaN case): relative coordinates add the current point. -/
def toAbsolute (v : Rat) (isRelative : Bool) (start : Rat) : Rat := if isRelative then v + start else v

theorem to_absolute_relative_shift (v s t : Rat) : toAbsolute (toAbsolute v true s) true t = v + (s + t) := by
  simp only [toAbsolute, ite_true]; grind

/-- `SvgRectangle.CornerRadiusX/Y` getters (external SVG library): an explicit `0` with a positive
    other radius returns the other radius. -/
def getterRadii (rx ry : Rat) : Rat × Rat :=
  ((if rx = 0 ∧ ry > 0 then ry else rx), (if ry = 0 ∧ rx > 0 then rx else ry))

/-- `PathingService.ToPath(SvgRectangle)` radius logic applied to the getter values. -/
def clipPathRadii (rx ry : Rat) : Rat × Rat :=
  let (a, b) := getterRadii rx ry
  if a = 0 ∨ b = 0 then (0, 0) else (a, b)

/-- DEFECT: explicit `rx="0" ry="5"` — rendered rect has square corners, the clip-path rect is
    rounded `(5, 5)`. -/
theorem clip_rect_explicit_zero_radius_mismatch :
    implRadii (some 0) (some 5) = (0, 0) ∧ clipPathRadii 0 5 = (5, 5) := by
  refine ⟨by simp [implRadii], ?_⟩
  simp only [clipPathRadii, getterRadii]
  have h1 : (0 : Rat) = 0 ∧ (5 : Rat) > 0 := ⟨rfl, by grind⟩
  have h2 : ¬ ((5 : Rat) = 0 ∧ (0 : Rat) > 0) := by grind
  simp only [h1, h2, and_self, ite_true, ite_false]
  simp

/-- For two positive radii the clip path and the rendered rectangle agree (before clamping). -/
theorem clip_rect_positive_radii_agree {x y : Rat} (hx : 0 < x) (hy : 0 < y) :
    clipPathRadii x y = implRadii (some x) (some y) := by
  have nx : ¬ x = 0 := by grind
  have ny : ¬ y = 0 := by grind
  have nx' : ¬ x < 0 := by grind
  have ny' : ¬ y < 0 := by grind
  simp [clipPathRadii, getterRadii, implRadii, nx, ny, nx', ny']

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PathingService"
  let f := "src/Svg.Model/Services/PathingService.cs"
  [ ⟨``reflect_is_point_mirror, .impl, s, f, "L219-L228", ["paths.PathDataCubicBezierCommands", "paths.PathDataQuadraticBezierCommands"],
      "S/T control-point reflection equals 2*current - previous control."⟩,
    ⟨``to_absolute_relative_shift, .impl, s, f, "L230-L251", ["paths.PathDataGeneralInformation", "attribute.d"],
      "Relative coordinates compose additively with the current point."⟩,
    ⟨``clip_rect_explicit_zero_radius_mismatch, .impl, s, f, "L561-L634", ["shapes.RectElement", "masking.EstablishingANewClippingPath"],
      "DEFECT: rect rx=0 ry=5 renders square but clips rounded (explicit 0 treated as unset)."⟩,
    ⟨``clip_rect_positive_radii_agree, .impl, s, f, "L561-L634", ["shapes.RectElement"],
      "Clip-path and rendered rects agree for positive radii."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PathingService

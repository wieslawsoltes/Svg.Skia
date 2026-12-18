import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # src/ShimSkiaSharp/Editing/SKPathEditingExtensions.cs

  `SKPath.Transform(matrix)` for axis-aligned matrices rewrites every command. Points are mapped
  exactly (`MapPoint`), but `ArcTo` is rewritten as `rx·|sx|, ry·|sy|` with the *same*
  `XAxisRotate` — correct only when the arc's ellipse is axis aligned. We prove the point
  rewrite exact and give a counterexample for rotated arcs under non-uniform scale.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.Editing.SKPathEditingExtensions
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

/-- `IsAxisAligned`: no skew (perspective fixed). -/
def axisAligned (m : Mat) : Prop := m.kx = 0 ∧ m.ky = 0

/-- MoveTo/LineTo/QuadTo/CubicTo control points are mapped with `MapPoint`; composing two
    transforms equals transforming by the concatenation. -/
theorem point_rewrite_composes (a b : Mat) (p : Point) : a.map (b.map p) = (a.concat b).map p :=
  (map_concat a b p).symm

/-- Point on an ellipse with radii `rx, ry`, x-axis rotation `(c, s)` and parameter `(ct, st)`. -/
def ellipsePt (rx ry c s ct st : Rat) : Point :=
  ⟨c * rx * ct - s * ry * st, s * rx * ct + c * ry * st⟩

/-- Axis-aligned arcs (`XAxisRotate = 0`) are transformed exactly by `rx·sx, ry·sy`. -/
theorem axis_aligned_arc_rewrite_exact (rx ry sx sy ct st : Rat) :
    (Mat.scale sx sy).map (ellipsePt rx ry 1 0 ct st) = ellipsePt (rx * sx) (ry * sy) 1 0 ct st := by
  simp only [Mat.map, Mat.scale, ellipsePt, Point.mk.injEq]; constructor <;> grind

/-- Why the scale-only rewrite is insufficient (fixed in #586 by the SVD branch): take a unit circle drawn as an arc with `XAxisRotate = 90°` and transform it by
    `scale(2,1)`. The true image is an ellipse with x-radius 2 containing `(2, 0)`, but the
    rewritten arc `(rx·2, ry·1, rotate 90°)` has x-extent 1, so `(2, 0)` is on it for no
    parameter. -/
theorem rotated_arc_nonuniform_scale_counterexample :
    (Mat.scale 2 1).map (ellipsePt 1 1 0 1 0 (-1)) = ⟨2, 0⟩ ∧
    ∀ ct st : Rat, ct * ct + st * st = 1 → ellipsePt (1 * 2) (1 * 1) 0 1 ct st ≠ ⟨2, 0⟩ := by
  refine ⟨by simp only [Mat.map, Mat.scale, ellipsePt, Point.mk.injEq]; constructor <;> grind, ?_⟩
  intro ct st h heq
  simp only [ellipsePt, Point.mk.injEq] at heq
  obtain ⟨h1, h2⟩ := heq
  have : st = -2 := by grind
  subst this
  have : ct = 0 := by grind
  subst this; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/Editing/SKPathEditingExtensions"
  let f := "src/ShimSkiaSharp/Editing/SKPathEditingExtensions.cs"
  [ ⟨``point_rewrite_composes, .impl, s, f, "L56-L110", ["coords.NestedTransformations"],
      "Point command rewrite by MapPoint composes like matrix concatenation."⟩,
    ⟨``axis_aligned_arc_rewrite_exact, .impl, s, f, "L110-L132", ["paths.PathDataEllipticalArcCommands"],
      "Arc rewrite rx*|sx|, ry*|sy| is exact for XAxisRotate = 0."⟩,
    ⟨``rotated_arc_nonuniform_scale_counterexample, .impl, s, f, "L189-L226", ["paths.PathDataEllipticalArcCommands"], "The naive rx·|sx|, ry·|sy| rewrite is wrong for rotated arcs, so rotated arcs use the SVD branch (#586)."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.Editing.SKPathEditingExtensions

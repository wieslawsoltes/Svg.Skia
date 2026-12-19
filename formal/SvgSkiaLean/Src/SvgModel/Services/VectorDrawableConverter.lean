import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # src/Svg.Model/Services/VectorDrawableConverter.cs — Android VectorDrawable group transforms

  `BuildGroupTransform` emits `matrix(m11 m12 m21 m22 m31 m32)` with
  `m11 = sx·cos, m12 = sx·sin, m21 = -sy·sin, m22 = sy·cos`,
  `m31 = tx + px - px·sx·cos + py·sy·sin`, `m32 = ty + py - px·sx·sin - py·sy·cos`.
  We prove it equals Android's `T(t + p) · R(θ) · S(sx, sy) · T(-p)`.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.VectorDrawableConverter
open SvgSkiaLean.Core.Models.Affine

def groupMatrix (c s sx sy px py tx ty : Rat) : Mat :=
  Mat.ofSvg (sx * c) (sx * s) (-sy * s) (sy * c)
    (tx + px - px * sx * c + py * sy * s) (ty + py - px * sx * s - py * sy * c)

theorem group_matrix_composition (c s sx sy px py tx ty : Rat) :
    groupMatrix c s sx sy px py tx ty =
      (((Mat.translate (tx + px) (ty + py)).concat (Mat.rotCS c s)).concat (Mat.scale sx sy)).concat
        (Mat.translate (-px) (-py)) := by
  apply Mat.ext' <;> simp only [groupMatrix, Mat.ofSvg, Mat.concat, Mat.translate, Mat.rotCS, Mat.scale] <;> grind

/-- The identity early return (`rotation = 0`, unit scale, zero pivot/translation) is sound. -/
theorem identity_group_is_identity : groupMatrix 1 0 1 1 0 0 0 0 = Mat.id := by
  apply Mat.ext' <;> simp only [groupMatrix, Mat.ofSvg, Mat.id] <;> grind

/-- Rotation/scale about the pivot keeps the pivot fixed (up to the translation). -/
theorem pivot_maps_to_pivot_plus_translation (c s sx sy px py tx ty : Rat) :
    (groupMatrix c s sx sy px py tx ty).map ⟨px, py⟩ = ⟨px + tx, py + ty⟩ := by
  simp only [groupMatrix, Mat.ofSvg, Mat.map, SvgSkiaLean.Core.Models.Geometry.Point.mk.injEq]
  constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/VectorDrawableConverter"
  let f := "src/Svg.Model/Services/VectorDrawableConverter.cs"
  [ ⟨``group_matrix_composition, .impl, s, f, "L314-L355", ["coords.TransformAttribute"],
      "VectorDrawable group matrix equals T(t+p)·R·S·T(-p)."⟩,
    ⟨``identity_group_is_identity, .impl, s, f, "L324-L333", [], "Identity groups produce no transform."⟩,
    ⟨``pivot_maps_to_pivot_plus_translation, .impl, s, f, "L314-L355", [],
      "Group rotation/scale pivot is fixed up to translation."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.VectorDrawableConverter

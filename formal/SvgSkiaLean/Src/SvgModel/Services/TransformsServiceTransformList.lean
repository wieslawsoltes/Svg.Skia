import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # src/Svg.Model/Services/TransformsService.cs — `ToMatrix(SvgTransformCollection)`, `ApplyTransformOrigin`

  The transform list is folded left-to-right with `PreConcat`, starting from identity; each
  entry is converted to a matrix (`matrix`, `rotate(a cx cy)`, `scale`, `skewX/Y` via `tan`,
  `translate`). `transform-origin` conjugates with `T(o)·M·T(-o)`.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.TransformsServiceTransformList
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

/-- `foreach … skMatrixTotal = skMatrixTotal.PreConcat(m)`. -/
def foldList (ms : List Mat) : Mat := ms.foldl Mat.concat Mat.id

theorem fold_list_append (a b : List Mat) : foldList (a ++ b) = (foldList a).concat (foldList b) := by
  unfold foldList
  suffices h : ∀ acc, (a ++ b).foldl Mat.concat acc = (a.foldl Mat.concat acc).concat (b.foldl Mat.concat Mat.id) by
    simpa using h Mat.id
  intro acc
  rw [List.foldl_append]
  generalize a.foldl Mat.concat acc = x
  induction b generalizing x with
  | nil => simp [concat_id_right]
  | cons m ms ih =>
      simp only [List.foldl_cons]
      rw [ih (x.concat m), ih (Mat.id.concat m), concat_id_left, concat_assoc]

/-- SVG semantics: `transform="t1 t2 … tn"` maps a point by applying `tn` first, then … `t1`. -/
def applyRightmostFirst (ms : List Mat) (p : Point) : Point := ms.foldr (fun m q => m.map q) p

theorem transform_list_semantics (ms : List Mat) (p : Point) :
    (foldList ms).map p = applyRightmostFirst ms p := by
  induction ms generalizing p with
  | nil => simp [foldList, applyRightmostFirst, map_id]
  | cons m ms ih =>
      have : foldList (m :: ms) = m.concat (foldList ms) := by
        have := fold_list_append [m] ms
        simpa [foldList, concat_id_left] using this
      rw [this, map_concat, ih]; rfl

/-- `rotate(a, cx, cy)` (`CreateRotationDegrees(a, cx, cy)`) equals
    `translate(cx,cy) · rotate(a) · translate(-cx,-cy)` as the spec defines. -/
theorem rotate_about_center (c s cx cy : Rat) :
    Mat.rotCSAbout c s cx cy =
      ((Mat.translate cx cy).concat (Mat.rotCS c s)).concat (Mat.translate (-cx) (-cy)) := by
  apply Mat.ext' <;> simp only [Mat.rotCSAbout, Mat.concat, Mat.translate, Mat.rotCS] <;> grind

/-- `ApplyTransformOrigin`: `T(o)·M·T(-o)` applies `M` around the origin point `o`. -/
def withOrigin (ox oy : Rat) (m : Mat) : Mat :=
  ((Mat.translate ox oy).concat m).concat (Mat.translate (-ox) (-oy))

theorem transform_origin_fixes_origin_for_linear (ox oy : Rat) (m : Mat) (h1 : m.tx = 0) (h2 : m.ty = 0) :
    (withOrigin ox oy m).map ⟨ox, oy⟩ = ⟨ox, oy⟩ := by
  simp only [withOrigin, Mat.map, Mat.concat, Mat.translate, h1, h2, Point.mk.injEq]
  constructor <;> grind

/-- An identity transform ignores `transform-origin` (the `IsIdentity` early return is sound). -/
theorem transform_origin_identity (ox oy : Rat) : withOrigin ox oy Mat.id = Mat.id := by
  apply Mat.ext' <;> simp only [withOrigin, Mat.concat, Mat.translate, Mat.id] <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/TransformsService/TransformList"
  let f := "src/Svg.Model/Services/TransformsService.cs"
  [ ⟨``fold_list_append, .impl, s, f, "L167-L220", ["coords.TransformAttribute", "attribute.transform"],
      "Folding a transform list with PreConcat is a monoid homomorphism."⟩,
    ⟨``transform_list_semantics, .impl, s, f, "L167-L220", ["coords.TransformAttribute", "coords.NestedTransformations", "coords.InterfaceSVGTransformList"],
      "The folded matrix applies the rightmost transform first, as SVG requires."⟩,
    ⟨``rotate_about_center, .impl, s, f, "L186-L191", ["coords.TransformAttribute"],
      "rotate(a cx cy) = translate(cx,cy) rotate(a) translate(-cx,-cy)."⟩,
    ⟨``transform_origin_fixes_origin_for_linear, .impl, s, f, "L232-L247", [],
      "transform-origin conjugation keeps the origin fixed for linear transforms."⟩,
    ⟨``transform_origin_identity, .impl, s, f, "L238-L242", [],
      "Identity transforms are unaffected by transform-origin (early return is sound)."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.TransformsServiceTransformList

import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # SVG 1.1 §7.4–7.6 transform attribute and §7.15 `SVGMatrix` / `SVGTransform` / `SVGPoint`

  Transform functions with exact trigonometric parameters: a rotation is given by its exact
  `(cos, sin)` pair, a skew by `tan`. A `<transform-list>` is the left-to-right product
  `T₁ · T₂ · … · Tₙ`, so the *last* function is applied to the content first; nesting
  `<g transform="A"><g transform="B">` is the same as `transform="A B"`.
-/

namespace SvgSkiaLean.Spec.Coords.Transforms
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

inductive TransformFn
  | matrix (a b c d e f : Rat)
  | translate (tx : Rat) (ty : Option Rat)
  /-- `scale(sx [sy])`. -/
  | scale (sx : Rat) (sy : Option Rat)
  /-- `rotate(angle [cx cy])` with `c = cos angle`, `s = sin angle`. -/
  | rotate (c s : Rat) (center : Option (Rat × Rat))
  /-- `skewX(angle)` with `t = tan angle`. -/
  | skewX (t : Rat)
  | skewY (t : Rat)
  deriving Repr, DecidableEq

/-- Matrix of a single transform function (`matrix(a b c d e f)` convention). -/
def TransformFn.toMat : TransformFn → Mat
  | .matrix a b c d e f => Mat.ofSvg a b c d e f
  | .translate tx ty => Mat.translate tx (ty.getD 0)
  | .scale sx sy => Mat.scale sx (sy.getD sx)
  | .rotate c s none => Mat.rotCS c s
  | .rotate c s (some (cx, cy)) =>
      ((Mat.translate cx cy).concat (Mat.rotCS c s)).concat (Mat.translate (-cx) (-cy))
  | .skewX t => Mat.ofSvg 1 0 t 1 0 0
  | .skewY t => Mat.ofSvg 1 t 0 1 0 0

/-- `<transform-list>` as the product `T₁ · … · Tₙ` (empty list = identity). -/
def transformListMat : List TransformFn → Mat
  | [] => Mat.id
  | f :: fs => f.toMat.concat (transformListMat fs)

/-- `SVG_TRANSFORM_*` type code. -/
def TransformFn.code : TransformFn → Nat
  | .matrix .. => 1 | .translate .. => 2 | .scale .. => 3 | .rotate .. => 4
  | .skewX _ => 5 | .skewY _ => 6

/-- Each function equals its `matrix(...)` form (§7.5): `translate(tx [ty=0])`,
    `scale(sx [sy=sx])`, `rotate(a)`, `skewX(a)`, `skewY(a)`. -/
theorem functions_as_matrices (tx ty sx sy c s t : Rat) :
    (TransformFn.translate tx (some ty)).toMat = Mat.ofSvg 1 0 0 1 tx ty ∧
    (TransformFn.translate tx none).toMat = Mat.ofSvg 1 0 0 1 tx 0 ∧
    (TransformFn.scale sx (some sy)).toMat = Mat.ofSvg sx 0 0 sy 0 0 ∧
    (TransformFn.scale sx none).toMat = Mat.ofSvg sx 0 0 sx 0 0 ∧
    (TransformFn.rotate c s none).toMat = Mat.ofSvg c s (-s) c 0 0 ∧
    (TransformFn.skewX t).toMat = Mat.ofSvg 1 0 t 1 0 0 ∧
    (TransformFn.skewY t).toMat = Mat.ofSvg 1 t 0 1 0 0 := by
  simp [TransformFn.toMat, Mat.ofSvg, Mat.translate, Mat.scale, Mat.rotCS]

/-- `rotate(a, cx, cy)` = `translate(cx, cy) rotate(a) translate(-cx, -cy)`; it fixes the
    centre and equals the pivoted rotation matrix. -/
theorem rotate_about_center (c s cx cy : Rat) :
    (TransformFn.rotate c s (some (cx, cy))).toMat = Mat.rotCSAbout c s cx cy ∧
    (TransformFn.rotate c s (some (cx, cy))).toMat.map ⟨cx, cy⟩ = ⟨cx, cy⟩ := by
  have h : (TransformFn.rotate c s (some (cx, cy))).toMat = Mat.rotCSAbout c s cx cy := by
    simp only [TransformFn.toMat]
    ext <;> simp only [Mat.concat, Mat.translate, Mat.rotCS, Mat.rotCSAbout] <;> grind
  exact ⟨h, by rw [h]; exact rot_about_fixes_pivot c s cx cy⟩

/-- `matrix(a b c d e f)` maps `(x, y)` to `(a x + c y + e, b x + d y + f)`. -/
theorem matrix_maps (a b c d e f : Rat) (p : Point) :
    (TransformFn.matrix a b c d e f).toMat.map p = ⟨a * p.x + c * p.y + e, b * p.x + d * p.y + f⟩ :=
  of_svg_map a b c d e f p

/-- In a list the rightmost function is applied to the content first. -/
theorem list_applies_right_to_left (f : TransformFn) (fs : List TransformFn) (p : Point) :
    (transformListMat (f :: fs)).map p = f.toMat.map ((transformListMat fs).map p) :=
  map_concat _ _ _

/-- §7.6 nested transformations: `<g transform="A"><g transform="B">` ≡ `transform="A B"`. -/
theorem nested_equals_concatenated (a b : List TransformFn) :
    transformListMat (a ++ b) = (transformListMat a).concat (transformListMat b) := by
  induction a with
  | nil => simp [transformListMat, concat_id_left]
  | cons f fs ih => simp only [List.cons_append, transformListMat, ih, concat_assoc]

theorem empty_list_identity : transformListMat [] = Mat.id := rfl

/-- `translate(a) translate(b)` collapses; `scale(0)` makes the element non-invertible. -/
theorem translate_compose (a b c d : Rat) :
    transformListMat [.translate a (some b), .translate c (some d)] =
      Mat.translate (a + c) (b + d) := by
  simp only [transformListMat, TransformFn.toMat, Option.getD_some, concat_id_right,
    translate_concat]

/-- `SVG_TRANSFORM_*` codes 1..6. -/
theorem transform_type_codes :
    [TransformFn.matrix 1 0 0 1 0 0, .translate 0 none, .scale 1 none, .rotate 1 0 none,
      .skewX 0, .skewY 0].map TransformFn.code = [1, 2, 3, 4, 5, 6] := by decide

/-- `SVGTransformList.consolidate()`: a single `matrix` with the product. -/
def consolidate (fs : List TransformFn) : TransformFn :=
  let m := transformListMat fs
  .matrix m.sx m.ky m.kx m.sy m.tx m.ty

theorem consolidate_preserves (fs : List TransformFn) :
    transformListMat [consolidate fs] = transformListMat fs := by
  simp only [consolidate, transformListMat, TransformFn.toMat, concat_id_right, Mat.ofSvg]

/-! ### `SVGMatrix` operations: each post-multiplies (`this · X`). -/

def svgMultiply (m n : Mat) : Mat := m.concat n
def svgTranslate (m : Mat) (x y : Rat) : Mat := m.concat (Mat.translate x y)
def svgScaleNonUniform (m : Mat) (sx sy : Rat) : Mat := m.concat (Mat.scale sx sy)
def svgFlipX (m : Mat) : Mat := m.concat (Mat.scale (-1) 1)
def svgFlipY (m : Mat) : Mat := m.concat (Mat.scale 1 (-1))

/-- `rotateFromVector(x, y)`, given `r = |(x, y)|` (`r > 0`, `r² = x² + y²`); raises
    `SVG_INVALID_VALUE_ERR` when either coordinate is zero. -/
def svgRotateFromVector (m : Mat) (x y r : Rat) : Option Mat :=
  if x = 0 ∨ y = 0 then none else some (m.concat (Mat.rotCS (x / r) (y / r)))

/-- `SVGPoint.matrixTransform(m)`. -/
def matrixTransform (p : Point) (m : Mat) : Point := m.map p

theorem svg_matrix_ops (m : Mat) (x y : Rat) (p : Point) :
    matrixTransform p (svgTranslate m x y) = matrixTransform ⟨p.x + x, p.y + y⟩ m ∧
    svgFlipX (svgFlipX m) = m ∧ svgFlipY (svgFlipY m) = m ∧
    svgScaleNonUniform m 1 1 = m := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp only [matrixTransform, svgTranslate, map_concat]; simp [Mat.map, Mat.translate]
    constructor <;> grind
  all_goals (simp only [svgFlipX, svgFlipY, svgScaleNonUniform]
             ext <;> simp only [Mat.concat, Mat.scale] <;> grind)

/-- `multiply` is associative and `inverse` (when defined) is a two-sided inverse. -/
theorem svg_multiply_inverse (a b c : Mat) :
    svgMultiply (svgMultiply a b) c = svgMultiply a (svgMultiply b c) ∧
    (∀ i, a.inv? = some i → svgMultiply a i = Mat.id ∧ svgMultiply i a = Mat.id) :=
  ⟨concat_assoc a b c, fun _ h => ⟨inv_concat_right h, inv_concat_left h⟩⟩

/-- `rotateFromVector` raises for a zero coordinate and otherwise post-multiplies a proper
    rotation (determinant 1). -/
theorem rotate_from_vector_spec (m : Mat) (x y r : Rat) (hr : r ≠ 0)
    (hr2 : r * r = x * x + y * y) :
    svgRotateFromVector m 0 y r = none ∧ svgRotateFromVector m x 0 r = none ∧
    (x ≠ 0 → y ≠ 0 → ∃ n, svgRotateFromVector m x y r = some n ∧ n.det = m.det) := by
  refine ⟨by simp [svgRotateFromVector], by simp [svgRotateFromVector], fun hx hy => ?_⟩
  refine ⟨m.concat (Mat.rotCS (x / r) (y / r)), by simp [svgRotateFromVector, hx, hy], ?_⟩
  rw [det_concat, rot_det_one]
  · grind
  · have : x / r * (x / r) + y / r * (y / r) = (x * x + y * y) / (r * r) := by grind
    rw [this, ← hr2]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Coords"
  let t := "spec:coords.html#TransformAttribute"
  let m := "spec:coords.html#InterfaceSVGMatrix"
  [ ⟨``functions_as_matrices, .spec, s, t, "-",
      ["coords.TransformAttribute", "coords.EstablishingANewUserSpace", "attribute.transform"],
      "translate/scale/rotate/skewX/skewY equal their matrix(a b c d e f) forms with defaults."⟩,
    ⟨``rotate_about_center, .spec, s, t, "-", ["coords.TransformAttribute", "attribute.transform"],
      "rotate(a cx cy) = translate(cx cy) rotate(a) translate(-cx -cy), fixing the centre."⟩,
    ⟨``matrix_maps, .spec, s, "spec:coords.html#EstablishingANewUserSpace", "-",
      ["coords.EstablishingANewUserSpace", "coords.TransformAttribute"],
      "matrix(a b c d e f) maps (x,y) to (ax+cy+e, bx+dy+f)."⟩,
    ⟨``list_applies_right_to_left, .spec, s, t, "-",
      ["coords.TransformAttribute", "types.InterfaceSVGTransformable"],
      "A transform list is the left-to-right product; the last function applies first."⟩,
    ⟨``nested_equals_concatenated, .spec, s, "spec:coords.html#NestedTransformations", "-",
      ["coords.NestedTransformations", "coords.TransformAttribute", "struct.GElement"],
      "Nested transform attributes equal one concatenated transform list."⟩,
    ⟨``empty_list_identity, .spec, s, t, "-", ["coords.TransformAttribute"],
      "An empty transform list is the identity."⟩,
    ⟨``translate_compose, .spec, s, t, "-", ["coords.TransformAttribute"],
      "Consecutive translations compose additively."⟩,
    ⟨``transform_type_codes, .spec, s, "spec:coords.html#InterfaceSVGTransform", "-",
      ["coords.InterfaceSVGTransform"], "SVG_TRANSFORM_* codes are 1..6."⟩,
    ⟨``consolidate_preserves, .spec, s, "spec:coords.html#InterfaceSVGTransformList", "-",
      ["coords.InterfaceSVGTransformList", "coords.InterfaceSVGTransform"],
      "SVGTransformList.consolidate yields a single equivalent matrix transform."⟩,
    ⟨``svg_matrix_ops, .spec, s, m, "-", ["coords.InterfaceSVGMatrix", "coords.InterfaceSVGPoint"],
      "SVGMatrix.translate post-multiplies; flipX/flipY are involutions; matrixTransform maps."⟩,
    ⟨``svg_multiply_inverse, .spec, s, m, "-", ["coords.InterfaceSVGMatrix"],
      "SVGMatrix.multiply is associative; inverse is two-sided when defined."⟩,
    ⟨``rotate_from_vector_spec, .spec, s, m, "-", ["coords.InterfaceSVGMatrix"],
      "rotateFromVector raises on a zero coordinate, else post-multiplies a rotation."⟩ ]

end SvgSkiaLean.Spec.Coords.Transforms

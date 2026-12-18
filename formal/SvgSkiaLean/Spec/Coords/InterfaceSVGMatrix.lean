import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # SVG 1.1 §7.17 `SVGMatrix.rotateFromVector(x, y)`

  Both vector coordinates must not be zero; otherwise `SVG_INVALID_VALUE_ERR` is raised. With
  valid arguments the post-multiplied rotation turns the x axis onto the direction of `(x, y)`
  and preserves area (determinant 1). `n` is the vector length (`n² = x² + y²`, `n > 0`).
-/

namespace SvgSkiaLean.Spec.Coords.InterfaceSVGMatrix

open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Core.Models.Geometry

inductive SvgError | invalidValue
  deriving DecidableEq, Repr

def rotateFromVector (m : Mat) (x y n : Rat) : Except SvgError Mat :=
  if x = 0 ∨ y = 0 then .error .invalidValue else .ok (m.concat (Mat.rotCS (x / n) (y / n)))

theorem rotate_from_vector_zero_rejected (m : Mat) (x y n : Rat) :
    (x = 0 ∨ y = 0) ↔ rotateFromVector m x y n = .error .invalidValue := by
  unfold rotateFromVector
  split <;> simp_all

theorem rotate_from_vector_direction (x y n : Rat) (hn : n ≠ 0) (hlen : n * n = x * x + y * y)
    (hx : x ≠ 0) (hy : y ≠ 0) :
    rotateFromVector Mat.id x y n = .ok (Mat.rotCS (x / n) (y / n)) ∧
    (Mat.rotCS (x / n) (y / n)).map ⟨n, 0⟩ = ⟨x, y⟩ ∧ (Mat.rotCS (x / n) (y / n)).det = 1 := by
  refine ⟨by simp [rotateFromVector, hx, hy, concat_id_left], ?_, ?_⟩
  · simp only [Mat.map, Mat.rotCS, Point.mk.injEq]; constructor <;> grind
  · simp only [Mat.det, Mat.rotCS]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:coords.html#InterfaceSVGMatrix"
  [ ⟨``rotate_from_vector_zero_rejected, .spec, "Spec/Coords", a, "-", ["coords.InterfaceSVGMatrix#1"],
      "rotateFromVector raises SVG_INVALID_VALUE_ERR exactly when x or y is zero."⟩,
    ⟨``rotate_from_vector_direction, .spec, "Spec/Coords", a, "-", ["coords.InterfaceSVGMatrix#1"],
      "Valid arguments give an area-preserving rotation onto the direction of (x, y)."⟩ ]

end SvgSkiaLean.Spec.Coords.InterfaceSVGMatrix

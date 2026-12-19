import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §13.2.1 Gradients are part of the referencing element's geometry

  A graphics element painted with a gradient takes a copy of the gradient vector and normal as
  part of its own geometry: any transformation of the element moves the gradient with it, so
  the colour at a transformed point equals the colour at the original point.
-/

namespace SvgSkiaLean.Spec.Pservers.GradientsIntroduction

/-- Paint seen after transforming geometry and gradient by `m` (with inverse `mInv`). -/
def transformedPaint {P C : Type} (grad : P → C) (mInv : P → P) (q : P) : C := grad (mInv q)

theorem gradient_moves_with_geometry {P C : Type} (grad : P → C) (m mInv : P → P)
    (h : ∀ p, mInv (m p) = p) (p : P) : transformedPaint grad mInv (m p) = grad p := by
  simp [transformedPaint, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``gradient_moves_with_geometry, .spec, "Spec/Pservers", "spec:pservers.html#GradientsIntroduction",
      "-", ["pservers.GradientsIntroduction#2"],
      "A gradient is transformed together with the geometry that references it."⟩ ]

end SvgSkiaLean.Spec.Pservers.GradientsIntroduction

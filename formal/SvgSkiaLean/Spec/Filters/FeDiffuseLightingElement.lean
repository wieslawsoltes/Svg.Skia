import SvgSkiaLean.Spec.Filters.FeConvolveMatrixElement

/-!
  # SVG 1.1 §15.14 `feDiffuseLighting`: resolution independence and resampling

  The surface normal is computed with Sobel-style differences spaced by `kernelUnitLength`
  (or one intermediate/device pixel). Only an explicit `filterRes` and/or `kernelUnitLength`
  makes that spacing — hence the lighting result — independent of device resolution. When the
  bump map must be resampled, bilinear interpolation is a recommended technique.
-/

namespace SvgSkiaLean.Spec.Filters.FeDiffuseLightingElement

open SvgSkiaLean.Spec.Filters.FeConvolveMatrixElement

/-- Central-difference slope of the bump map `h` at `x`, with sample spacing `d` user units. -/
def slope (h : Rat → Rat) (d x : Rat) : Rat := (h (x + d) - h (x - d)) / (2 * d)

theorem diffuse_resolution_independent (h : Rat → Rat) (kul filterRes : Option Rat)
    (w s1 s2 x : Rat) (hk : kul.isSome ∨ filterRes.isSome) :
    slope h (kernelStep kul filterRes w s1) x = slope h (kernelStep kul filterRes w s2) x ∧
    slope (fun t => t * t) (kernelStep none none 4 1) 1 = 2 := by
  refine ⟨by rw [(explicit_resolution_independent kul filterRes w s1 s2 hk).1], by decide +kernel⟩

theorem diffuse_resampling (a00 a10 a01 a11 tx ty lo hi : Rat) (hx0 : 0 ≤ tx) (hx1 : tx ≤ 1)
    (hy0 : 0 ≤ ty) (hy1 : ty ≤ 1) (h00 : lo ≤ a00 ∧ a00 ≤ hi) (h10 : lo ≤ a10 ∧ a10 ≤ hi)
    (h01 : lo ≤ a01 ∧ a01 ≤ hi) (h11 : lo ≤ a11 ∧ a11 ≤ hi) :
    lo ≤ bilerp a00 a10 a01 a11 tx ty ∧ bilerp a00 a10 a01 a11 tx ty ≤ hi :=
  (bilinear_resampling a00 a10 a01 a11 tx ty lo hi hx0 hx1 hy0 hy1 h00 h10 h01 h11).2.2

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:filters.html#feDiffuseLightingElement"
  [ ⟨``diffuse_resolution_independent, .spec, "Spec/Filters", a, "-",
      ["filters.feDiffuseLightingElement#1"],
      "With explicit filterRes/kernelUnitLength the surface normals do not depend on resolution."⟩,
    ⟨``diffuse_resampling, .spec, "Spec/Filters", a, "-", ["filters.feDiffuseLightingElement#2"],
      "Bilinear resampling of the bump map stays within the range of neighbouring samples."⟩ ]

end SvgSkiaLean.Spec.Filters.FeDiffuseLightingElement

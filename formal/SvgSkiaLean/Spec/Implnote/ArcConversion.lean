import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 Appendix F.6 — elliptical arc implementation notes

  Exact (rational) parts of the endpoint ↔ center conversion. Rotation is given by an exact
  `(cos φ, sin φ)` pair with `c² + s² = 1`; square roots appear only through squared identities.
-/

namespace SvgSkiaLean.Spec.Implnote.ArcConversion

/-- F.6.5 step 1: `(x1', y1') = R(-φ)·((x1-x2)/2, (y1-y2)/2)`. -/
def primed (c s x1 y1 x2 y2 : Rat) : Rat × Rat :=
  let dx := (x1 - x2) / 2
  let dy := (y1 - y2) / 2
  (c * dx + s * dy, -s * dx + c * dy)

/-- Step 1 is an isometry (it is a rotation). -/
theorem primed_isometry {c s : Rat} (h : c * c + s * s = 1) (x1 y1 x2 y2 : Rat) :
    let p := primed c s x1 y1 x2 y2
    p.1 * p.1 + p.2 * p.2 = ((x1 - x2) / 2) * ((x1 - x2) / 2) + ((y1 - y2) / 2) * ((y1 - y2) / 2) := by
  simp only [primed]
  generalize (x1 - x2) / 2 = a
  generalize (y1 - y2) / 2 = b
  have e : (c * a + s * b) * (c * a + s * b) + (-s * a + c * b) * (-s * a + c * b) =
      (c * c + s * s) * (a * a + b * b) := by grind
  rw [e, h]; grind

/-- F.6.6: `Λ = x1'²/rx² + y1'²/ry²`. -/
def lambda (x y rx2 ry2 : Rat) : Rat := x * x / rx2 + y * y / ry2

/-- F.6.6 correction: when `Λ > 1`, scaling both radii by `√Λ` (i.e. squared radii by `Λ`) puts
    the endpoint exactly on the corrected ellipse (`Λ' = 1`). -/
theorem corrected_radii_fit {x y rx2 ry2 : Rat} (_hx : 0 < rx2) (_hy : 0 < ry2) (hl : 1 < lambda x y rx2 ry2) :
    lambda x y (lambda x y rx2 ry2 * rx2) (lambda x y rx2 ry2 * ry2) = 1 := by
  generalize hL : lambda x y rx2 ry2 = L at *
  have hL0 : L ≠ 0 := by grind
  simp only [lambda, Rat.div_def] at *
  rw [Rat.inv_mul_rev, Rat.inv_mul_rev]
  have hinv := Rat.mul_inv_cancel L hL0
  have : x * x * rx2⁻¹ * L⁻¹ + y * y * ry2⁻¹ * L⁻¹ = (x * x * rx2⁻¹ + y * y * ry2⁻¹) * L⁻¹ := by grind
  grind

/-- F.6.5 step 2 radicand numerator `rx²ry² − rx²y1'² − ry²x1'² = rx²ry²(1 − Λ)`. -/
theorem radicand_numerator {x y rx2 ry2 : Rat} (hx : rx2 ≠ 0) (hy : ry2 ≠ 0) :
    rx2 * ry2 - rx2 * (y * y) - ry2 * (x * x) = rx2 * ry2 * (1 - lambda x y rx2 ry2) := by
  simp only [lambda, Rat.div_def]
  have h1 := Rat.mul_inv_cancel rx2 hx
  have h2 := Rat.mul_inv_cancel ry2 hy
  grind

/-- Hence the radicand is non-negative exactly when `Λ ≤ 1` (positive radii), and zero after
    correction: the center is then the chord midpoint. -/
theorem radicand_nonneg_iff {x y rx2 ry2 : Rat} (hx : 0 < rx2) (hy : 0 < ry2) :
    0 ≤ rx2 * ry2 - rx2 * (y * y) - ry2 * (x * x) ↔ lambda x y rx2 ry2 ≤ 1 := by
  rw [radicand_numerator (by grind) (by grind)]
  have hp : 0 < rx2 * ry2 := Rat.mul_pos hx hy
  constructor
  · intro h
    by_cases hl : lambda x y rx2 ry2 ≤ 1
    · exact hl
    · have : rx2 * ry2 * (1 - lambda x y rx2 ry2) < 0 := by
        have := Rat.mul_lt_mul_of_pos_left (show 1 - lambda x y rx2 ry2 < 0 by grind) hp; grind
      grind
  · intro h; exact Rat.mul_nonneg (Rat.le_of_lt hp) (by grind)

/-- F.6.2 out-of-range parameters: non-zero flags mean 1; radii use absolute values; zero radius ⇒
    straight line; identical endpoints ⇒ segment omitted. -/
def flag (f : Int) : Int := if f = 0 then 0 else 1
def absR (r : Rat) : Rat := if r < 0 then -r else r

theorem flags_normalised (f : Int) : flag f = 0 ∨ flag f = 1 := by unfold flag; split <;> simp

theorem radii_abs_nonneg (r : Rat) : 0 ≤ absR r := by unfold absR; split <;> grind

theorem abs_radius_idempotent (r : Rat) : absR (absR r) = absR r := by unfold absR; grind

/-- F.6.4 center → endpoint: the endpoint for parameter `(ct, st)` on the unit circle lies on the
    ellipse: after un-rotating and translating, `(u/rx)² + (v/ry)² = ct² + st² = 1`. -/
theorem center_to_endpoint_on_ellipse {c s ct st rx ry : Rat} (hr : c * c + s * s = 1)
    (hu : ct * ct + st * st = 1) (hrx : rx ≠ 0) (hry : ry ≠ 0) :
    let x := c * rx * ct - s * ry * st
    let y := s * rx * ct + c * ry * st
    let u := c * x + s * y
    let v := -s * x + c * y
    (u / rx) * (u / rx) + (v / ry) * (v / ry) = 1 := by
  intro x y u v
  have eu : u = rx * ct * (c * c + s * s) := by simp only [u, x, y]; grind
  have ev : v = ry * st * (c * c + s * s) := by simp only [v, x, y]; grind
  rw [eu, ev, hr]
  have h1 : rx * ct * 1 / rx = ct := by rw [Rat.mul_one, Rat.div_def]; have := Rat.mul_inv_cancel rx hrx; grind
  have h2 : ry * st * 1 / ry = st := by rw [Rat.mul_one, Rat.div_def]; have := Rat.mul_inv_cancel ry hry; grind
  rw [h1, h2]; exact hu

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Implnote"
  let f := "spec:implnote.html#ArcImplementationNotes"
  [ ⟨``primed_isometry, .spec, s, f, "-", ["implnote.ArcConversionEndpointToCenter", "implnote.ArcImplementationNotes"],
      "F.6.5 step 1 is a rotation (isometry) of the half chord."⟩,
    ⟨``corrected_radii_fit, .spec, s, f, "-", ["implnote.ArcCorrectionOutOfRangeRadii"],
      "F.6.6 radius correction by sqrt(Lambda) places the endpoints exactly on the ellipse."⟩,
    ⟨``radicand_numerator, .spec, s, f, "-", ["implnote.ArcConversionEndpointToCenter"],
      "F.6.5 step 2 radicand numerator equals rx²ry²(1 - Lambda)."⟩,
    ⟨``radicand_nonneg_iff, .spec, s, f, "-", ["implnote.ArcConversionEndpointToCenter", "implnote.ArcParameterizationAlternatives"],
      "The center radicand is non-negative iff the radii are large enough (Lambda <= 1)."⟩,
    ⟨``flags_normalised, .spec, s, f, "-", ["implnote.ArcOutOfRangeParameters#1", "implnote.ArcOutOfRangeParameters", "implnote.ArcSyntax"],
      "Non-zero arc flags are treated as 1."⟩,
    ⟨``radii_abs_nonneg, .spec, s, f, "-", ["implnote.ArcOutOfRangeParameters#1", "implnote.ArcOutOfRangeParameters"],
      "Negative arc radii are replaced by their absolute values."⟩,
    ⟨``abs_radius_idempotent, .spec, s, f, "-", ["implnote.ArcOutOfRangeParameters"],
      "Radius normalisation is idempotent."⟩,
    ⟨``center_to_endpoint_on_ellipse, .spec, s, f, "-", ["implnote.ArcConversionCenterToEndpoint"],
      "F.6.4 center-to-endpoint conversion produces points on the ellipse."⟩ ]

end SvgSkiaLean.Spec.Implnote.ArcConversion

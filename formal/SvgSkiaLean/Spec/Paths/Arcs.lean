import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §8.3.8 elliptical arcs, Appendix F.6.2 / F.6.5 / F.6.6

  Exact rational parts of the endpoint → centre conversion. The rotation `φ` enters through an
  exact `(cos φ, sin φ)` pair and the square root `±sqrt(R)` through a parameter `k` with
  `k² = R`. In the rotated frame the endpoints are `(x1', y1')` and `(-x1', -y1')`.
  * F.6.2: equal endpoints ⇒ arc omitted; `rx = 0` or `ry = 0` ⇒ straight line; radii are
    taken in absolute value.
  * F.6.5: the computed centre puts both endpoints on the ellipse; the sign rule
    `+` iff `fA ≠ fS` selects the arc whose turning direction matches the flags.
  * F.6.6: if `Λ = x1'²/rx² + y1'²/ry² > 1`, scaling both radii by `sqrt(Λ)` makes them
    exactly sufficient (`Λ' = 1`, single centre at the chord midpoint).
-/

namespace SvgSkiaLean.Spec.Paths.Arcs
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Spec.Types.Numbers

/-- F.6.5 step 1: `(x1', y1')` from the endpoints and `(cos φ, sin φ)`. -/
def primedStart (c s : Rat) (p1 p2 : Point) : Point :=
  let dx := (p1.x - p2.x) / 2
  let dy := (p1.y - p2.y) / 2
  ⟨c * dx + s * dy, -s * dx + c * dy⟩

/-- Numerator and denominator of the F.6.5 radicand `R = num / den`. -/
def radicandNum (rx ry : Rat) (p : Point) : Rat := rx * rx * (ry * ry) - rx * rx * (p.y * p.y) - ry * ry * (p.x * p.x)
def radicandDen (rx ry : Rat) (p : Point) : Rat := rx * rx * (p.y * p.y) + ry * ry * (p.x * p.x)

/-- F.6.5 sign: `+` when `fA ≠ fS`, `-` when `fA = fS`. -/
def centerSign (fA fS : Bool) : Rat := if fA != fS then 1 else -1

/-- F.6.5 step 2: the centre in the rotated frame, given `k = ±sqrt(R)`. -/
def primedCenter (rx ry k : Rat) (p : Point) : Point := ⟨k * (rx * p.y / ry), k * (-(ry * p.x / rx))⟩

/-- F.6.5 step 3: centre in user space. -/
def userCenter (c s : Rat) (cp : Point) (p1 p2 : Point) : Point :=
  ⟨c * cp.x - s * cp.y + (p1.x + p2.x) / 2, s * cp.x + c * cp.y + (p1.y + p2.y) / 2⟩

/-- `Λ` of F.6.6. -/
def lambda (rx ry : Rat) (p : Point) : Rat := p.x * p.x / (rx * rx) + p.y * p.y / (ry * ry)

/-- Both endpoints (`±(x1', y1')`) lie on the ellipse centred at the computed centre. -/
theorem center_on_ellipse (rx ry k : Rat) (p : Point) (ha : rx ≠ 0) (hb : ry ≠ 0)
    (hk : k * k * radicandDen rx ry p = radicandNum rx ry p) :
    let cp := primedCenter rx ry k p
    ry * ry * ((p.x - cp.x) * (p.x - cp.x)) + rx * rx * ((p.y - cp.y) * (p.y - cp.y)) =
      rx * rx * (ry * ry) ∧
    ry * ry * ((-p.x - cp.x) * (-p.x - cp.x)) + rx * rx * ((-p.y - cp.y) * (-p.y - cp.y)) =
      rx * rx * (ry * ry) := by
  simp only [primedCenter, radicandDen, radicandNum] at *
  have e1 : rx * (rx⁻¹) = 1 := Rat.mul_inv_cancel _ ha
  have e2 : ry * (ry⁻¹) = 1 := Rat.mul_inv_cancel _ hb
  constructor <;> grind

/-- Flipping the sweep flag reflects the centre through the chord midpoint. -/
theorem sweep_flip_mirrors_center (rx ry r : Rat) (p : Point) (fA fS : Bool) :
    primedCenter rx ry (centerSign fA (!fS) * r) p =
      ⟨-(primedCenter rx ry (centerSign fA fS * r) p).x,
       -(primedCenter rx ry (centerSign fA fS * r) p).y⟩ := by
  cases fA <;> cases fS <;> simp only [centerSign, primedCenter, Point.mk.injEq] <;>
    constructor <;> grind

/-- Turning direction: with `u`, `v` the unit vectors from the centre to the two endpoints
    (scaled by `1/rx`, `1/ry`), `rx·ry·(u × v) = 2k·den/(rx·ry)`; so the shorter way from `u`
    to `v` turns positively exactly when `k > 0`, i.e. when `fA ≠ fS`. -/
theorem cross_product_sign (rx ry k : Rat) (p : Point) (ha : rx ≠ 0) (hb : ry ≠ 0) :
    let cp := primedCenter rx ry k p
    (p.x - cp.x) * (-p.y - cp.y) - (p.y - cp.y) * (-p.x - cp.x) =
      2 * k * radicandDen rx ry p / (rx * ry) := by
  simp only [primedCenter, radicandDen]
  have e1 : rx * (rx⁻¹) = 1 := Rat.mul_inv_cancel _ ha
  have e2 : ry * (ry⁻¹) = 1 := Rat.mul_inv_cancel _ hb
  grind

/-- The radicand is nonnegative iff `Λ ≤ 1`: `num = rx²ry²(1 - Λ)`. -/
theorem radicand_num_lambda (rx ry : Rat) (p : Point) (ha : rx ≠ 0) (hb : ry ≠ 0) :
    radicandNum rx ry p = rx * rx * (ry * ry) * (1 - lambda rx ry p) := by
  simp only [radicandNum, lambda]
  have e1 : rx * (rx⁻¹) = 1 := Rat.mul_inv_cancel _ ha
  have e2 : ry * (ry⁻¹) = 1 := Rat.mul_inv_cancel _ hb
  grind

/-- F.6.6: scaling both radii by `σ = sqrt(Λ)` gives `Λ' = 1`, a zero radicand and hence the
    single centre at the chord midpoint: the corrected radii are exactly sufficient. -/
theorem radii_correction_sufficient (rx ry σ : Rat) (p : Point) (ha : rx ≠ 0) (hb : ry ≠ 0)
    (hσ : 0 < σ) (hσ2 : σ * σ = lambda rx ry p) :
    lambda (σ * rx) (σ * ry) p = 1 ∧ radicandNum (σ * rx) (σ * ry) p = 0 ∧
    primedCenter (σ * rx) (σ * ry) 0 p = ⟨0, 0⟩ := by
  have hσ0 : σ ≠ 0 := Rat.ne_of_gt hσ
  have hl : lambda (σ * rx) (σ * ry) p = 1 := by
    simp only [lambda] at *
    have e1 : (σ * rx) * (σ * rx)⁻¹ = 1 := Rat.mul_inv_cancel _ (by grind)
    have e2 : (σ * ry) * (σ * ry)⁻¹ = 1 := Rat.mul_inv_cancel _ (by grind)
    have e3 : rx * rx⁻¹ = 1 := Rat.mul_inv_cancel _ ha
    have e4 : ry * ry⁻¹ = 1 := Rat.mul_inv_cancel _ hb
    have e5 : σ * σ⁻¹ = 1 := Rat.mul_inv_cancel _ hσ0
    grind
  refine ⟨hl, ?_, ?_⟩
  · rw [radicand_num_lambda _ _ _ (by grind) (by grind), hl]; grind
  · simp only [primedCenter, Point.mk.injEq]; constructor <;> grind

/-- Radii already large enough (`Λ ≤ 1`) are left unchanged by the correction. -/
def correctRadii (rx ry σ : Rat) (p : Point) : Rat × Rat :=
  if lambda rx ry p ≤ 1 then (rx, ry) else (σ * rx, σ * ry)

theorem correct_radii_noop (rx ry σ : Rat) (p : Point) (h : lambda rx ry p ≤ 1) :
    correctRadii rx ry σ p = (rx, ry) := by simp [correctRadii, h]

/-- F.6.2 out-of-range handling. -/
inductive ArcResult | omitted | line (p : Point) | ellipse (rx ry : Rat) (p : Point)
  deriving Repr, DecidableEq

def arcOutOfRange (p1 : Point) (rx ry : Rat) (p2 : Point) : ArcResult :=
  if p1 = p2 then .omitted
  else if rx = 0 ∨ ry = 0 then .line p2
  else .ellipse (if rx < 0 then -rx else rx) (if ry < 0 then -ry else ry) p2

theorem out_of_range_rules (p1 p2 : Point) (rx ry : Rat) :
    arcOutOfRange p1 rx ry p1 = .omitted ∧
    (p1 ≠ p2 → arcOutOfRange p1 0 ry p2 = .line p2) ∧
    (p1 ≠ p2 → arcOutOfRange p1 rx 0 p2 = .line p2) ∧
    (p1 ≠ p2 → rx ≠ 0 → ry ≠ 0 → ∃ a b, arcOutOfRange p1 rx ry p2 = .ellipse a b p2 ∧ 0 < a ∧ 0 < b) := by
  refine ⟨by simp [arcOutOfRange], fun h => by simp [arcOutOfRange, h],
    fun h => by simp [arcOutOfRange, h], fun h ha hb => ?_⟩
  refine ⟨if rx < 0 then -rx else rx, if ry < 0 then -ry else ry,
    by simp [arcOutOfRange, h, ha, hb], ?_, ?_⟩ <;> split <;> grind

/-- The centre conversion is symmetric: the midpoint term places the centre relative to the
    chord midpoint, so for `k = 0` the centre *is* the midpoint. -/
theorem zero_radicand_center_is_midpoint (c s rx ry : Rat) (p1 p2 : Point) :
    userCenter c s (primedCenter rx ry 0 (primedStart c s p1 p2)) p1 p2 =
      ⟨(p1.x + p2.x) / 2, (p1.y + p2.y) / 2⟩ := by
  simp only [userCenter, primedCenter, Point.mk.injEq]; constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Paths"
  let a := "spec:paths.html#PathDataEllipticalArcCommands"
  let ids := ["paths.PathDataEllipticalArcCommands", "attribute.d"]
  [ ⟨``center_on_ellipse, .spec, s, a, "-", ids,
      "F.6.5: the computed centre places both endpoints on the ellipse."⟩,
    ⟨``sweep_flip_mirrors_center, .spec, s, a, "-", ids,
      "Flipping sweep-flag mirrors the centre through the chord midpoint (sign rule)."⟩,
    ⟨``cross_product_sign, .spec, s, a, "-", ids,
      "The turning direction from start to end equals the sign of k, i.e. fA != fS."⟩,
    ⟨``radicand_num_lambda, .spec, s, a, "-", ids,
      "The F.6.5 radicand is nonnegative iff Lambda <= 1."⟩,
    ⟨``radii_correction_sufficient, .spec, s, a, "-", ids,
      "F.6.6: scaling radii by sqrt(Lambda) makes them exactly sufficient."⟩,
    ⟨``correct_radii_noop, .spec, s, a, "-", ids,
      "F.6.6: radii with Lambda <= 1 are not changed."⟩,
    ⟨``out_of_range_rules, .spec, s, a, "-", ids,
      "F.6.2: equal endpoints omit the arc, a zero radius makes a line, radii use |r|."⟩,
    ⟨``zero_radicand_center_is_midpoint, .spec, s, a, "-", ids,
      "With a zero radicand the centre is the chord midpoint."⟩ ]

end SvgSkiaLean.Spec.Paths.Arcs

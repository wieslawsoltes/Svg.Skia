import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.13 `feConvolveMatrix` attribute validity

  `order` values must be integers > 0; `kernelMatrix` must have exactly `orderX * orderY`
  entries; a `divisor` of zero is an error; `0 ≤ targetX < orderX`, `0 ≤ targetY < orderY`.
  `kernelUnitLength` (also on `feDiffuseLighting`/`feSpecularLighting`): negative or zero is
  an error. Any violation puts the primitive in error.
-/

namespace SvgSkiaLean.Spec.Filters.FeConvolveMatrixElement

def isPosInt (r : Rat) : Bool := r.den == 1 && decide (0 < r)

structure ConvolveParams where
  orderX : Rat
  orderY : Rat
  kernelCount : Nat
  divisor : Option Rat
  targetX : Option Int
  targetY : Option Int

def targetOk (t : Option Int) (order : Rat) : Bool :=
  match t with
  | none => true
  | some v => decide (0 ≤ v) && decide ((v : Rat) < order)

def convolveValid (p : ConvolveParams) : Bool :=
  isPosInt p.orderX && isPosInt p.orderY &&
  decide ((p.kernelCount : Int) = p.orderX.num * p.orderY.num) &&
  p.divisor != some 0 && targetOk p.targetX p.orderX && targetOk p.targetY p.orderY

theorem convolve_validity :
    convolveValid ⟨3, 3, 9, none, none, none⟩ = true ∧
    convolveValid ⟨3, 3, 9, none, some 2, some 0⟩ = true ∧
    convolveValid ⟨5 / 2, 3, 6, none, none, none⟩ = false ∧
    convolveValid ⟨0, 3, 0, none, none, none⟩ = false ∧
    convolveValid ⟨3, 3, 8, none, none, none⟩ = false ∧
    convolveValid ⟨3, 3, 9, some 0, none, none⟩ = false ∧
    convolveValid ⟨3, 3, 9, none, some 3, none⟩ = false ∧
    convolveValid ⟨3, 3, 9, none, none, some (-1)⟩ = false := by decide +kernel

/-- Validity, decoded: integer orders > 0, `orderX · orderY` kernel entries, non-zero divisor,
  `0 ≤ targetX < orderX`, `0 ≤ targetY < orderY`. -/
theorem convolve_valid_iff (p : ConvolveParams) :
    convolveValid p = true ↔
      (p.orderX.den = 1 ∧ 0 < p.orderX) ∧ (p.orderY.den = 1 ∧ 0 < p.orderY) ∧
      (p.kernelCount : Int) = p.orderX.num * p.orderY.num ∧ p.divisor ≠ some 0 ∧
      (∀ v, p.targetX = some v → 0 ≤ v ∧ (v : Rat) < p.orderX) ∧
      (∀ v, p.targetY = some v → 0 ≤ v ∧ (v : Rat) < p.orderY) := by
  obtain ⟨ox, oy, k, d, tx, ty⟩ := p
  cases tx <;> cases ty <;> simp [convolveValid, isPosInt, targetOk, and_assoc]

private theorem int_of_den_one (r : Rat) (h : r.den = 1) : ((r.num : Int) : Rat) = r :=
  Rat.ext (by simp) (by simp [h])

/-- A valid kernel has exactly `orderX × orderY` entries. -/
theorem convolve_kernel_count (p : ConvolveParams) (h : convolveValid p = true) :
    (p.kernelCount : Rat) = p.orderX * p.orderY := by
  obtain ⟨⟨hx, -⟩, ⟨hy, -⟩, hk, -⟩ := (convolve_valid_iff p).mp h
  rw [← int_of_den_one _ hx, ← int_of_den_one _ hy, ← Rat.intCast_mul, ← hk]
  rfl

/-- Any single violation (zero divisor, target out of range) makes the primitive invalid. -/
theorem convolve_violation_invalid (p : ConvolveParams) :
    (p.divisor = some 0 → convolveValid p = false) ∧
    (∀ v, p.targetX = some v → (v < 0 ∨ p.orderX ≤ (v : Rat)) → convolveValid p = false) ∧
    (∀ v, p.targetY = some v → (v < 0 ∨ p.orderY ≤ (v : Rat)) → convolveValid p = false) := by
  refine ⟨fun hd => ?_, fun v hv hb => ?_, fun v hv hb => ?_⟩ <;>
    (rw [← Bool.not_eq_true, convolve_valid_iff]; intro hp)
  · exact hp.2.2.2.1 hd
  · have := hp.2.2.2.2.1 v hv; grind
  · have := hp.2.2.2.2.2 v hv; grind

/-- `kernelUnitLength`: `none` = error. -/
def kernelUnitLengthStatus (dx dy : Rat) : Option (Rat × Rat) :=
  if dx ≤ 0 ∨ dy ≤ 0 then none else some (dx, dy)

theorem kernel_unit_length_status (dx dy : Rat) :
    kernelUnitLengthStatus dx dy = none ↔ (dx ≤ 0 ∨ dy ≤ 0) := by
  unfold kernelUnitLengthStatus; split <;> simp_all

/-- Kernel sample spacing in user units: `kernelUnitLength` if given, else one intermediate
  pixel (`regionW / filterRes` with `filterRes`, else one device pixel `1 / deviceScale`). -/
def kernelStep (kul filterRes : Option Rat) (regionW deviceScale : Rat) : Rat :=
  match kul, filterRes with
  | some k, _ => k
  | none, some r => regionW / r
  | none, none => 1 / deviceScale

/-- Explicit `filterRes` and/or `kernelUnitLength` make the kernel resolution independent;
  without them the spacing follows the device resolution. -/
theorem explicit_resolution_independent (kul filterRes : Option Rat) (w s1 s2 : Rat)
    (h : kul.isSome ∨ filterRes.isSome) :
    kernelStep kul filterRes w s1 = kernelStep kul filterRes w s2 ∧
    kernelStep none none 4 1 ≠ kernelStep none none 4 2 := by
  refine ⟨?_, by decide +kernel⟩
  cases kul <;> cases filterRes <;> simp_all [kernelStep]

def lerp (a b t : Rat) : Rat := (1 - t) * a + t * b

/-- Bilinear resampling between four neighbouring samples. -/
def bilerp (a00 a10 a01 a11 tx ty : Rat) : Rat := lerp (lerp a00 a10 tx) (lerp a01 a11 tx) ty

theorem lerp_bounded (lo hi a b t : Rat) (h0 : 0 ≤ t) (h1 : t ≤ 1) (ha : lo ≤ a) (hb : lo ≤ b)
    (ha' : a ≤ hi) (hb' : b ≤ hi) : lo ≤ lerp a b t ∧ lerp a b t ≤ hi := by
  have p1 := Rat.mul_nonneg (show 0 ≤ 1 - t by grind) (show 0 ≤ a - lo by grind)
  have p2 := Rat.mul_nonneg h0 (show 0 ≤ b - lo by grind)
  have p3 := Rat.mul_nonneg (show 0 ≤ 1 - t by grind) (show 0 ≤ hi - a by grind)
  have p4 := Rat.mul_nonneg h0 (show 0 ≤ hi - b by grind)
  unfold lerp; constructor <;> grind

/-- Bilinear resampling reproduces the samples at grid points and never overshoots them. -/
theorem bilinear_resampling (a00 a10 a01 a11 tx ty lo hi : Rat) (hx0 : 0 ≤ tx) (hx1 : tx ≤ 1)
    (hy0 : 0 ≤ ty) (hy1 : ty ≤ 1) (h00 : lo ≤ a00 ∧ a00 ≤ hi) (h10 : lo ≤ a10 ∧ a10 ≤ hi)
    (h01 : lo ≤ a01 ∧ a01 ≤ hi) (h11 : lo ≤ a11 ∧ a11 ≤ hi) :
    bilerp a00 a10 a01 a11 0 0 = a00 ∧ bilerp a00 a10 a01 a11 1 1 = a11 ∧
    lo ≤ bilerp a00 a10 a01 a11 tx ty ∧ bilerp a00 a10 a01 a11 tx ty ≤ hi := by
  have r0 := lerp_bounded lo hi a00 a10 tx hx0 hx1 h00.1 h10.1 h00.2 h10.2
  have r1 := lerp_bounded lo hi a01 a11 tx hx0 hx1 h01.1 h11.1 h01.2 h11.2
  have r := lerp_bounded lo hi _ _ ty hy0 hy1 r0.1 r1.1 r0.2 r1.2
  exact ⟨by simp only [bilerp, lerp]; grind, by simp only [bilerp, lerp]; grind, r.1, r.2⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let a := "spec:filters.html#feConvolveMatrixElement"
  [ ⟨``convolve_validity, .spec, s, a, "-",
      ["filters.feConvolveMatrixElement#3", "filters.feConvolveMatrixElement#4",
       "filters.feConvolveMatrixElement#5", "filters.feConvolveMatrixElement#6",
       "filters.feConvolveMatrixElement#7"],
      "feConvolveMatrix: integer orders > 0, orderX*orderY kernel values, divisor != 0, targets in range."⟩,
    ⟨``convolve_valid_iff, .spec, s, a, "-",
      ["filters.feConvolveMatrixElement#3", "filters.feConvolveMatrixElement#4",
       "filters.feConvolveMatrixElement#5", "filters.feConvolveMatrixElement#6",
       "filters.feConvolveMatrixElement#7", "attribute.order", "attribute.kernelMatrix"],
      "For all parameters: valid iff orders are positive integers, count fits, divisor non-zero, targets in range."⟩,
    ⟨``convolve_kernel_count, .spec, s, a, "-", ["filters.feConvolveMatrixElement#4"],
      "A valid kernelMatrix has exactly orderX times orderY entries."⟩,
    ⟨``convolve_violation_invalid, .spec, s, a, "-",
      ["filters.feConvolveMatrixElement#5", "filters.feConvolveMatrixElement#6",
       "filters.feConvolveMatrixElement#7"],
      "A zero divisor or a target outside [0, order) makes the primitive invalid."⟩,
    ⟨``kernel_unit_length_status, .spec, s, a, "-",
      ["filters.feConvolveMatrixElement#8", "filters.feDiffuseLightingElement#4",
       "filters.feSpecularLightingElement#2", "attribute.kernelUnitLength"],
      "kernelUnitLength: negative or zero values are errors."⟩,
    ⟨``explicit_resolution_independent, .spec, s, a, "-", ["filters.feConvolveMatrixElement#1"],
      "An explicit filterRes or kernelUnitLength makes the kernel spacing resolution independent."⟩,
    ⟨``bilinear_resampling, .spec, s, a, "-", ["filters.feConvolveMatrixElement#2"],
      "Bilinear resampling reproduces samples at grid points and stays within their range."⟩ ]

end SvgSkiaLean.Spec.Filters.FeConvolveMatrixElement

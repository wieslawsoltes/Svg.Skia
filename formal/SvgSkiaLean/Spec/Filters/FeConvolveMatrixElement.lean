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

/-- `kernelUnitLength`: `none` = error. -/
def kernelUnitLengthStatus (dx dy : Rat) : Option (Rat × Rat) :=
  if dx ≤ 0 ∨ dy ≤ 0 then none else some (dx, dy)

theorem kernel_unit_length_status (dx dy : Rat) :
    kernelUnitLengthStatus dx dy = none ↔ (dx ≤ 0 ∨ dy ≤ 0) := by
  unfold kernelUnitLengthStatus; split <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let a := "spec:filters.html#feConvolveMatrixElement"
  [ ⟨``convolve_validity, .spec, s, a, "-",
      ["filters.feConvolveMatrixElement#3", "filters.feConvolveMatrixElement#4",
       "filters.feConvolveMatrixElement#5", "filters.feConvolveMatrixElement#6",
       "filters.feConvolveMatrixElement#7"],
      "feConvolveMatrix: integer orders > 0, orderX*orderY kernel values, divisor != 0, targets in range."⟩,
    ⟨``kernel_unit_length_status, .spec, s, a, "-",
      ["filters.feConvolveMatrixElement#8", "filters.feDiffuseLightingElement#4",
       "filters.feSpecularLightingElement#2", "attribute.kernelUnitLength"],
      "kernelUnitLength: negative or zero values are errors."⟩ ]

end SvgSkiaLean.Spec.Filters.FeConvolveMatrixElement

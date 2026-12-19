import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `feConvolveMatrix` parameter validation

  SVG 1.1 §15.13: `order` values must be integers greater than zero, and `0 ≤ targetX < orderX`,
  `0 ≤ targetY < orderY`; any other value puts the primitive in error. `CreateConvolveMatrix`
  returns no image filter (the error path shared with a kernel-size mismatch or a zero divisor)
  instead of clamping the target into the kernel as it used to.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneConvolveMatrixValidation

/-- `IsValidConvolveOrder`. -/
def validOrder (o : Rat) : Bool := decide (0 < o) && o.den == 1

/-- `IsValidConvolveTarget`. -/
def validTarget (t : Int) (order : Nat) : Bool := decide (0 ≤ t) && decide (t < order)

/-- Default target: `floor(order / 2)`. -/
def defaultTarget (order : Nat) : Int := ((order / 2 : Nat) : Int)

/-- The kernel offset handed to the backend, or `none` when the primitive is in error. -/
def kernelOffset (orderX orderY : Nat) (tx ty : Option Int) : Option (Int × Int) :=
  let x := tx.getD (defaultTarget orderX)
  let y := ty.getD (defaultTarget orderY)
  if validTarget x orderX && validTarget y orderY then some (x, y) else none

/-- Whenever a filter is produced, its kernel offset lies inside the kernel. -/
theorem offset_inside_kernel (ox oy : Nat) (tx ty : Option Int) (x y : Int)
    (h : kernelOffset ox oy tx ty = some (x, y)) : 0 ≤ x ∧ x < ox ∧ 0 ≤ y ∧ y < oy := by
  simp only [kernelOffset] at h
  split at h
  · rename_i hv
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    obtain ⟨rfl, rfl⟩ := h
    simp [validTarget] at hv
    omega
  · simp at h

/-- An explicit target outside `[0, order)` is an error — it is not clamped into the kernel. -/
theorem out_of_range_target_is_error (ox oy : Nat) (t : Int) (ty : Option Int)
    (h : t < 0 ∨ ox ≤ t) : kernelOffset ox oy (some t) ty = none := by
  simp only [kernelOffset, Option.getD_some]
  have : validTarget t ox = false := by simp [validTarget]; omega
  simp [this]

/-- The default target `floor(order / 2)` is always inside a non-empty kernel. -/
theorem default_target_valid (o : Nat) (h : 0 < o) : validTarget (defaultTarget o) o = true := by
  unfold validTarget defaultTarget
  simp only [Bool.and_eq_true, decide_eq_true_eq]
  have : ((o / 2 : Nat) : Int) < o := by omega
  constructor <;> omega

/-- Valid orders are positive integers: `2.5`, `0` and `-1` are errors, `3` is not. -/
theorem order_validation :
    validOrder (5 / 2) = false ∧ validOrder 0 = false ∧ validOrder (-1) = false ∧
    validOrder 3 = true := by
  decide +kernel

/-- resvg `targetX=3` / `targetX=-1` with `order="3"`: error (empty output); `targetX=2`: offset. -/
theorem convolve_target_vectors :
    kernelOffset 3 3 (some 3) none = none ∧ kernelOffset 3 3 (some (-1)) none = none ∧
    kernelOffset 3 3 (some 2) none = some (2, 1) ∧ kernelOffset 4 2 none none = some (2, 1) := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``offset_inside_kernel, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L342-L358",
      ["filters.feConvolveMatrixElement#6", "filters.feConvolveMatrixElement#7"],
      "CreateConvolveMatrix only produces a filter whose kernel offset satisfies 0 <= target < order."⟩,
    ⟨``out_of_range_target_is_error, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L342-L358",
      ["filters.feConvolveMatrixElement#6", "filters.feConvolveMatrixElement#7", "implnote.ErrorProcessing"],
      "An out-of-range targetX/targetY puts the primitive in error instead of being clamped."⟩,
    ⟨``default_target_valid, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L342-L352", ["filters.feConvolveMatrixElement"],
      "The default target floor(order/2) lies inside every non-empty kernel."⟩,
    ⟨``order_validation, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L293-L300",
      ["filters.feConvolveMatrixElement#3", "attribute.order"],
      "IsValidConvolveOrder accepts exactly the positive integers."⟩,
    ⟨``convolve_target_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L342-L358",
      ["filters.feConvolveMatrixElement#6"],
      "resvg targetX=3 and targetX=-1 render nothing; in-range targets keep their offset."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneConvolveMatrixValidation

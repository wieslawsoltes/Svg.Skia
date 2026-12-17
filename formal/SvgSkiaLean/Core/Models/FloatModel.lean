/-!
  # SvgSkiaLean.Core.Models.FloatModel

  IEEE-754 special-value model for `float`/`double` used in Svg.Skia. Finite values are
  exact rationals; NaN and ±∞ are explicit. Comparison semantics follow .NET:
  every ordered comparison with NaN is `false`, `Math.Min/Max` propagate NaN.
  Used to state and prove NaN/∞ robustness (or counterexamples) of guards in the code.
-/

namespace SvgSkiaLean.Core.Models.FloatModel

inductive F where
  | fin (q : Rat)
  | nan
  | posInf
  | negInf
  deriving Repr, DecidableEq, Inhabited

def F.isNaN : F → Bool | .nan => true | _ => false
def F.isFinite : F → Bool | .fin _ => true | _ => false

/-- .NET `a < b` (false whenever NaN is involved). -/
def F.lt : F → F → Bool
  | .fin a, .fin b => decide (a < b)
  | .negInf, .fin _ => true
  | .negInf, .posInf => true
  | .fin _, .posInf => true
  | _, _ => false

/-- .NET `a <= b`. -/
def F.le : F → F → Bool
  | .nan, _ => false
  | _, .nan => false
  | .fin a, .fin b => decide (a ≤ b)
  | .negInf, _ => true
  | _, .posInf => true
  | _, _ => false

/-- .NET `a == b` (NaN ≠ NaN). -/
def F.eq : F → F → Bool
  | .nan, _ => false
  | _, .nan => false
  | a, b => decide (a = b)

/-- `Math.Min` (NaN-propagating). -/
def F.min (a b : F) : F :=
  if a.isNaN || b.isNaN then .nan else if a.le b then a else b

/-- `Math.Max` (NaN-propagating). -/
def F.max (a b : F) : F :=
  if a.isNaN || b.isNaN then .nan else if a.le b then b else a

/-- `float.IsFinite`. -/
def F.finiteGuard (a : F) : Bool := a.isFinite

theorem nan_ne_self : F.eq .nan .nan = false := rfl

theorem nan_not_lt (x : F) : F.lt .nan x = false ∧ F.lt x .nan = false := by
  cases x <;> simp [F.lt]

theorem nan_not_le (x : F) : F.le .nan x = false ∧ F.le x .nan = false := by
  cases x <;> simp [F.le]

theorem min_nan_left (x : F) : F.min .nan x = .nan := by simp [F.min, F.isNaN]
theorem max_nan_right (x : F) : F.max x .nan = .nan := by simp [F.max, F.isNaN]

/-- A guard written as `!(x > 0)` rejects NaN, but a guard written `x <= 0` lets NaN through:
    the two are NOT equivalent under IEEE semantics. -/
theorem le_zero_guard_misses_nan :
    F.le .nan (.fin 0) = false ∧ (!(F.lt (.fin 0) .nan)) = true := by decide

theorem finite_guard_rejects_specials :
    F.finiteGuard .nan = false ∧ F.finiteGuard .posInf = false ∧ F.finiteGuard .negInf = false := by
  decide

theorem eq_self_iff_not_nan (x : F) : F.eq x x = !x.isNaN := by
  cases x <;> simp [F.eq, F.isNaN]

end SvgSkiaLean.Core.Models.FloatModel

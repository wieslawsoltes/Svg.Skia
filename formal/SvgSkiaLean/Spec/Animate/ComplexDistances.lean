import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §19.2.10 Paced animation and complex types

  For value types without a meaningful distance (e.g. path data), a user agent *may* perform a
  `calcMode="paced"` animation as if `calcMode="linear"`, but is not required to. With the
  fallback, the `n` values are reached at evenly spaced key times `i / (n - 1)`.
-/

namespace SvgSkiaLean.Spec.Animate.ComplexDistances

inductive CalcMode | discrete | linear | paced | spline
  deriving DecidableEq, Repr

/-- Effective mode of a `paced` animation: `distanceDefined` says the value type has a
  distance function; `fallback` is the user agent's optional choice. -/
def effectivePaced (distanceDefined fallback : Bool) : CalcMode :=
  if !distanceDefined && fallback then .linear else .paced

/-- Behaviours the specification permits for a paced animation. -/
def permitted (distanceDefined : Bool) (m : CalcMode) : Bool :=
  m == .paced || (!distanceDefined && m == .linear)

theorem fallback_optional (d f : Bool) :
    permitted d (effectivePaced d f) = true ∧
    (d = true → effectivePaced d f = .paced) ∧
    (d = false → (effectivePaced d true = .linear ∧ effectivePaced d false = .paced)) := by
  cases d <;> cases f <;> decide

/-- Key times of a linear animation over `n` values. -/
def linearKeyTimes (n : Nat) : List Rat := (List.range n).map fun (i : Nat) => (i : Rat) / ((n - 1 : Nat) : Rat)

theorem linear_key_times_shape (n : Nat) (hn : 2 ≤ n) :
    (linearKeyTimes n).length = n ∧ (linearKeyTimes n).head? = some 0 ∧
    (linearKeyTimes n).getLast? = some 1 := by
  refine ⟨by simp [linearKeyTimes], ?_, ?_⟩
  · obtain ⟨m, rfl⟩ : ∃ m, n = m + 1 := ⟨n - 1, by omega⟩
    simp [linearKeyTimes, List.range_succ_eq_map]; grind
  · obtain ⟨m, rfl⟩ : ∃ m, n = m + 1 := ⟨n - 1, by omega⟩
    have hm : (m : Rat) ≠ 0 := by exact_mod_cast (show m ≠ 0 by omega)
    simp [linearKeyTimes, List.range_succ]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  let a := "spec:animate.html#complexDistances"
  [ ⟨``fallback_optional, .spec, s, a, "-", ["animate.complexDistances#1", "attribute.calcMode"],
      "Without a distance function, paced may (not must) fall back to linear; both are permitted."⟩,
    ⟨``linear_key_times_shape, .spec, s, a, "-", ["animate.complexDistances#1"],
      "The linear fallback reaches the n values at evenly spaced times from 0 to 1."⟩ ]

end SvgSkiaLean.Spec.Animate.ComplexDistances

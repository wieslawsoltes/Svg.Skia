import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.25 `feTurbulence`: `baseFrequency` and `seed`

  A negative base frequency is an error (Svg.Skia: `CreateTurbulence` returns no filter). The
  seed is truncated towards zero before it reaches the noise set-up (Skia:
  `SkScalarTruncToInt`), not rounded.
-/

namespace SvgSkiaLean.Spec.Filters.FeTurbulenceElement

def baseFrequencyValid (fx fy : Rat) : Bool := decide (0 ≤ fx) && decide (0 ≤ fy)

def truncSeed (s : Rat) : Int := if 0 ≤ s then s.floor else -((-s).floor)

theorem turbulence_attribute_rules :
    baseFrequencyValid (-1 / 10) (1 / 10) = false ∧ baseFrequencyValid 0 (1 / 20) = true ∧
    truncSeed (27 / 10) = 2 ∧ truncSeed (-27 / 10) = -2 ∧ truncSeed 5 = 5 ∧
    truncSeed (99 / 100) = 0 := by decide +kernel

/-- The turbulence primitive is only built for non-negative base frequencies. -/
def turbulenceSetup (fx fy seed : Rat) : Option (Rat × Rat × Int) :=
  if baseFrequencyValid fx fy then some (fx, fy, truncSeed seed) else none

theorem negative_base_frequency_error (fx fy seed : Rat) :
    turbulenceSetup fx fy seed = none ↔ (fx < 0 ∨ fy < 0) := by
  unfold turbulenceSetup baseFrequencyValid
  by_cases hx : 0 ≤ fx <;> by_cases hy : 0 ≤ fy <;> simp [hx, hy] <;> grind

/-- Truncation: the seed is rounded to the closest integer towards zero. -/
theorem trunc_seed_toward_zero (s : Rat) :
    (0 ≤ s → 0 ≤ (truncSeed s : Rat) ∧ (truncSeed s : Rat) ≤ s ∧ s < truncSeed s + 1) ∧
    (s < 0 → (truncSeed s : Rat) ≤ 0 ∧ s ≤ (truncSeed s : Rat) ∧ (truncSeed s : Rat) - 1 < s) := by
  constructor
  · intro hs
    have h1 := Rat.floor_le s
    have h2 := Rat.lt_floor_add_one s
    push_cast at h2
    simp only [truncSeed, hs, ite_true]
    refine ⟨?_, h1, h2⟩
    have : -1 < s.floor := by
      have : ((-1 : Int) : Rat) < s.floor := by push_cast; grind
      exact Rat.intCast_lt_intCast.mp this
    have : (0 : Int) ≤ s.floor := by omega
    exact_mod_cast this
  · intro hs
    have h1 := Rat.floor_le (-s)
    have h2 := Rat.lt_floor_add_one (-s)
    push_cast at h2
    have hn : ¬ 0 ≤ s := by grind
    simp only [truncSeed, hn, ite_false, Rat.intCast_neg]
    have : -1 < (-s).floor := by
      have : ((-1 : Int) : Rat) < (-s).floor := by push_cast; grind
      exact Rat.intCast_lt_intCast.mp this
    have : ((0 : Int) : Rat) ≤ (-s).floor := Rat.intCast_le_intCast.mpr (by omega)
    push_cast at this
    refine ⟨?_, ?_, ?_⟩ <;> grind

/-- Integral seeds are unchanged by truncation. -/
theorem trunc_seed_int (n : Int) : truncSeed n = n := by
  unfold truncSeed
  by_cases h : (0 : Rat) ≤ n
  · rw [ite_eq_left h, Rat.floor_intCast]
  · rw [ite_eq_right h, ← Rat.intCast_neg, Rat.floor_intCast, Int.neg_neg]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let a := "spec:filters.html#feTurbulenceElement"
  [ ⟨``turbulence_attribute_rules, .spec, s, a, "-",
      ["filters.feTurbulenceElement#1", "filters.feTurbulenceElement#2", "attribute.seed",
       "attribute.baseFrequency"],
      "Negative baseFrequency is an error; seed is truncated towards zero."⟩,
    ⟨``negative_base_frequency_error, .spec, s, a, "-",
      ["filters.feTurbulenceElement#1", "attribute.baseFrequency"],
      "For all frequencies: the primitive is in error iff a base frequency is negative."⟩,
    ⟨``trunc_seed_toward_zero, .spec, s, a, "-", ["filters.feTurbulenceElement#2", "attribute.seed"],
      "For every seed, truncation gives the closest integer towards zero."⟩,
    ⟨``trunc_seed_int, .spec, s, a, "-", ["filters.feTurbulenceElement#2"],
      "Integral seeds are passed through unchanged."⟩ ]

end SvgSkiaLean.Spec.Filters.FeTurbulenceElement

import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §19.2.8 Timing attributes: `begin`, `dur`, `repeatCount`

  * `begin` defines when the element becomes active: it is active on `[begin, begin + AD)`;
  * a clock-value `dur` must be greater than 0, and so must a numeric `repeatCount`; other
    values are errors.
-/

namespace SvgSkiaLean.Spec.Animate.TimingAttributes

def isActive (begin ad t : Rat) : Bool := decide (begin ≤ t ∧ t < begin + ad)

theorem begin_starts_activity (b ad t : Rat) (had : 0 < ad) :
    isActive b ad b = true ∧ (t < b → isActive b ad t = false) ∧ isActive b ad (b + ad) = false := by
  refine ⟨?_, fun h => ?_, ?_⟩ <;> simp only [isActive, decide_eq_true_eq, decide_eq_false_iff_not] <;> grind

def durValid (d : Rat) : Bool := decide (0 < d)
def repeatCountValid (r : Rat) : Bool := decide (0 < r)

theorem positive_timing_values :
    durValid 0 = false ∧ durValid (-1) = false ∧ durValid (1 / 2) = true ∧
    repeatCountValid 0 = false ∧ repeatCountValid (-2) = false ∧ repeatCountValid (3 / 2) = true := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  let a := "spec:animate.html#TimingAttributes"
  [ ⟨``begin_starts_activity, .spec, s, a, "-", ["animate.TimingAttributes#1", "attribute.begin"],
      "An animation is active from begin for its active duration, never before."⟩,
    ⟨``positive_timing_values, .spec, s, a, "-",
      ["animate.TimingAttributes#2", "animate.TimingAttributes#3", "attribute.dur",
       "attribute.repeatCount"],
      "dur and repeatCount must be greater than 0."⟩ ]

end SvgSkiaLean.Spec.Animate.TimingAttributes

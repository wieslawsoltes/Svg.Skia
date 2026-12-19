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

/-- Active duration from `dur` and `repeatCount`; any non-positive value is an error (`none`). -/
def activeDuration (dur rc : Rat) : Option Rat :=
  if durValid dur && repeatCountValid rc then some (dur * rc) else none

theorem active_duration_requires_positive (dur rc ad : Rat) (h : activeDuration dur rc = some ad) :
    0 < dur ∧ 0 < rc ∧ 0 < ad := by
  unfold activeDuration durValid repeatCountValid at h
  by_cases hd : 0 < dur <;> by_cases hr : 0 < rc <;> simp [hd, hr] at h
  exact ⟨hd, hr, h ▸ Rat.mul_pos hd hr⟩

theorem non_positive_timing_is_error (dur rc : Rat) (h : dur ≤ 0 ∨ rc ≤ 0) :
    activeDuration dur rc = none := by
  unfold activeDuration durValid repeatCountValid
  rcases h with h | h
  · have : ¬ 0 < dur := by grind
    simp [this]
  · have : ¬ 0 < rc := by grind
    simp [this]

/-- With valid timing values the element is active at `begin` and inactive at `begin + AD`. -/
theorem valid_timing_activates (b dur rc ad : Rat) (h : activeDuration dur rc = some ad) :
    isActive b ad b = true ∧ isActive b ad (b + ad) = false := by
  have := (active_duration_requires_positive dur rc ad h).2.2
  have := begin_starts_activity b ad b this
  exact ⟨this.1, this.2.2⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  let a := "spec:animate.html#TimingAttributes"
  [ ⟨``begin_starts_activity, .spec, s, a, "-", ["animate.TimingAttributes#1", "attribute.begin"],
      "An animation is active from begin for its active duration, never before."⟩,
    ⟨``positive_timing_values, .spec, s, a, "-",
      ["animate.TimingAttributes#2", "animate.TimingAttributes#3", "attribute.dur",
       "attribute.repeatCount"],
      "dur and repeatCount must be greater than 0."⟩,
    ⟨``active_duration_requires_positive, .spec, s, a, "-",
      ["animate.TimingAttributes#2", "animate.TimingAttributes#3", "attribute.dur"],
      "An active duration is only derived from dur > 0 and repeatCount > 0."⟩,
    ⟨``non_positive_timing_is_error, .spec, s, a, "-",
      ["animate.TimingAttributes#2", "animate.TimingAttributes#3", "attribute.repeatCount"],
      "A dur or repeatCount that is not greater than 0 is an error (no active duration)."⟩,
    ⟨``valid_timing_activates, .spec, s, a, "-", ["animate.TimingAttributes#1", "animate.TimingAttributes#2"],
      "Valid (positive) timing values give a non-empty active interval starting at begin."⟩ ]

end SvgSkiaLean.Spec.Animate.TimingAttributes

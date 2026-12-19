import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.cs — `dur` and `repeatCount` validity

  SMIL / SVG 1.1 §19.2.8: the simple duration must be greater than 0 and `repeatCount` must be
  greater than 0; other values are errors and are ignored. `TryGetSimpleDuration` (used by every
  timing path) only yields durations `> 0`, so `dur ≤ 0` behaves exactly like an absent `dur`
  (indefinite); `ParseRepeatCount` returns the default single repetition for `repeatCount ≤ 0`.
  Both behaviours were verified against Chrome.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationTimingValidity

/-- `TryGetSimpleDuration` on the parsed clock value (`none` = unparsable or absent). -/
def simpleDuration (parsed : Option Rat) : Option Rat :=
  match parsed with | some d => if 0 < d then some d else none | none => none

/-- Any timing computation reads the duration only through `simpleDuration`; therefore an
    invalid `dur` gives exactly the result of an absent one. -/
theorem invalid_duration_is_absent {β : Type} (timing : Option Rat → β) (d : Rat) (h : d ≤ 0) :
    timing (simpleDuration (some d)) = timing (simpleDuration none) := by
  have : ¬ 0 < d := by grind
  simp [simpleDuration, this]

theorem valid_duration_kept (d : Rat) (h : 0 < d) : simpleDuration (some d) = some d := by
  simp [simpleDuration, h]

/-- Every duration that reaches the timing model is positive. -/
theorem simple_duration_positive (p : Option Rat) (d : Rat) (h : simpleDuration p = some d) : 0 < d := by
  cases p with
  | none => simp [simpleDuration] at h
  | some x => by_cases hx : 0 < x <;> simp [simpleDuration, hx] at h; exact h ▸ hx

inductive RepeatCountMode | defaultOne | indefinite | finite (n : Rat)
  deriving DecidableEq, Repr

/-- `ParseRepeatCount` (`parsed = none` for unparsable text; `indefinite` keyword handled first). -/
def parseRepeatCount (indefinite : Bool) (parsed : Option Rat) : RepeatCountMode :=
  if indefinite then .indefinite
  else match parsed with | some n => if 0 < n then .finite n else .defaultOne | none => .defaultOne

/-- `repeatCount ≤ 0` is ignored: the default single repetition applies. -/
theorem invalid_repeat_count_default (n : Rat) (h : n ≤ 0) :
    parseRepeatCount false (some n) = .defaultOne := by
  have : ¬ 0 < n := by grind
  simp [parseRepeatCount, this]

/-- Finite repeat counts are always positive. -/
theorem finite_repeat_count_positive (i : Bool) (p : Option Rat) (n : Rat)
    (h : parseRepeatCount i p = .finite n) : 0 < n := by
  unfold parseRepeatCount at h
  split at h
  · simp at h
  · cases p with
    | none => simp at h
    | some x => by_cases hx : 0 < x <;> simp [hx] at h; exact h ▸ hx

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  [ ⟨``invalid_duration_is_absent, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part03.cs", "L300-L307", ["animate.TimingAttributes#2", "attribute.dur"],
      "dur <= 0 is an error and is ignored: timing behaves exactly as with dur absent."⟩,
    ⟨``valid_duration_kept, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part03.cs", "L300-L307", ["animate.TimingAttributes"],
      "A positive dur is the simple duration."⟩,
    ⟨``simple_duration_positive, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part03.cs", "L300-L307", ["animate.TimingAttributes#2"],
      "Every simple duration used for timing is positive."⟩,
    ⟨``invalid_repeat_count_default, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part03.cs", "L309-L334", ["animate.TimingAttributes#3", "attribute.repeatCount"],
      "repeatCount <= 0 is ignored: the default single repetition applies."⟩,
    ⟨``finite_repeat_count_positive, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part03.cs", "L309-L334", ["animate.TimingAttributes#3"],
      "Finite repeat counts are always positive."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationTimingValidity

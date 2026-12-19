import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.cs — SMIL active duration (`ComputeTotalDuration`).
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerTiming

open SvgSkiaLean.Core.Models.Rat

/-- `none` = indefinite. -/
abbrev Dur := Option Rat

def minDur : Dur → Dur → Dur
  | none, d => d
  | d, none => d
  | some a, some b => some (rmin a b)

inductive RC | unspecified | indefinite | finite (n : Rat)
inductive RD | unspecified | indefinite | finite (d : Rat)

/-- `ComputeTotalDuration` before end/min/max constraints. -/
def totalDuration (dur : Rat) (rc : RC) (rd : RD) : Dur :=
  let t : Dur := match rc with
    | .indefinite => none
    | .finite n => some (dur * n)
    | .unspecified => some dur
  match rd with
  | .indefinite => match rc with | .finite _ => t | _ => none
  | .finite d => minDur t (some d)
  | .unspecified => t

/-- SMIL: with neither attribute the active duration is the simple duration. -/
theorem defaults_to_simple_duration (dur : Rat) : totalDuration dur .unspecified .unspecified = some dur := rfl

/-- `repeatCount` scales the simple duration. -/
theorem repeat_count_scales (dur n : Rat) : totalDuration dur (.finite n) .unspecified = some (dur * n) := rfl

/-- `repeatDur` caps the repeated duration (min rule). -/
theorem repeat_dur_caps (dur n d : Rat) : ∃ x, totalDuration dur (.finite n) (.finite d) = some x ∧ x ≤ d ∧ x ≤ dur * n := by
  exact ⟨rmin (dur * n) d, rfl, rmin_le_right _ _, rmin_le_left _ _⟩

/-- `repeatCount="indefinite"` with a finite `repeatDur` is bounded by `repeatDur`. -/
theorem indefinite_count_finite_dur (dur d : Rat) : totalDuration dur .indefinite (.finite d) = some d := rfl

/-- `repeatDur="indefinite"` without a finite `repeatCount` runs indefinitely. -/
theorem indefinite_repeat_dur (dur : Rat) : totalDuration dur .unspecified .indefinite = none := rfl

/-- A finite `repeatCount` wins over `repeatDur="indefinite"` (SMIL 3 §5.4.3 table). -/
theorem finite_count_beats_indefinite_dur (dur n : Rat) : totalDuration dur (.finite n) .indefinite = some (dur * n) := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationControllerTiming"
  [
    ⟨``defaults_to_simple_duration, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part04.cs", "L564-L585", ["animate.TimingAttributes", "animate.TimingAttributes", "attribute.dur"],
      "Active duration defaults to the simple duration."⟩,
    ⟨``repeat_count_scales, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part04.cs", "L564-L585", ["animate.TimingAttributes", "attribute.repeatCount"],
      "repeatCount multiplies the simple duration."⟩,
    ⟨``repeat_dur_caps, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part04.cs", "L564-L585", ["animate.TimingAttributes", "attribute.repeatDur"],
      "repeatDur caps the active duration (min rule)."⟩,
    ⟨``indefinite_count_finite_dur, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part04.cs", "L564-L585", ["animate.TimingAttributes"],
      "Indefinite repeatCount is bounded by a finite repeatDur."⟩,
    ⟨``indefinite_repeat_dur, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part04.cs", "L564-L585", ["animate.TimingAttributes"],
      "repeatDur=indefinite without repeatCount is indefinite."⟩,
    ⟨``finite_count_beats_indefinite_dur, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part04.cs", "L564-L585", ["animate.TimingAttributes"],
      "Finite repeatCount bounds an indefinite repeatDur."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerTiming

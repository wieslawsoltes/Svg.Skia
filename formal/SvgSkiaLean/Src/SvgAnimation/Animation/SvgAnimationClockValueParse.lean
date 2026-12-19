import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationParser.cs — clock-value parsing.

  `TryParseClockValue` trims, rejects `indefinite`, reads an optional sign, tries colon syntax,
  then dispatches on the suffix in the order `ms`, `min`, `h`, `s`, bare number (seconds).
  The suffix order matters because `ms` and `min` both end in, or share letters with, `s`/`m`.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationClockValueParse

inductive ClockUnit | ms | min | h | s
  deriving DecidableEq, Repr

/-- `ClockTimeUnit` scale to milliseconds. -/
def ClockUnit.millis : ClockUnit → Rat
  | .ms => 1 | .s => 1000 | .min => 60000 | .h => 3600000

/-- Suffix test on character lists (`EndsWith` + numeric prefix check abstracted away). -/
def endsWith (suffix x : List Char) : Bool := x.reverse.take suffix.length == suffix.reverse

/-- Suffix dispatch in source order. `isNumber` abstracts `TryParseInvariantDouble`. -/
def unitOf (x : List Char) (isNumber : Bool) : Option ClockUnit :=
  if endsWith ['m', 's'] x then some .ms
  else if endsWith ['m', 'i', 'n'] x then some .min
  else if endsWith ['h'] x then some .h
  else if endsWith ['s'] x then some .s
  else if isNumber then some .s else none

/-- Signed value in milliseconds (`TryCreateTimeSpan(scalar, sign, unit)`). -/
def toMillis (sign : Int) (scalar : Rat) (u : ClockUnit) : Rat := sign * scalar * u.millis

theorem millis_suffix_not_seconds (b : Bool) : unitOf ['2', '5', '0', 'm', 's'] b = some .ms := by
  cases b <;> decide

theorem minutes_suffix (b : Bool) : unitOf ['2', 'm', 'i', 'n'] b = some .min := by
  cases b <;> decide

theorem hours_suffix (b : Bool) : unitOf ['1', 'h'] b = some .h := by cases b <;> decide

theorem seconds_suffix (b : Bool) : unitOf ['5', 's'] b = some .s := by cases b <;> decide

theorem bare_number_is_seconds : unitOf ['5'] true = some .s := by decide

theorem garbage_rejected : unitOf ['5', 'x'] false = none := by decide

/-- A `ms` suffix always wins, regardless of what precedes it. -/
theorem ms_suffix_wins (x : List Char) (b : Bool) : unitOf (x ++ ['m', 's']) b = some .ms := by
  simp [unitOf, endsWith]

/-- The sign negates the offset exactly. -/
theorem negative_sign_negates (scalar : Rat) (u : ClockUnit) :
    toMillis (-1) scalar u = - toMillis 1 scalar u := by
  simp only [toMillis]; grind

/-- Unit scales are monotone: ms < s < min < h. -/
theorem unit_scales_ordered :
    ClockUnit.ms.millis < ClockUnit.s.millis ∧ ClockUnit.s.millis < ClockUnit.min.millis ∧
      ClockUnit.min.millis < ClockUnit.h.millis := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationParser"
  let f := "src/Svg.Animation/Animation/SvgAnimationParser.cs"
  [
    ⟨``millis_suffix_not_seconds, .impl, s, f, "L153-L156", ["animate.TimingAttributes"],
      "A ms suffix parses as milliseconds, not seconds."⟩,
    ⟨``minutes_suffix, .impl, s, f, "L157-L160", ["animate.TimingAttributes"],
      "A min suffix parses as minutes."⟩,
    ⟨``hours_suffix, .impl, s, f, "L161-L164", ["animate.TimingAttributes"],
      "An h suffix parses as hours."⟩,
    ⟨``seconds_suffix, .impl, s, f, "L165-L168", ["animate.TimingAttributes"],
      "An s suffix parses as seconds."⟩,
    ⟨``bare_number_is_seconds, .impl, s, f, "L169-L172", ["animate.TimingAttributes"],
      "A bare number is a seconds offset."⟩,
    ⟨``garbage_rejected, .impl, s, f, "L173-L176", [],
      "Unknown suffixes are rejected."⟩,
    ⟨``ms_suffix_wins, .impl, s, f, "L153-L168", ["animate.TimingAttributes"],
      "The ms suffix is tested before s for every prefix."⟩,
    ⟨``negative_sign_negates, .impl, s, f, "L131-L151", ["animate.TimingAttributes"],
      "A leading minus negates the offset."⟩,
    ⟨``unit_scales_ordered, .impl, s, f, "L153-L172", ["animate.TimingAttributes"],
      "Clock unit scales are strictly ordered."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationClockValueParse

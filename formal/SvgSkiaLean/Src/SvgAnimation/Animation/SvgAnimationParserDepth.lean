import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Animation/Animation/SvgAnimationParser.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserDepth

/-- `TryParseWallclockTimingSpec`: a `wallclock(...)` function with a non-empty argument that the
    date parser accepts. -/
def wallclock {T : Type} (argument : Option String) (parse : String → Option T) : Option T :=
  match argument with
  | some a => if a.isEmpty then none else parse a
  | none => none

theorem wallclock_spec {T : Type} (a : String) (parse : String → Option T) :
    wallclock (none : Option String) parse = none ∧ wallclock (some "") parse = none ∧
    (a ≠ "" → wallclock (some a) parse = parse a) := by
  refine ⟨rfl, rfl, fun h => ?_⟩
  simp [wallclock, String.isEmpty_iff, h]

/-- `ParseNumberList`: blank input or a parse failure yields an empty list (never an exception). -/
def numberList (trimmed : Option String) (parse : String → Option (List Rat)) : List Rat :=
  match trimmed with
  | some t => (parse t).getD []
  | none => []

theorem number_list_spec (t : String) (parse : String → Option (List Rat)) (xs : List Rat) :
    numberList none parse = [] ∧ (parse t = none → numberList (some t) parse = []) ∧
    (parse t = some xs → numberList (some t) parse = xs) := by
  refine ⟨rfl, fun h => by simp [numberList, h], fun h => by simp [numberList, h]⟩

/-- `TryParseInvariantFloat`: trimmed, non-empty, parseable and finite. -/
def parseFloat (trimmed : String) (parse : String → Option Rat) (finite : Rat → Bool) : Option Rat :=
  if trimmed.isEmpty then none
  else match parse trimmed with
    | some x => if finite x then some x else none
    | none => none

theorem parse_float_sound (t : String) (parse : String → Option Rat) (finite : Rat → Bool) (x : Rat)
    (h : parseFloat t parse finite = some x) : t ≠ "" ∧ parse t = some x ∧ finite x = true := by
  unfold parseFloat at h
  split at h
  · simp at h
  · rename_i hne
    split at h
    · rename_i y hy
      split at h
      · simp at h; subst h; exact ⟨by simpa [String.isEmpty_iff] using hne, hy, by assumption⟩
      · simp at h
    · simp at h

/-- `TryParseClockValueWithSuffix`: the suffix must be present and the remaining scalar non-empty. -/
def clockWithSuffix (stripped : Option String) (parse : String → Option Rat) : Option Rat :=
  match stripped with
  | some s => if s.isEmpty then none else parse s
  | none => none

theorem clock_with_suffix_spec (s : String) (parse : String → Option Rat) :
    clockWithSuffix none parse = none ∧ clockWithSuffix (some "") parse = none ∧
    (s ≠ "" → clockWithSuffix (some s) parse = parse s) := by
  refine ⟨rfl, rfl, fun h => ?_⟩
  simp [clockWithSuffix, String.isEmpty_iff, h]

/-- `ToLowerAscii` on character codes: only `A`–`Z` change, and lowering twice is lowering once. -/
def lowerAscii (n : Nat) : Nat := if 65 ≤ n ∧ n ≤ 90 then n + 32 else n

theorem lower_ascii_spec (n : Nat) :
    lowerAscii (lowerAscii n) = lowerAscii n ∧ (¬ (65 ≤ n ∧ n ≤ 90) → lowerAscii n = n) := by
  constructor
  · by_cases h : 65 ≤ n ∧ n ≤ 90
    · have h2 : ¬ (65 ≤ n + 32 ∧ n + 32 ≤ 90) := by omega
      rw [show lowerAscii n = n + 32 by simp [lowerAscii, h]]
      simp only [lowerAscii, h2, ite_false]
    · simp [lowerAscii, h]
  · intro h; simp [lowerAscii, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationParser"
  let f := "src/Svg.Animation/Animation/SvgAnimationParser.cs"
  [ ⟨``wallclock_spec, .impl, s, f, "L302-L318", [], "wallclock() needs a non-empty argument that parses as a date."⟩,
    ⟨``number_list_spec, .impl, s, f, "L416-L432", [], "Number lists parse to their values, or to an empty list on blank or bad input."⟩,
    ⟨``parse_float_sound, .impl, s, f, "L473-L495", [], "Accepted floats are non-empty, parsed and finite."⟩,
    ⟨``clock_with_suffix_spec, .impl, s, f, "L537-L547", [], "Suffixed clock values need the suffix and a non-empty scalar."⟩,
    ⟨``lower_ascii_spec, .impl, s, f, "L961-L966", [], "ASCII lowering changes only A-Z and is idempotent."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserDepth

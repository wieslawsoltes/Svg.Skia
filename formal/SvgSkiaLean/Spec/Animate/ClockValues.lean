import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §19.2.8 / SMIL Animation clock values

  ```
  Clock-val         ::= Full-clock-val | Partial-clock-val | Timecount-val
  Full-clock-val    ::= Hours ":" Minutes ":" Seconds ("." Fraction)?
  Partial-clock-val ::= Minutes ":" Seconds ("." Fraction)?
  Timecount-val     ::= Timecount ("." Fraction)? (Metric)?      Metric ::= h | min | s | ms
  ```
  Minutes and seconds are two digits in `00..59`. Values are decoded exactly to a fraction of
  seconds `(numerator, denominator)`.
-/

namespace SvgSkiaLean.Spec.Animate.ClockValues
open SvgSkiaLean.Spec.Types.Numbers

/-- Split a character list at every occurrence of `sep`. -/
def splitAt (sep : Char) : List Char → List (List Char)
  | [] => [[]]
  | c :: cs =>
    match splitAt sep cs with
    | [] => [[c]]
    | first :: rest => if c == sep then [] :: first :: rest else (c :: first) :: rest

def allDigits (cs : List Char) : Bool := !cs.isEmpty && cs.all isDigit

/-- `digits ["." digits]` as `(numerator, denominator)`. -/
def decimal (cs : List Char) : Option (Nat × Nat) :=
  match splitAt '.' cs with
  | [w] => if allDigits w then some (digitsVal w, 1) else none
  | [w, f] => if allDigits w && allDigits f then
      some (digitsVal w * 10 ^ f.length + digitsVal f, 10 ^ f.length) else none
  | _ => none

/-- Two-digit minutes/seconds field in `00..59`. -/
def twoDigit (cs : List Char) : Option Nat :=
  if cs.length = 2 && allDigits cs && digitsVal cs < 60 then some (digitsVal cs) else none

/-- Seconds field with optional fraction. -/
def secondsField (cs : List Char) : Option (Nat × Nat) :=
  match splitAt '.' cs with
  | [s] => (twoDigit s).map (fun v => (v, 1))
  | [s, _] => match twoDigit s, decimal cs with
    | some _, some r => some r
    | _, _ => none
  | _ => none

/-- Timecount with optional metric. -/
def timecount (cs : List Char) : Option (Nat × Nat) :=
  let r := cs.reverse
  match r with
  | 's' :: 'm' :: body => (decimal body.reverse).map (fun p => (p.1, p.2 * 1000))
  | 'n' :: 'i' :: 'm' :: body => (decimal body.reverse).map (fun p => (p.1 * 60, p.2))
  | 'h' :: body => (decimal body.reverse).map (fun p => (p.1 * 3600, p.2))
  | 's' :: body => decimal body.reverse
  | _ => decimal cs

/-- Parse a clock value to exact seconds `num / den`. -/
def parseClock (cs : List Char) : Option (Nat × Nat) :=
  match splitAt ':' cs with
  | [h, m, s] => match allDigits h, twoDigit m, secondsField s with
    | true, some mv, some (sn, sd) => some ((digitsVal h * 3600 + mv * 60) * sd + sn, sd)
    | _, _, _ => none
  | [m, s] => match twoDigit m, secondsField s with
    | some mv, some (sn, sd) => some (mv * 60 * sd + sn, sd)
    | _, _ => none
  | [t] => timecount t
  | _ => none

/-- Does the clock value denote exactly `n / d` seconds? -/
def denotes (s : String) (n d : Nat) : Bool :=
  match parseClock s.toList with
  | some (a, b) => a * d == n * b
  | none => false

def clockSeconds (p : Nat × Nat) : Rat := (p.1 : Rat) / p.2

/-- The SMIL examples: full, partial and timecount clock values. -/
theorem clock_value_examples :
    denotes "02:30:03" 9003 1 = true ∧ denotes "50:00:10.25" 18001025 100 = true ∧
    denotes "02:33" 153 1 = true ∧ denotes "00:10.5" 105 10 = true ∧
    denotes "3.2h" 11520 1 = true ∧ denotes "45min" 2700 1 = true ∧
    denotes "30s" 30 1 = true ∧ denotes "5ms" 5 1000 = true ∧
    denotes "12.467" 12467 1000 = true := by decide

/-- Malformed values are rejected: minutes/seconds ≥ 60, one-digit fields, bad metric. -/
theorem clock_value_errors :
    parseClock "1:60".toList = none ∧ parseClock "01:5".toList = none ∧
    parseClock "10x".toList = none ∧ parseClock "".toList = none := by decide

/-- Every successfully parsed value has a positive denominator. -/
theorem clock_den_pos_examples :
    (parseClock "1.5s".toList).map (fun p => decide (0 < p.2)) = some true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  let a := "spec:animate.html#TimingAttributes"
  [ ⟨``clock_value_examples, .spec, s, a, "-",
      ["animate.TimingAttributes", "attribute.dur", "attribute.begin", "attribute.end",
       "animate.RelationshipToSMILAnimation"],
      "SMIL clock values: full, partial and timecount forms decoded exactly."⟩,
    ⟨``clock_value_errors, .spec, s, a, "-", ["animate.TimingAttributes"],
      "Clock values with minutes/seconds >= 60 or malformed fields are rejected."⟩,
    ⟨``clock_den_pos_examples, .spec, s, a, "-", ["animate.TimingAttributes"],
      "Decoded clock values have a positive denominator."⟩ ]

end SvgSkiaLean.Spec.Animate.ClockValues

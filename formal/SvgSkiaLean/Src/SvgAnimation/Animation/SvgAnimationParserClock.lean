import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationParser.cs — SMIL clock values

  Models of `TryParseClockValue` (both overloads), `TryParseClockValueWithSuffix`,
  `TryParseColonClockValue`, `TryCreateTimeSpan`, `IsFinite` and the invariant-culture number
  parsers. A clock value is a signed full/partial clock (`[h:]mm:ss[.f]`, minutes and seconds
  below 60) or a timecount with a `ms`/`min`/`h`/`s` suffix (default seconds); `indefinite` and
  non-finite numbers are not clock values; values whose magnitude overflows `TimeSpan` are
  rejected. Durations are in seconds (exact rationals).
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserClock

/-- IEEE results of `double.TryParse` (finite, NaN, ±∞). -/
inductive Num | finite (x : Rat) | nan | posInf | negInf
  deriving DecidableEq, Repr

/-- `IsFinite`. -/
def isFinite : Num → Bool | .finite _ => true | _ => false

/-- `TryParseInvariantDouble` / `TryParseInvariantFloat` after `TryParse`: only finite values. -/
def acceptFinite : Option Num → Option Rat
  | some (.finite x) => some x
  | _ => none

theorem accept_finite_only (o : Option Num) (x : Rat) (h : acceptFinite o = some x) : o = some (.finite x) := by
  cases o with
  | none => simp [acceptFinite] at h
  | some n => cases n <;> simp [acceptFinite] at h; subst h; rfl

theorem non_finite_rejected : acceptFinite (some .nan) = none ∧ acceptFinite (some .posInf) = none ∧
    acceptFinite (some .negInf) = none := ⟨rfl, rfl, rfl⟩

/-- `IsFinite` holds exactly for finite IEEE values. -/
theorem is_finite_iff (n : Num) : isFinite n = true ↔ ∃ x, n = .finite x := by
  cases n <;> simp [isFinite]

/-- The string overload rejects null/blank text before parsing. -/
def stringOverload (blank : Bool) (o : Option Num) : Option Rat := if blank then none else acceptFinite o

theorem string_overload_blank (o : Option Num) : stringOverload true o = none := rfl

theorem string_overload_delegates (o : Option Num) : stringOverload false o = acceptFinite o := rfl

/-- One digit step of `TryParseInvariantInt` with `NumberStyles.None` (digits only). -/
def digitStep (n : Nat) (c : Char) : Option Nat :=
  if '0' ≤ c ∧ c ≤ '9' then some (n * 10 + (c.toNat - '0'.toNat)) else none

def parseDigits : List Char → Option Nat
  | [] => none
  | cs => cs.foldl (fun acc c => acc.bind (digitStep · c)) (some 0)

theorem fold_none (cs : List Char) : cs.foldl (fun acc c => acc.bind (digitStep · c)) none = none := by
  induction cs with
  | nil => rfl
  | cons _ _ ih => simpa using ih

/-- A sign is never accepted by the integer parser (minutes/hours cannot be negative). -/
theorem digits_reject_sign (rest : List Char) : parseDigits ('-' :: rest) = none ∧ parseDigits ('+' :: rest) = none := by
  have h1 : digitStep 0 '-' = none := by decide
  have h2 : digitStep 0 '+' = none := by decide
  constructor <;> simp [parseDigits, h1, h2, fold_none]

/-- Every accepted integer text consists of decimal digits. -/
theorem digits_only (cs : List Char) (n : Nat) (h : parseDigits cs = some n) : ∀ c ∈ cs, '0' ≤ c ∧ c ≤ '9' := by
  cases cs with
  | nil => simp [parseDigits] at h
  | cons x xs =>
    have key : ∀ (l : List Char) (acc : Option Nat) (m : Nat),
        l.foldl (fun a c => a.bind (digitStep · c)) acc = some m → ∀ c ∈ l, '0' ≤ c ∧ c ≤ '9' := by
      intro l; induction l with
      | nil => intro _ _ _ c hc; simp at hc
      | cons y ys ih =>
        intro acc m hf c hc
        simp only [List.foldl_cons] at hf
        cases acc with
        | none => simp [fold_none] at hf
        | some a =>
          by_cases hy : '0' ≤ y ∧ y ≤ '9'
          · simp at hc; rcases hc with rfl | hc
            · exact hy
            · exact ih _ m hf c hc
          · have : (some a).bind (digitStep · y) = none := by simp [digitStep, hy]
            rw [this, fold_none] at hf; simp at hf
    exact key (x :: xs) (some 0) n h

/-- `TryParseColonClockValue` on parsed components. -/
def colon (hours : Nat) (minutes : Nat) (seconds : Rat) : Option Rat :=
  if minutes < 60 ∧ 0 ≤ seconds ∧ seconds < 60 then some (hours * 3600 + minutes * 60 + seconds) else none

theorem colon_value (h m : Nat) (s : Rat) (hm : m < 60) (hs0 : 0 ≤ s) (hs : s < 60) :
    colon h m s = some (h * 3600 + m * 60 + s) := by simp [colon, hm, hs0, hs]

theorem colon_rejects_out_of_range (h m : Nat) (s : Rat) (hbad : 60 ≤ m ∨ s < 0 ∨ 60 ≤ s) :
    colon h m s = none := by
  unfold colon; split
  · rename_i hc; grind
  · rfl

/-- Later seconds give later instants (same hours and minutes). -/
theorem colon_monotone_seconds (h m : Nat) (s s' d d' : Rat) (hlt : s < s')
    (h1 : colon h m s = some d) (h2 : colon h m s' = some d') : d < d' := by
  unfold colon at h1 h2
  split at h1 <;> split at h2 <;> simp_all <;> grind

inductive Unit | ms | min | h | s
  deriving DecidableEq, Repr

def scale : Unit → Rat | .ms => 1 / 1000 | .min => 60 | .h => 3600 | .s => 1

/-- `TryCreateTimeSpan`: overflow beyond `limit` seconds is rejected; the sign is applied last. -/
def createTimeSpan (limit : Rat) (x : Rat) (negative : Bool) (u : Unit) : Option Rat :=
  let v := x * scale u
  if v ≤ limit ∧ -limit ≤ v then some (if negative then -v else v) else none

theorem create_time_span_bounded (limit x : Rat) (neg : Bool) (u : Unit) (d : Rat)
    (h : createTimeSpan limit x neg u = some d) : -limit ≤ d ∧ d ≤ limit := by
  unfold createTimeSpan at h
  by_cases hb : x * scale u ≤ limit ∧ -limit ≤ x * scale u
  · simp only [hb, and_self, ite_true, Option.some.injEq] at h
    cases neg <;> simp at h <;> grind
  · simp [hb] at h

/-- The body of a clock value after the optional sign. -/
inductive Body | indefinite | colon (h m : Nat) (s : Rat) | timecount (x : Rat) (u : Unit) | invalid

/-- `TryParseClockValue`. -/
def parse (limit : Rat) (negative : Bool) : Body → Option Rat
  | .indefinite => none
  | .invalid => none
  | .colon h m s => (colon h m s).map (fun d => if negative then -d else d)
  | .timecount x u => createTimeSpan limit x negative u

/-- `indefinite` is never a clock value (with or without sign). -/
theorem indefinite_not_clock (limit : Rat) (neg : Bool) : parse limit neg .indefinite = none := rfl

/-- A leading `-` negates every clock value. -/
theorem minus_negates (limit : Rat) (b : Body) : parse limit true b = (parse limit false b).map (- ·) := by
  cases b with
  | indefinite => rfl
  | invalid => rfl
  | colon h m s => simp [parse]
  | timecount x u => unfold parse createTimeSpan; split <;> simp

/-- Units scale as SMIL specifies: `1h = 60min = 3600s = 3600000ms`. -/
theorem unit_scales : scale .h = 60 * scale .min ∧ scale .min = 60 * scale .s ∧ scale .s = 1000 * scale .ms := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationParser"
  let f := "src/Svg.Animation/Animation/SvgAnimationParser.cs"
  [ ⟨``accept_finite_only, .impl, s, f, "L497-L519", ["types.BasicDataTypes"],
      "TryParseInvariantDouble only yields finite numbers."⟩,
    ⟨``non_finite_rejected, .impl, s, f, "L473-L495", [], "TryParseInvariantFloat rejects NaN and infinities."⟩,
    ⟨``is_finite_iff, .impl, s, f, "L802-L810", [], "IsFinite classifies exactly the finite IEEE values."⟩,
    ⟨``string_overload_blank, .impl, s, f, "L467-L471", [], "The string overload rejects blank text."⟩,
    ⟨``string_overload_delegates, .impl, s, f, "L115-L119", [], "TryParseClockValue(string) delegates to the span parser for non-blank text."⟩,
    ⟨``digits_reject_sign, .impl, s, f, "L521-L535", [], "TryParseInvariantInt (NumberStyles.None) rejects signs."⟩,
    ⟨``colon_value, .impl, s, f, "L549-L605", ["animate.TimingAttributes"],
      "Full/partial clock values denote h*3600 + m*60 + s seconds."⟩,
    ⟨``colon_rejects_out_of_range, .impl, s, f, "L549-L605", ["animate.TimingAttributes"],
      "Minutes or seconds outside [0,60) are rejected."⟩,
    ⟨``colon_monotone_seconds, .impl, s, f, "L549-L605", [], "Clock values are increasing in their seconds field."⟩,
    ⟨``digits_only, .impl, s, f, "L521-L535", [], "TryParseInvariantInt accepts decimal digits only."⟩,
    ⟨``create_time_span_bounded, .impl, s, f, "L776-L800", [], "TryCreateTimeSpan rejects overflowing values."⟩,
    ⟨``indefinite_not_clock, .impl, s, f, "L115-L119", ["animate.TimingAttributes"], "indefinite is not a clock value."⟩,
    ⟨``minus_negates, .impl, s, f, "L121-L177", ["animate.TimingAttributes"], "A leading minus negates every clock value."⟩,
    ⟨``unit_scales, .impl, s, f, "L537-L547", ["animate.TimingAttributes"], "Timecount suffixes scale as SMIL specifies."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationParserClock

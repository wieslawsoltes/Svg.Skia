import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §19.2.8 timing: active duration, repetition, `fill`, `restart`, `min`/`max`

  Times are `Option Rat` with `none` = *indefinite*. Following SMIL Animation:
  * intermediate active duration `IAD`: `dur` alone; `dur·repeatCount`; `repeatDur`; or the
    minimum of both repeat rules;
  * `end` truncates: `min(IAD, end - begin)`; then `min`/`max` clamp (ignored when `min > max`);
  * the simple time within an iteration is `t mod dur`; at an active end that is a multiple of
    `dur` the frozen value is the value at the *end* of the simple duration;
  * `fill="freeze"` keeps the frozen value after the active end, `remove` restores the base;
  * `restart="always | whenNotActive | never"`.
-/

namespace SvgSkiaLean.Spec.Animate.Timing
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Spec.Types.Numbers

abbrev Time := Option Rat

/-- `min` on possibly indefinite times. -/
def tmin : Time → Time → Time
  | none, b => b
  | a, none => a
  | some a, some b => some (rmin a b)

def tmul : Time → Time → Time
  | some a, some b => some (a * b)
  | _, _ => none

/-- Intermediate active duration from `dur`, `repeatCount`, `repeatDur`
    (outer `Option` = attribute specified). -/
def intermediateAD (dur : Time) (repeatCount : Option Time) (repeatDur : Option Time) : Time :=
  match repeatCount, repeatDur with
  | none, none => dur
  | some rc, none => tmul dur rc
  | none, some rd => rd
  | some rc, some rd => tmin (tmul dur rc) rd

/-- Active duration with `end` and `min`/`max`. -/
def activeDuration (dur : Time) (rc rd : Option Time) (endMinusBegin : Time)
    (mn : Rat) (mx : Time) : Time :=
  let pad := tmin (intermediateAD dur rc rd) endMinusBegin
  let ok := match mx with | some m => mn ≤ m | none => true
  if !ok then pad
  else match pad with
    | some a => some (match mx with | some m => rmin m (rmax mn a) | none => rmax mn a)
    | none => mx

theorem intermediate_ad_rules (d r rd : Rat) :
    intermediateAD (some d) none none = some d ∧
    intermediateAD (some d) (some (some r)) none = some (d * r) ∧
    intermediateAD (some d) none (some (some rd)) = some rd ∧
    intermediateAD (some d) (some (some r)) (some (some rd)) = some (rmin (d * r) rd) ∧
    intermediateAD (some d) (some none) none = none ∧
    intermediateAD none (some (some r)) (some (some rd)) = some rd := by
  simp [intermediateAD, tmul, tmin]

/-- `end` truncates the active duration; `min`/`max` clamp it when `min ≤ max`. -/
theorem active_duration_rules (d e mn mx : Rat) (h : mn ≤ mx) :
    activeDuration (some d) none none none 0 none = some (rmax 0 d) ∧
    activeDuration (some d) none none (some e) 0 none = some (rmax 0 (rmin d e)) ∧
    (∃ a, activeDuration (some d) none none none mn (some mx) = some a ∧ mn ≤ a ∧ a ≤ mx) ∧
    activeDuration none none none none mn (some mx) = some mx := by
  refine ⟨by simp [activeDuration, intermediateAD, tmin], by simp [activeDuration, intermediateAD, tmin], ?_, ?_⟩
  · refine ⟨rmin mx (rmax mn d), by simp [activeDuration, intermediateAD, tmin, h], ?_, rmin_le_left _ _⟩
    simp only [rmin, rmax]; split <;> split <;> grind
  · simp only [activeDuration, intermediateAD, tmin]; split <;> simp_all

/-- `max < min`: both constraints are ignored. -/
theorem min_max_conflict_ignored (d : Rat) :
    activeDuration (some d) none none none 5 (some 2) = some d := by
  simp only [activeDuration, intermediateAD, tmin]
  have : ¬ ((5 : Rat) ≤ 2) := by grind
  simp [this]

/-- Simple time inside the current iteration. -/
def simpleTime (d t : Rat) : Rat := t - d * ((t / d).floor : Rat)

/-- Simple time used for the frozen value at the active end `ad`. -/
def frozenSimpleTime (d ad : Rat) : Rat :=
  let s := simpleTime d ad
  if s = 0 ∧ 0 < ad then d else s

theorem frozen_time_rules (d : Rat) (hd : 0 < d) :
    frozenSimpleTime d (2 * d) = d ∧ frozenSimpleTime d (5 / 2 * d) = d / 2 := by
  have e1 : (2 * d) / d = ((2 : Int) : Rat) := by grind
  have e2 : (5 / 2 * d) / d = ((2 : Int) : Rat) + 1 / 2 := by grind
  have f2 : ((2 : Int) + (1 / 2 : Rat)).floor = 2 := by
    rw [Rat.add_comm, Rat.floor_add_intCast]
    have a := (Rat.le_floor_iff (x := 0) (a := (1 / 2 : Rat))).mpr (by grind)
    have b := (Rat.floor_lt_iff (a := (1 / 2 : Rat)) (x := 1)).mpr (by grind)
    omega
  constructor
  · simp only [frozenSimpleTime, simpleTime, e1, Rat.floor_intCast]
    have : (2 * d - d * ((2 : Int) : Rat) = 0) := by grind
    simp only [this, true_and]
    rw [ite_pos_of (show (0 : Rat) < 2 * d by grind)]
  · simp only [frozenSimpleTime, simpleTime, e2, f2]
    have : ¬ (5 / 2 * d - d * ((2 : Int) : Rat) = 0) := by grind
    simp only [this, false_and, ite_false]
    grind

inductive Fill | freeze | remove
  deriving Repr, DecidableEq

/-- Presentation value after the active duration has ended. -/
def afterEnd {α : Type} (f : Fill) (base frozen : α) : α :=
  match f with
  | .freeze => frozen
  | .remove => base

/-- Presentation value over document time for an animation beginning at `b` with active
    duration `ad` and animation function `f` of the active time. -/
def presentation (fill : Fill) (base : Rat) (f : Rat → Rat) (b ad t : Rat) : Rat :=
  if t < b then base else if t < b + ad then f (t - b) else afterEnd fill base (f ad)

/-- Before `begin` the base value shows; during the active duration the animation; afterwards
    `freeze` holds the end value and `remove` restores the base. -/
theorem fill_rules (base b ad t : Rat) (f : Rat → Rat) (had : 0 ≤ ad) :
    (t < b → presentation .freeze base f b ad t = base) ∧
    (b ≤ t → t < b + ad → presentation .remove base f b ad t = f (t - b)) ∧
    (b + ad ≤ t → presentation .freeze base f b ad t = f ad) ∧
    (b + ad ≤ t → presentation .remove base f b ad t = base) := by
  refine ⟨fun h => by simp [presentation, h], fun h1 h2 => ?_, fun h => ?_, fun h => ?_⟩
  · have : ¬ t < b := by grind
    simp [presentation, this, h2]
  · have h1 : ¬ t < b := by grind
    have h2 : ¬ t < b + ad := by grind
    simp [presentation, h1, h2, afterEnd]
  · have h1 : ¬ t < b := by grind
    have h2 : ¬ t < b + ad := by grind
    simp [presentation, h1, h2, afterEnd]

inductive Restart | always | whenNotActive | never
  deriving Repr, DecidableEq

/-- May a begin event (re)start the element? -/
def mayBegin (r : Restart) (active hasPlayed : Bool) : Bool :=
  match r with
  | .always => true
  | .whenNotActive => !active
  | .never => !hasPlayed

theorem restart_rules :
    mayBegin .always true true = true ∧ mayBegin .whenNotActive true true = false ∧
    mayBegin .whenNotActive false true = true ∧ mayBegin .never false true = false ∧
    mayBegin .never false false = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  let a := "spec:animate.html#TimingAttributes"
  [ ⟨``intermediate_ad_rules, .spec, s, a, "-",
      ["animate.TimingAttributes", "attribute.dur", "attribute.repeatCount", "attribute.repeatDur"],
      "Active duration from dur, dur*repeatCount, repeatDur, or the minimum of both."⟩,
    ⟨``active_duration_rules, .spec, s, a, "-",
      ["animate.TimingAttributes", "attribute.end", "attribute.min", "attribute.max"],
      "end truncates the active duration; min/max clamp it."⟩,
    ⟨``min_max_conflict_ignored, .spec, s, a, "-", ["attribute.min", "attribute.max"],
      "min > max: both constraints are ignored."⟩,
    ⟨``frozen_time_rules, .spec, s, a, "-", ["animate.TimingAttributes", "attribute.fill"],
      "Frozen value at an exact multiple of dur is the end-of-iteration value."⟩,
    ⟨``fill_rules, .spec, s, a, "-", ["animate.TimingAttributes", "attribute.fill"],
      "fill=freeze keeps the frozen value; remove restores the base value."⟩,
    ⟨``restart_rules, .spec, s, a, "-", ["animate.TimingAttributes", "attribute.restart"],
      "restart=always/whenNotActive/never gate new begins."⟩ ]

end SvgSkiaLean.Spec.Animate.Timing

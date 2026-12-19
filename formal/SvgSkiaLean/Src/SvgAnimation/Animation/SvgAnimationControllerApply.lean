import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part03.cs — sampling and application

  * `IsTimeInActiveInterval`: the active interval is `[begin, end)`; a zero-length interval is
    active only at its begin; an indefinite one never ends (SMIL 3 §5.4.5).
  * `CreateSampleAtElapsed`: iteration `⌊elapsed / dur⌋`, progress `(elapsed mod dur) / dur`, and at
    an exact iteration boundary the previous iteration at progress 1 (end-point sampling, so a
    frozen animation shows its final value, SVG 1.1 §19.2.8 `fill="freeze"`).
  * `ParseRepeatCount` / `TryGetSimpleDuration`: `repeatCount ≤ 0` and `dur ≤ 0` are ignored.
  * Repeat events (`id.repeat(n)`): strictly inside the active interval, at most `⌈count⌉ − 1`,
    4096 for unbounded intervals.
  * Application: `set` needs `to`; `additive="sum"` composes with the base value; unresolved
    targets are skipped. Times are `Nat` ticks; progress is a pair (numerator, duration).
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerApply

/-! ## Active interval -/

def isActive (begin : Nat) (stop : Option Nat) (t : Nat) : Bool :=
  match stop with
  | none => true
  | some e => if e = begin then t = begin else decide (t < e)

theorem indefinite_always_active (b t : Nat) : isActive b none t = true := rfl

theorem zero_length_active_at_begin (b t : Nat) : isActive b (some b) t = decide (t = b) := by
  simp [isActive]

theorem inactive_at_end (b e : Nat) (h : e ≠ b) : isActive b (some e) e = false := by
  simp [isActive, h]

/-! ## Sampling -/

/-- `CreateSampleAtElapsed`: `(progressNumerator, iteration)` with progress `num / dur`. -/
def sampleAt (dur elapsed : Nat) : Nat × Nat :=
  if dur = 0 then (1, 0)
  else if elapsed = 0 then (0, 0)
  else if elapsed % dur = 0 then (dur, elapsed / dur - 1)
  else (elapsed % dur, elapsed / dur)

theorem sample_start (d : Nat) (h : 0 < d) : sampleAt d 0 = (0, 0) := by simp [sampleAt]; omega

/-- At the end of the first iteration the sample is progress 1 of iteration 0. -/
theorem sample_end_of_first_iteration (d : Nat) (h : 0 < d) : sampleAt d d = (d, 0) := by
  have h1 : d ≠ 0 := by omega
  simp [sampleAt, h1, Nat.div_self h]

theorem sample_progress_bounded (d e : Nat) (h : 0 < d) : (sampleAt d e).1 ≤ d := by
  unfold sampleAt; split
  · omega
  · split
    · simp
    · split
      · simp
      · simp only; exact Nat.le_of_lt (Nat.mod_lt _ h)

/-- The sampled iteration has started: `iteration · dur ≤ elapsed`. -/
theorem sample_iteration_started (d e : Nat) (h : 0 < d) : (sampleAt d e).2 * d ≤ e := by
  unfold sampleAt; split
  · omega
  · split
    · simp
    · split
      · simp only; have := Nat.div_mul_le_self e d
        have : (e / d - 1) * d ≤ e / d * d := Nat.mul_le_mul_right _ (Nat.sub_le _ _)
        omega
      · simp only; exact Nat.div_mul_le_self e d

/-! ## repeatCount and dur -/

inductive RepeatCount | defaultOne | indefinite | finite (n : Nat)
  deriving DecidableEq, Repr

/-- `ParseRepeatCount` (counts scaled to integers). -/
def parseRepeatCount (present isIndefinite : Bool) (parsed : Option Int) : RepeatCount :=
  if !present then .defaultOne else if isIndefinite then .indefinite
  else match parsed with | some n => if 0 < n then .finite n.toNat else .defaultOne | none => .defaultOne

theorem nonpositive_repeat_count_ignored (n : Int) (h : n ≤ 0) : parseRepeatCount true false (some n) = .defaultOne := by
  simp [parseRepeatCount]; omega

/-- `TryGetSimpleDuration`: only positive durations. -/
def simpleDuration (parsed : Option Int) : Option Nat :=
  match parsed with | some d => if 0 < d then some d.toNat else none | none => none

theorem zero_duration_ignored : simpleDuration (some 0) = none := rfl

/-! ## Repeat events -/

/-- `ResolveRepeatEventLimit`. -/
def repeatLimit (count : RepeatCount) (dur : Nat) (begin : Nat) (stop : Option Nat) : Nat :=
  match count with
  | .finite n => n - 1
  | _ => match stop with
    | some e => if e ≤ begin then 0 else (e - begin) / dur
    | none => 4096

theorem unbounded_repeat_events_capped (b d : Nat) : repeatLimit .indefinite d b none = 4096 := rfl

theorem finite_repeat_events (n d b : Nat) (s : Option Nat) : repeatLimit (.finite n) d b s = n - 1 := rfl

/-- `AddRepeatEventInstance`: iteration `k ≥ 1` at `begin + k·dur`, strictly inside the interval. -/
def repeatEvent (begin dur : Nat) (stop : Option Nat) (k : Nat) : Option Nat :=
  if k = 0 then none
  else
    let t := begin + dur * k
    if t ≤ begin then none
    else match stop with | some e => if t ≥ e then none else some t | none => some t

theorem repeat_event_inside (b d k t : Nat) (s : Option Nat) (h : repeatEvent b d s k = some t) :
    b < t ∧ (∀ e, s = some e → t < e) := by
  unfold repeatEvent at h
  split at h
  · simp at h
  · simp only at h
    split at h
    · simp at h
    · rename_i hle
      cases s with
      | none => simp at h; subst h; exact ⟨by omega, by simp⟩
      | some e =>
        simp only at h; split at h
        · simp at h
        · simp at h; subst h; refine ⟨by omega, ?_⟩; intro e' he; simp at he; subst he; omega

theorem no_zeroth_repeat (b d : Nat) (s : Option Nat) : repeatEvent b d s 0 = none := rfl

/-! ## Event instances -/

inductive EventType | beginE | endE | repeatE
  deriving DecidableEq, Repr

/-- `ResolveAnimationEventInstances`: `begin`/`end` events of the dependency's intervals (indefinite
    ends produce none), sorted. -/
def eventTimes (ty : EventType) (intervals : List (Nat × Option Nat)) : List Nat :=
  match ty with
  | .beginE => intervals.map (·.1)
  | .endE => intervals.filterMap (·.2)
  | .repeatE => []

theorem begin_events_per_interval (is : List (Nat × Option Nat)) : (eventTimes .beginE is).length = is.length := by
  simp [eventTimes]

theorem indefinite_end_no_event (b : Nat) : eventTimes .endE [(b, none)] = [] := rfl

/-- `ResolveTimingInstancesDetailed`: an offset spec contributes its offset; an event spec contributes
    `event + offset` for each recorded event (none when nothing was recorded). -/
def specInstances (isEvent : Bool) (offset : Nat) (recorded : List Nat) : List Nat :=
  if isEvent then recorded.map (· + offset) else [offset]

theorem offset_spec_instance (o : Nat) (r : List Nat) : specInstances false o r = [o] := rfl

theorem unrecorded_event_no_instance (o : Nat) : specInstances true o [] = [] := rfl

/-! ## Current interval and samples -/

inductive IntervalState | active | frozen | none
  deriving DecidableEq, Repr

/-- `TryResolveCurrentInterval`. -/
def currentState (selected : Bool) (active freeze : Bool) : IntervalState :=
  if !selected then .none else if active then .active else if freeze then .frozen else .none

theorem remove_fill_after_end : currentState true false false = .none := rfl

/-- `TryGetAnimationSample`: frozen intervals sample at their active end. -/
def sampleElapsed (state : IntervalState) (begin t : Nat) (stop : Option Nat) : Nat :=
  match state, stop with
  | .frozen, some e => e - begin
  | _, _ => t - begin

theorem frozen_sample_at_end (b t e : Nat) : sampleElapsed .frozen b t (some e) = e - b := rfl

/-- `TryGetSetSample`: `set` applies while active, or frozen with `fill="freeze"`. -/
def setApplies (state : IntervalState) : Bool := state != .none

theorem set_not_applied_outside (s : IntervalState) (h : s = .none) : setApplies s = false := by subst h; rfl

/-! ## Application -/

/-- `ApplySet`: needs a sample and a non-blank `to`. -/
def applySet (sampled : Bool) (to : Option String) : Option String := if sampled then to else none

theorem set_without_to (s : Bool) : applySet s none = none := by cases s <;> rfl

/-- `ApplyAnimate*` with `additive="sum"`: the base value is combined when an addition exists. -/
def additive {α : Type} (sum : Bool) (add : α → α → Option α) (base value : α) : α :=
  if sum then (add base value).getD value else value

theorem replace_ignores_base {α : Type} (add : α → α → Option α) (b v : α) : additive false add b v = v := rfl

theorem sum_adds {α : Type} (add : α → α → Option α) (b v r : α) (h : add b v = some r) : additive true add b v = r := by
  simp [additive, h]

/-- `ApplyAnimation` / `TryResolveAnimatedAttributeValue`: an unresolved target or unknown element
    kind has no effect. -/
def applies (targetResolved knownKind : Bool) : Bool := targetResolved && knownKind

theorem unresolved_target_skipped (k : Bool) : applies false k = false := rfl

/-- `ResolveAnimationIntervals`: no begin instances → no intervals; self-referencing timing uses
    the self-sync resolver, everything else the core resolver. -/
inductive Resolver | none | selfSync | core
  deriving DecidableEq, Repr

def chooseResolver (begins : List Nat) (selfTiming : Bool) : Resolver :=
  if begins.isEmpty then .none else if selfTiming then .selfSync else .core

theorem no_begins_no_intervals (s : Bool) : chooseResolver [] s = .none := rfl

theorem self_timing_uses_self_sync (b : Nat) (bs : List Nat) : chooseResolver (b :: bs) true = .selfSync := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part03.cs"
  [ ⟨``unresolved_target_skipped, .impl, s, f, "L16-L97", ["animate.TargetElement"],
      "Animations whose target does not resolve have no effect."⟩,
    ⟨``sum_adds, .impl, s, f, "L99-L125", ["animate.AdditionAttributes"],
      "additive=sum adds the animated value to the base value."⟩,
    ⟨``set_without_to, .impl, s, f, "L127-L141", ["animate.SetElement"],
      "set without to has no effect."⟩,
    ⟨``replace_ignores_base, .impl, s, f, "L143-L167", ["animate.AdditionAttributes"],
      "additive=replace ignores the base value."⟩,
    ⟨``frozen_sample_at_end, .impl, s, f, "L169-L215", ["animate.TimingAttributes#3"],
      "Frozen transform/motion animations sample at the active end."⟩,
    ⟨``set_not_applied_outside, .impl, s, f, "L217-L225", ["animate.SetElement"],
      "set applies only while active or frozen."⟩,
    ⟨``indefinite_always_active, .impl, s, f, "L260-L270", ["animate.TimingAttributes"],
      "An interval without an end stays active."⟩,
    ⟨``zero_length_active_at_begin, .impl, s, f, "L260-L270", ["animate.TimingAttributes"],
      "A zero-length interval is active only at its begin."⟩,
    ⟨``inactive_at_end, .impl, s, f, "L260-L270", ["animate.TimingAttributes"],
      "The active interval excludes its end."⟩,
    ⟨``remove_fill_after_end, .impl, s, f, "L272-L299", ["animate.TimingAttributes#3"],
      "fill=remove has no effect after the active end."⟩,
    ⟨``zero_duration_ignored, .impl, s, f, "L272-L299", ["animate.TimingAttributes#2"],
      "dur=0 is ignored."⟩,
    ⟨``nonpositive_repeat_count_ignored, .impl, s, f, "L272-L299", ["animate.TimingAttributes#3"],
      "repeatCount ≤ 0 is ignored."⟩,
    ⟨``sample_start, .impl, s, f, "L334-L362", ["animate.TimingAttributes"],
      "Sampling starts at progress 0 of iteration 0."⟩,
    ⟨``sample_end_of_first_iteration, .impl, s, f, "L334-L362", ["animate.TimingAttributes#3"],
      "An exact iteration boundary samples the end of the previous iteration."⟩,
    ⟨``sample_progress_bounded, .impl, s, f, "L334-L362", [],
      "Sampled progress stays within the simple duration."⟩,
    ⟨``sample_iteration_started, .impl, s, f, "L334-L362", [],
      "The sampled iteration has already started."⟩,
    ⟨``offset_spec_instance, .impl, s, f, "L389-L458", ["animate.TimingAttributes"],
      "An offset begin value is one instance at the offset."⟩,
    ⟨``unrecorded_event_no_instance, .impl, s, f, "L389-L458", ["animate.TimingAttributes#1"],
      "An event that has not happened yields no instance."⟩,
    ⟨``begin_events_per_interval, .impl, s, f, "L460-L502", ["animate.TimingAttributes#1"],
      "id.begin yields one instance per dependency interval."⟩,
    ⟨``indefinite_end_no_event, .impl, s, f, "L460-L502", ["animate.TimingAttributes#1"],
      "An indefinite dependency end yields no id.end instance."⟩,
    ⟨``repeat_event_inside, .impl, s, f, "L552-L576", ["animate.TimingAttributes#1"],
      "Repeat events lie strictly inside the active interval."⟩,
    ⟨``no_zeroth_repeat, .impl, s, f, "L504-L527", [],
      "There is no repeat event for iteration 0."⟩,
    ⟨``unbounded_repeat_events_capped, .perf, s, f, "L529-L550", [],
      "Unbounded repeat events are capped at 4096."⟩,
    ⟨``finite_repeat_events, .impl, s, f, "L529-L550", ["animate.TimingAttributes#1"],
      "A finite repeatCount yields count − 1 repeat events."⟩,
    ⟨``no_begins_no_intervals, .impl, s, f, "L578-L595", ["animate.TimingAttributes"],
      "Without begin instances no interval is resolved."⟩,
    ⟨``self_timing_uses_self_sync, .impl, s, f, "L578-L595", ["animate.TimingAttributes#1"],
      "Self-referencing timing is resolved by the self-sync resolver."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerApply

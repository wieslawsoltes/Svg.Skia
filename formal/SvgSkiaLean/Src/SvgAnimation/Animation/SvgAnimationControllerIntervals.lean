import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part04.cs — interval resolution

  SMIL 3 §5.4.5 interval life cycle as implemented: begin instances are visited in time order
  (stopping past the horizon); `restart="never"` keeps the first interval, `whenNotActive` ignores
  begins inside the current active interval, `always` truncates the current interval at the new begin.
  An interval's end is the first end instance strictly after its begin. Self-synchronised begins
  (`begin="id.end"` on the element itself) are added only strictly after the source begin, deduplicated,
  and capped at 4096 intervals, so the expansion terminates. Times are `Nat` ticks; `none` ends are
  indefinite.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerIntervals

structure Interval where
  begin : Nat
  stop : Option Nat
  deriving DecidableEq, Repr

inductive Restart | always | whenNotActive | never
  deriving DecidableEq, Repr

/-- `TruncateRestartedInterval`: an interval still active at `t` is cut at `t`. -/
def truncate (acc : List Interval) (t : Nat) : List Interval :=
  match acc.getLast? with
  | none => acc
  | some sel =>
    match sel.stop with
    | some e => if e ≤ t then acc else acc.dropLast ++ [{ sel with stop := some t }]
    | none => acc.dropLast ++ [{ sel with stop := some t }]

theorem truncate_ended_noop (acc : List Interval) (sel : Interval) (e t : Nat) (h : acc.getLast? = some sel)
    (hs : sel.stop = some e) (he : e ≤ t) : truncate acc t = acc := by
  simp [truncate, h, hs, he]

theorem truncate_keeps_length (acc : List Interval) (t : Nat) : (truncate acc t).length = acc.length := by
  unfold truncate
  cases h : acc.getLast? with
  | none => rfl
  | some sel =>
    have hne : acc ≠ [] := by intro hn; simp [hn] at h
    have : acc.length ≠ 0 := by simpa using hne
    rcases sel with ⟨bg, st⟩
    cases st with
    | none => simp; omega
    | some e => simp only; split <;> simp <;> omega

/-- One step of `ResolveAnimationIntervalsCore`; `resolveEnd b` fails (`none`) or gives the end. -/
def step (restart : Restart) (resolveEnd : Nat → Option (Option Nat)) (acc : List Interval) (b : Nat) : List Interval :=
  let add (acc' : List Interval) : List Interval :=
    match resolveEnd b with | some e => acc' ++ [⟨b, e⟩] | none => acc'
  match acc.getLast? with
  | none => add acc
  | some sel =>
    match restart with
    | .never => acc
    | .whenNotActive =>
      match sel.stop with
      | some e => if b < e then acc else add acc
      | none => acc
    | .always => add (truncate acc b)

def resolveIntervals (restart : Restart) (resolveEnd : Nat → Option (Option Nat)) (horizon : Option Nat) (begins : List Nat) : List Interval :=
  (begins.takeWhile fun b => match horizon with | some h => decide (b ≤ h) | none => true).foldl (step restart resolveEnd) []

theorem never_at_most_one_aux (r : Nat → Option (Option Nat)) (bs : List Nat) (acc : List Interval) (h : acc.length ≤ 1) :
    (bs.foldl (step .never r) acc).length ≤ 1 := by
  induction bs generalizing acc with
  | nil => simpa
  | cons b bs ih =>
    apply ih
    unfold step
    cases hl : acc.getLast? with
    | none =>
      have : acc = [] := by simpa using hl
      subst this; simp only; split <;> simp
    | some _ => simpa using h

/-- `restart="never"`: at most one interval. -/
theorem never_single_interval (r : Nat → Option (Option Nat)) (hz : Option Nat) (bs : List Nat) :
    (resolveIntervals .never r hz bs).length ≤ 1 :=
  never_at_most_one_aux r _ [] (by simp)

/-- `restart="whenNotActive"`: a begin inside the active interval changes nothing. -/
theorem when_not_active_ignores_inside (r : Nat → Option (Option Nat)) (acc : List Interval) (sel : Interval) (e b : Nat)
    (h : acc.getLast? = some sel) (hs : sel.stop = some e) (hb : b < e) : step .whenNotActive r acc b = acc := by
  simp [step, h, hs, hb]

/-- `restart="always"`: an unresolvable restart still cuts the running interval. -/
theorem always_truncates (acc : List Interval) (b : Nat) (r : Nat → Option (Option Nat)) (hr : r b = none)
    (hne : acc ≠ []) : step .always r acc b = truncate acc b := by
  have : acc.getLast? ≠ none := by simpa using hne
  cases h : acc.getLast? with
  | none => exact absurd h this
  | some _ => simp [step, h, hr]

/-- Begins after the horizon are never visited. -/
theorem horizon_cuts (r : Restart) (e : Nat → Option (Option Nat)) (hz : Nat) (bs : List Nat) (b : Nat) (h : hz < b) :
    resolveIntervals r e (some hz) (b :: bs) = [] := by
  simp [resolveIntervals, List.takeWhile, show ¬ b ≤ hz by omega]

/-! ## Ends -/

/-- `TryResolveIntervalEnd(Detailed)`: the first end instance strictly after the begin. -/
def explicitEnd (begin : Nat) (ends : List Nat) : Option Nat := ends.find? (fun e => begin < e)

theorem explicit_end_after_begin (b : Nat) (es : List Nat) (e : Nat) (h : explicitEnd b es = some e) : b < e := by
  have := List.find?_some h; simpa using this

theorem end_at_begin_ignored (b : Nat) : explicitEnd b [b] = none := by simp [explicitEnd]

/-- Without a simple duration only discrete-capable callers get an (indefinite) end. -/
def resolveEnd (hasDuration allowIndefinite : Bool) (active : Option Nat) : Option (Option Nat) :=
  if hasDuration then some active else if allowIndefinite then some active else none

theorem no_duration_requires_permission (a : Option Nat) : resolveEnd false false a = none := rfl

/-- `ComputeActiveEnd` / `ComputeIndefiniteActiveEnd`: `begin + total`, indefinite stays indefinite. -/
def activeEnd (begin : Nat) (total : Option Nat) : Option Nat := total.map (begin + ·)

theorem active_end_after_begin (b t e : Nat) (h : activeEnd b (some t) = some e) : b ≤ e := by
  simp [activeEnd] at h; omega

theorem indefinite_active_end (b : Nat) : activeEnd b none = none := rfl

/-! ## Self-synchronisation -/

/-- `AddSelfSyncBeginInstance` / `AddSelfEndInstance`: candidate `event + offset` must be strictly
    after the source begin, inside the horizon, and (for begins) new. -/
def selfSyncCandidate (eventTime offset sourceBegin : Nat) (horizon : Option Nat) (known : List Nat) : Option Nat :=
  if eventTime + offset ≤ sourceBegin ∨ horizon.any (fun h => decide (eventTime + offset > h)) ∨ eventTime + offset ∈ known
  then none else some (eventTime + offset)

theorem self_sync_strictly_later (ev off sb : Nat) (hz : Option Nat) (k : List Nat) (c : Nat)
    (h : selfSyncCandidate ev off sb hz k = some c) : sb < c ∧ c ∉ k := by
  unfold selfSyncCandidate at h
  split at h
  · simp at h
  · rename_i hc
    simp at h; subst h
    exact ⟨by omega, fun hm => hc (Or.inr (Or.inr hm))⟩

/-- The self-sync loop is bounded (perf/termination). -/
def maxSelfSyncIntervals : Nat := 4096

def selfSyncContinues (cursor pending intervals : Nat) : Bool := cursor < pending && intervals < maxSelfSyncIntervals

theorem self_sync_bounded (c p : Nat) : selfSyncContinues c p 4096 = false := by
  simp [selfSyncContinues, maxSelfSyncIntervals]

/-- `IsSelfEventTiming` / `HasSelfEventTiming` / `ContainsDynamicTiming`. -/
structure Spec where
  isEvent : Bool
  isAccessKey : Bool
  eventTarget : Option String
  offset : Nat

def isSelf (self : String) (s : Spec) : Bool := s.isEvent && s.eventTarget == some self

def hasSelf (self : String) (specs : List Spec) : Bool := specs.any (isSelf self)

def isDynamic (specs : List Spec) : Bool := specs.any fun s => s.isEvent || s.isAccessKey

theorem self_is_dynamic (self : String) (specs : List Spec) (h : hasSelf self specs = true) : isDynamic specs = true := by
  simp [hasSelf, isDynamic, isSelf] at *
  obtain ⟨s, hs, he, _⟩ := h
  exact ⟨s, hs, Or.inl he⟩

theorem offsets_not_self (self : String) (s : Spec) (h : s.isEvent = false) : isSelf self s = false := by
  simp [isSelf, h]

/-- `CreateEffectiveEndInstances`: without self end specs the end list is unchanged. -/
def effectiveEnds (hasSelfSpecs : Bool) (ends selfEnds : List Nat) : List Nat :=
  if hasSelfSpecs then ends ++ selfEnds else ends

theorem no_self_end_unchanged (e s : List Nat) : effectiveEnds false e s = e := rfl

/-- `CreateStaticTimingInstances`: one instance per offset spec, sorted by time. -/
def staticInstances (specs : List Spec) : List Nat := (specs.map (·.offset)).mergeSort

theorem static_instances_count (specs : List Spec) : (staticInstances specs).length = specs.length := by
  simp [staticInstances, List.length_mergeSort]

theorem static_instances_sorted (specs : List Spec) :
    (staticInstances specs).Pairwise (fun a b => decide (a ≤ b) = true) := by
  unfold staticInstances
  apply List.pairwise_mergeSort
  · intro a b c h1 h2; simp at *; omega
  · intro a b; simp; omega

/-! ## Current interval -/

/-- `TrySelectCurrentInterval` / `TryResolveCurrentIntervalDetailed`: the last interval that has
    begun; it applies when active, or (when not requiring activity) frozen. -/
def isActive (i : Interval) (t : Nat) : Bool := i.begin ≤ t && (match i.stop with | some e => decide (t < e) | none => true)

def selectCurrent (intervals : List Interval) (t : Nat) (requireActive freeze : Bool) : Option Interval :=
  match (intervals.takeWhile fun i => i.begin ≤ t).getLast? with
  | none => none
  | some i => if isActive i t || (!requireActive && freeze) then some i else none

theorem nothing_before_first_begin (i : Interval) (is : List Interval) (t : Nat) (h : t < i.begin) (r f : Bool) :
    selectCurrent (i :: is) t r f = none := by
  simp [selectCurrent, List.takeWhile, show ¬ i.begin ≤ t by omega]

theorem take_while_sat {α : Type} (p : α → Bool) (l : List α) (x : α) (h : x ∈ l.takeWhile p) : p x = true := by
  induction l with
  | nil => simp at h
  | cons y ys ih =>
    simp only [List.takeWhile] at h
    cases hy : p y with
    | false => simp [hy] at h
    | true =>
      simp [hy] at h
      rcases h with rfl | h
      · exact hy
      · exact ih h

theorem selected_has_begun (is : List Interval) (t : Nat) (r f : Bool) (i : Interval)
    (h : selectCurrent is t r f = some i) : i.begin ≤ t := by
  unfold selectCurrent at h
  cases hl : (is.takeWhile fun i => i.begin ≤ t).getLast? with
  | none => simp [hl] at h
  | some j =>
    simp only [hl] at h
    split at h
    · simp at h; subst h
      have hm := List.mem_of_getLast? hl
      simpa using take_while_sat _ _ _ hm
    · simp at h

theorem freeze_holds_after_end (i : Interval) (t e : Nat) (hb : i.begin ≤ t) (_hs : i.stop = some e) (_he : e ≤ t) :
    selectCurrent [i] t false true = some i := by
  simp [selectCurrent, List.takeWhile, hb]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part04.cs"
  [ ⟨``never_single_interval, .impl, s, f, "L16-L64", ["animate.TimingAttributes#2"],
      "restart=never resolves at most one interval."⟩,
    ⟨``when_not_active_ignores_inside, .impl, s, f, "L66-L138", ["animate.TimingAttributes#2"],
      "restart=whenNotActive ignores begins inside the active interval."⟩,
    ⟨``always_truncates, .impl, s, f, "L16-L64", ["animate.TimingAttributes#2"],
      "restart=always cuts the running interval at the new begin."⟩,
    ⟨``horizon_cuts, .perf, s, f, "L16-L64", [],
      "Begin instances after the horizon are not resolved."⟩,
    ⟨``truncate_ended_noop, .impl, s, f, "L140-L155", [],
      "An interval that already ended is not truncated."⟩,
    ⟨``truncate_keeps_length, .impl, s, f, "L140-L155", [],
      "Truncation replaces the last interval in place."⟩,
    ⟨``no_self_end_unchanged, .impl, s, f, "L157-L201", ["animate.TimingAttributes#1"],
      "Without self-referencing end specs the end list is unchanged."⟩,
    ⟨``self_sync_strictly_later, .impl, s, f, "L203-L219", ["animate.TimingAttributes#1"],
      "Self-synchronised instances are strictly after their source begin and new."⟩,
    ⟨``self_is_dynamic, .impl, s, f, "L221-L232", [],
      "Self event timing is dynamic timing."⟩,
    ⟨``offsets_not_self, .impl, s, f, "L234-L239", [],
      "Offset values are never self event timing."⟩,
    ⟨``self_sync_bounded, .perf, s, f, "L241-L301", [],
      "Self-synchronised interval expansion stops at 4096 intervals."⟩,
    ⟨``selected_has_begun, .impl, s, f, "L331-L365", ["animate.TimingAttributes"],
      "The current interval has begun."⟩,
    ⟨``nothing_before_first_begin, .impl, s, f, "L367-L429", ["animate.TimingAttributes"],
      "Nothing is active before the first begin."⟩,
    ⟨``freeze_holds_after_end, .impl, s, f, "L367-L429", ["animate.TimingAttributes#3"],
      "fill=freeze keeps the last interval after its end."⟩,
    ⟨``static_instances_count, .impl, s, f, "L444-L463", ["animate.TimingAttributes"],
      "Static timing yields one instance per offset."⟩,
    ⟨``static_instances_sorted, .impl, s, f, "L444-L463", ["animate.TimingAttributes"],
      "Static timing instances are sorted."⟩,
    ⟨``explicit_end_after_begin, .impl, s, f, "L465-L493", ["animate.TimingAttributes#1"],
      "An interval ends at the first end instance after its begin."⟩,
    ⟨``end_at_begin_ignored, .impl, s, f, "L495-L534", ["animate.TimingAttributes#1"],
      "An end instance equal to the begin is ignored."⟩,
    ⟨``no_duration_requires_permission, .impl, s, f, "L495-L534", [],
      "Without a simple duration only indefinite-capable callers resolve an end."⟩,
    ⟨``active_end_after_begin, .impl, s, f, "L536-L542", ["animate.TimingAttributes"],
      "The active end is not before the begin."⟩,
    ⟨``indefinite_active_end, .impl, s, f, "L544-L550", [],
      "An indefinite total duration has no active end."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerIntervals

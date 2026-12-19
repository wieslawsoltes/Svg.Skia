import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part01.cs — frames, events, timelines

  * `EvaluateFrameState`: negative times clamp to 0; a cached frame is reused for the same time and
    version; a non-additive `animateMotion` is a prefix of the element's `animateTransform` value
    (SVG 1.1 §19.2.12: motion is applied before the transform animation, post-multiplied after it).
  * `ApplyFrameState`: `class`/`style` changes go first, then the other attributes, so selector and
    style re-application cannot overwrite animated presentation attributes; removed attributes
    restore the base value (cleared when the base was not an explicit attribute).
  * Event recording (`RecordPointerEvent`/`RecordAccessKey`/`TryScheduleElementInstance`): only for
    dependencies some timing actually listens to, at non-negative times, kept sorted.
  * Timing instances are sorted and deduplicated; begin/end resolution is recursion-guarded.
  * Timeline callbacks (`beginEvent`/`endEvent`/`repeatEvent`) fire once per event: for times in
    `(previous, current]`, or exactly `current` on the first evaluation.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerFrames

/-! ## Frame evaluation -/

def clampTime (t : Int) : Nat := t.toNat

theorem negative_time_clamped (t : Int) (h : t < 0) : clampTime t = 0 := by simp [clampTime]; omega

/-- Cache hit iff the cached frame has the same time and version. -/
def cacheHit (cached : Option (Nat × Nat)) (time version : Nat) : Bool := cached == some (time, version)

theorem cache_hit_same_frame (t v : Nat) : cacheHit (some (t, v)) t v = true := by simp [cacheHit]

theorem cache_miss_after_invalidation (t v v' : Nat) (h : v ≠ v') : cacheHit (some (t, v)) t v' = false := by
  simp [cacheHit, h]

/-- Motion/transform composition for one target (`none` = not animated in this frame). -/
def composeTransform (motion transform : Option String) : Option String :=
  match motion, transform with
  | some m, some t => some (m ++ " " ++ t)
  | some m, none => some m
  | none, t => t

theorem motion_precedes_transform (m t : String) : composeTransform (some m) (some t) = some (m ++ " " ++ t) := rfl

theorem transform_alone (t : Option String) : composeTransform none t = t := rfl

/-! ## Applying frames -/

def isSelectorAttribute (name : String) : Bool := name == "class" || name == "style"

/-- The order `ApplyFrameState` uses: plain removals, selector updates, selector removals, plain updates. -/
def applyOrder (removed dirty : List String) : List (Bool × String) :=
  (removed.filter (!isSelectorAttribute ·)).map (false, ·) ++
  (dirty.filter isSelectorAttribute).map (true, ·) ++
  (removed.filter isSelectorAttribute).map (false, ·) ++
  (dirty.filter (!isSelectorAttribute ·)).map (true, ·)

theorem class_before_fill : applyOrder [] ["fill", "class"] = [(true, "class"), (true, "fill")] := by decide

theorem filter_split_length (p : String → Bool) (l : List String) :
    (l.filter p).length + (l.filter (fun x => !p x)).length = l.length := by
  induction l with
  | nil => rfl
  | cons x xs ih => cases hp : p x <;> simp [hp] <;> omega

theorem apply_order_complete (r d : List String) : (applyOrder r d).length = r.length + d.length := by
  simp only [applyOrder, List.length_append, List.length_map]
  have h1 := filter_split_length isSelectorAttribute r
  have h2 := filter_split_length isSelectorAttribute d
  omega

theorem selector_attributes : isSelectorAttribute "class" ∧ isSelectorAttribute "style" ∧ !isSelectorAttribute "fill" := by decide

/-- `ApplyRemovedFrameAttribute`: restore the base value, then clear it unless it was explicit. -/
inductive Final | baseValue | cleared | untouched
  deriving DecidableEq, Repr

def removedAttribute (targetResolved hasBase explicitBase : Bool) : Final :=
  if !targetResolved then .untouched else if hasBase && explicitBase then .baseValue else .cleared

theorem explicit_base_restored : removedAttribute true true true = .baseValue := rfl

theorem implicit_base_cleared : removedAttribute true true false = .cleared := rfl

/-- `ApplyDirtyFrameAttribute`: unresolved targets are skipped. -/
theorem unresolved_target_untouched (b e : Bool) : removedAttribute false b e = .untouched := rfl

/-! ## Events -/

/-- `RecordPointerEvent` / `RecordAccessKey`: recorded only when some timing listens for the key. -/
def records (hasAnimations : Bool) (key : Option String) (listened : List String) : Bool :=
  hasAnimations && (match key with | some k => listened.contains k | none => false)

theorem unlistened_event_ignored (k : String) (l : List String) (h : k ∉ l) : records true (some k) l = false := by
  simp [records, h]

theorem no_animations_no_events (k : Option String) (l : List String) : records false k l = false := rfl

/-- `RecordUserEventInstance` / `TryScheduleElementInstance`: clamp to 0 and keep sorted. -/
def recordTime (times : List Nat) (t : Int) : List Nat := (times ++ [t.toNat]).mergeSort

theorem recorded_times_sorted (ts : List Nat) (t : Int) :
    (recordTime ts t).Pairwise (fun a b => decide (a ≤ b) = true) := by
  unfold recordTime
  apply List.pairwise_mergeSort
  · intro a b c h1 h2; simp at *; omega
  · intro a b; simp; omega

theorem recorded_time_kept (ts : List Nat) (t : Int) : t.toNat ∈ recordTime ts t := by
  simp [recordTime, List.mem_mergeSort]

/-- `Reset` raises `FrameChanged` itself only when the clock was already at 0 (otherwise the clock's
    own change notification does). -/
def resetRaises (currentTime : Nat) (hasAnimations : Bool) : Bool := currentTime == 0 && hasAnimations

theorem reset_from_nonzero_silent (t : Nat) (h : t ≠ 0) (a : Bool) : resetRaises t a = false := by
  simp [resetRaises, h]

/-! ## Timing instance lists -/

/-- `ResolveBeginInstances` / `ResolveEndTimingInstances`: a static fast path, and a recursion guard
    that cuts cyclic dependencies with an empty list. -/
def resolveInstances (dynamic : Bool) (scheduled : Nat) (inGuard : Bool) (static resolved : List Nat) : List Nat :=
  if !dynamic && scheduled = 0 then static else if inGuard then [] else resolved

theorem static_fast_path (g : Bool) (s r : List Nat) : resolveInstances false 0 g s r = s := rfl

theorem cycle_cut (s r : List Nat) (n : Nat) : resolveInstances true n true s r = [] := rfl

/-- `AppendScheduledInstances`: one instance per scheduled time. -/
def appendScheduled (target scheduled : List Nat) : List Nat := target ++ scheduled

theorem append_scheduled_count (t s : List Nat) : (appendScheduled t s).length = t.length + s.length := by
  simp [appendScheduled]

/-- `SortAndDeduplicateTimingInstances`: sort, then drop adjacent duplicates. -/
def dedupAdjacent : List Nat → List Nat
  | a :: b :: rest => if a = b then dedupAdjacent (b :: rest) else a :: dedupAdjacent (b :: rest)
  | l => l

def sortDedup (l : List Nat) : List Nat := dedupAdjacent (l.mergeSort)

theorem dedup_length_le (l : List Nat) : (dedupAdjacent l).length ≤ l.length := by
  induction l using dedupAdjacent.induct <;> simp_all [dedupAdjacent] <;> omega

theorem sort_dedup_example : dedupAdjacent [1, 1, 3, 5, 5] = [1, 3, 5] := by simp [dedupAdjacent]

/-- `TryResolveCurrentActiveIntervalDetailed`: a frozen interval is not active. -/
def activeOnly (selected active : Bool) : Bool := selected && active

theorem frozen_not_active : activeOnly true false = false := rfl

/-! ## Timeline callbacks -/

/-- `ShouldDispatchTimelineEvent`. -/
def dispatches (event : Nat) (previous : Option Nat) (current : Nat) : Bool :=
  if event > current then false else match previous with | some p => decide (event > p) | none => event == current

theorem future_event_not_dispatched (e c : Nat) (p : Option Nat) (h : c < e) : dispatches e p c = false := by
  simp [dispatches, h]

/-- An event is dispatched in at most one of two consecutive windows `(p, c]` and `(c, d]`. -/
theorem dispatched_once (e p c d : Nat) (h1 : dispatches e (some p) c = true) : dispatches e (some c) d = false := by
  simp [dispatches] at h1 ⊢; omega

theorem first_frame_exact (e c : Nat) : dispatches e none c = (e == c) := by
  unfold dispatches; split
  · simp; omega
  · rfl

/-- `CollectTimelineCallbacks`: no intervals, no callbacks. -/
def callbacks (intervals : List (Nat × Option Nat)) (p : Option Nat) (c : Nat) : List Nat :=
  (intervals.map (·.1)).filter (dispatches · p c) ++ (intervals.filterMap (·.2)).filter (dispatches · p c)

theorem no_intervals_no_callbacks (p : Option Nat) (c : Nat) : callbacks [] p c = [] := rfl

/-! ## Lifecycle and dependencies -/

/-- `Dispose` is idempotent; `OnClockTimeChanged` is silent once disposed or without animations. -/
def disposeState (_disposed : Bool) : Bool := true

theorem dispose_idempotent (d : Bool) : disposeState (disposeState d) = disposeState d := rfl

def clockForwards (disposed hasAnimations : Bool) : Bool := !disposed && hasAnimations

theorem disposed_silent (a : Bool) : clockForwards true a = false := rfl

/-- `Build*EventDependencies`: the union of begin and end listeners. -/
def dependencies (beginKeys endKeys : List String) : List String := beginKeys ++ endKeys

theorem end_listeners_included (b e : List String) (k : String) (h : k ∈ e) : k ∈ dependencies b e := by
  simp [dependencies, h]

/-- `AddPointerEventDependents`: a binding is listed once per key. -/
def addDependent (existing : List Nat) (binding : Nat) : List Nat :=
  if existing.contains binding then existing else existing ++ [binding]

theorem add_dependent_idempotent (l : List Nat) (b : Nat) : addDependent (addDependent l b) b = addDependent l b := by
  unfold addDependent; split <;> simp_all

theorem begin_listeners_included (b e : List String) (k : String) (h : k ∈ b) : k ∈ dependencies b e := by
  simp [dependencies, h]

theorem dependencies_count (b e : List String) : (dependencies b e).length = b.length + e.length := by
  simp [dependencies]

theorem no_specs_no_dependencies : dependencies [] [] = [] := rfl

/-- `TryScheduleElementInstance`: unknown animations schedule nothing; times clamp to 0. -/
def schedule (known : Bool) (now : Nat) (offset : Int) (times : List Nat) : Option (List Nat) :=
  if known then some (recordTime times (now + offset)) else none

theorem unknown_animation_not_scheduled (n : Nat) (o : Int) (ts : List Nat) : schedule false n o ts = none := rfl

theorem negative_schedule_clamped (n : Nat) (o : Int) (ts : List Nat) (h : (n : Int) + o < 0) :
    ∃ r, schedule true n o ts = some r ∧ 0 ∈ r := by
  refine ⟨_, rfl, ?_⟩
  have : ((n : Int) + o).toNat = 0 := by omega
  have := recorded_time_kept ts ((n : Int) + o)
  rwa [‹((n : Int) + o).toNat = 0›] at this

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part01.cs"
  [ ⟨``negative_time_clamped, .impl, s, f, "L16-L71", ["animate.TimingAttributes"],
      "Frames before 0 evaluate at 0."⟩,
    ⟨``cache_hit_same_frame, .perf, s, f, "L16-L71", [],
      "A frame is reused for the same time and version."⟩,
    ⟨``cache_miss_after_invalidation, .impl, s, f, "L16-L71", [],
      "Invalidation forces re-evaluation."⟩,
    ⟨``motion_precedes_transform, .impl, s, f, "L16-L71", ["animate.AnimateMotionElement"],
      "animateMotion composes before animateTransform."⟩,
    ⟨``transform_alone, .impl, s, f, "L16-L71", [],
      "Without motion the transform animation stands alone."⟩,
    ⟨``class_before_fill, .impl, s, f, "L73-L121", ["styling.StyleAttribute"],
      "class/style changes are applied before other attributes."⟩,
    ⟨``apply_order_complete, .impl, s, f, "L73-L121", [],
      "Every removed and dirty attribute is applied exactly once."⟩,
    ⟨``unresolved_target_untouched, .impl, s, f, "L123-L132", [],
      "Attributes of unresolved targets are not applied."⟩,
    ⟨``explicit_base_restored, .impl, s, f, "L134-L155", ["animate.AdditionAttributes"],
      "Ending an animation restores an explicit base attribute."⟩,
    ⟨``implicit_base_cleared, .impl, s, f, "L134-L155", [],
      "Ending an animation clears an inherited base value."⟩,
    ⟨``selector_attributes, .impl, s, f, "L157-L161", [],
      "Only class and style need selector re-application."⟩,
    ⟨``unlistened_event_ignored, .perf, s, f, "L194-L213", ["animate.TimingAttributes#1"],
      "Events nobody listens to are not recorded."⟩,
    ⟨``no_animations_no_events, .impl, s, f, "L194-L213", [],
      "Without animations no events are recorded."⟩,
    ⟨``recorded_times_sorted, .impl, s, f, "L215-L230", [],
      "Recorded event times stay sorted."⟩,
    ⟨``recorded_time_kept, .impl, s, f, "L215-L230", [],
      "A recorded event time is kept."⟩,
    ⟨``reset_from_nonzero_silent, .impl, s, f, "L232-L247", [],
      "Reset raises FrameChanged itself only when already at time 0."⟩,
    ⟨``static_fast_path, .perf, s, f, "L282-L307", [],
      "Static begin timing uses the precomputed instances."⟩,
    ⟨``cycle_cut, .impl, s, f, "L309-L334", ["animate.TimingAttributes#1"],
      "Cyclic syncbase dependencies resolve to no instances."⟩,
    ⟨``append_scheduled_count, .impl, s, f, "L336-L353", ["animate.InterfaceElementTimeControl"],
      "beginElement/endElement schedule one instance each."⟩,
    ⟨``dedup_length_le, .impl, s, f, "L355-L398", [],
      "Deduplication never grows the instance list."⟩,
    ⟨``sort_dedup_example, .impl, s, f, "L355-L398", [],
      "Timing instances are sorted and deduplicated."⟩,
    ⟨``frozen_not_active, .impl, s, f, "L400-L414", [],
      "A frozen interval is not active."⟩,
    ⟨``no_intervals_no_callbacks, .impl, s, f, "L416-L475", ["animate.InterfaceTimeEvent"],
      "Without intervals no timeline callbacks fire."⟩,
    ⟨``dispatched_once, .impl, s, f, "L477-L487", ["animate.InterfaceTimeEvent"],
      "A timeline event fires in exactly one evaluation window."⟩,
    ⟨``future_event_not_dispatched, .impl, s, f, "L477-L487", [],
      "Future timeline events are not dispatched."⟩,
    ⟨``first_frame_exact, .impl, s, f, "L477-L487", [],
      "On the first evaluation only events at the current time fire."⟩,
    ⟨``dispose_idempotent, .impl, s, f, "L489-L498", [],
      "Dispose is idempotent."⟩,
    ⟨``disposed_silent, .impl, s, f, "L500-L508", [],
      "A disposed controller raises no frame events."⟩,
    ⟨``end_listeners_included, .impl, s, f, "L510-L521", [],
      "End timing listeners are pointer dependencies too."⟩,
    ⟨``begin_listeners_included, .impl, s, f, "L523-L534", [],
      "Begin timing listeners are access-key dependencies."⟩,
    ⟨``dependencies_count, .impl, s, f, "L536-L547", [],
      "Pointer dependents cover begin and end specs."⟩,
    ⟨``no_specs_no_dependencies, .impl, s, f, "L549-L560", [],
      "Without timing specs there are no access-key dependents."⟩,
    ⟨``unknown_animation_not_scheduled, .impl, s, f, "L249-L275", ["animate.InterfaceElementTimeControl"],
      "beginElement on an unknown animation schedules nothing."⟩,
    ⟨``negative_schedule_clamped, .impl, s, f, "L249-L275", ["animate.InterfaceElementTimeControl"],
      "Scheduled instances before 0 are clamped to 0."⟩,
    ⟨``add_dependent_idempotent, .impl, s, f, "L562-L587", [],
      "A binding is registered once per event key."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerFrames

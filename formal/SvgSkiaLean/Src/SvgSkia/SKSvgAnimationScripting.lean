import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.Model.Part03.cs — animation wiring and JavaScript event dispatch

  * Animation controller replacement unsubscribes and disposes the old controller; frame events from
    a stale controller are ignored.
  * Pointer events reach animations (`begin="id.click"`, SVG 1.1 §19.2.8) for the target and, for
    `use` hits, for the instance elements between the hit and the `use` (SVG 1.1 §5.6: events on
    instances are also dispatched to the corresponding elements), each element once.
  * Timeline mutations during timeline-callback dispatch are deferred.
  * JavaScript (§18): disabled scripting creates no runtime; a missing factory is a configuration
    error; dispatch on a `use` instance runs the corresponding element's handlers first and the
    `use` element's unless bubbling was cancelled; results combine with logical OR; any DOM mutation
    re-renders. Callback-relative `beginElement` offsets are translated to the clock's time.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgAnimationScripting

/-! ## Controller lifecycle -/

def renderAnimated (document : Option Nat) (compiled : Bool) : Bool := document.isSome && compiled

theorem no_document_no_render (c : Bool) : renderAnimated none c = false := rfl

/-- `ReplaceAnimationController`: (old controller disposed, new controller subscribed). -/
def replace (old new : Option Nat) : Bool × Bool := (old.isSome, new.isSome)

theorem replace_disposes_old (o : Nat) (n : Option Nat) : (replace (some o) n).1 = true := rfl

theorem clearing_subscribes_nothing (o : Option Nat) : (replace o none).2 = false := rfl

/-- `OnAnimationFrameChanged`: only the current controller's frames render. -/
def frameRenders (senderIsCurrent hasDocument : Bool) : Bool := senderIsCurrent && hasDocument

theorem stale_controller_ignored (d : Bool) : frameRenders false d = false := rfl

/-! ## Pointer events to animations -/

/-- `EnumerateUseInstanceAnimationEventElements`: walking up from the hit node while nodes still
    belong to the `use` instance, stopping at the `use` itself. -/
def instanceChain (isUse hitTargetsUse : Bool) (chain : List (Bool × Bool × Nat)) : List Nat :=
  if !isUse || !hitTargetsUse then []
  else
    let rec go : List (Bool × Bool × Nat) → List Nat
      | [] => []
      | (isUseNode, sameTarget, e) :: rest => if isUseNode || !sameTarget then [] else e :: go rest
    go chain

theorem non_use_no_instances (h : Bool) (c : List (Bool × Bool × Nat)) : instanceChain false h c = [] := rfl

theorem instance_chain_stops_at_use (e : Nat) (rest : List (Bool × Bool × Nat)) :
    instanceChain true true ((false, true, e) :: (true, true, 0) :: rest) = [e] := rfl

/-- `EnumerateAnimationEventElements`: instance elements, then the target. -/
def eventElements (target : Option Nat) (instances : List Nat) : List Nat :=
  match target with | some t => instances ++ [t] | none => []

theorem target_receives_event (t : Nat) (is : List Nat) : t ∈ eventElements (some t) is := by simp [eventElements]

theorem no_target_no_events (is : List Nat) : eventElements none is = [] := rfl

/-- `RecordAnimationPointerEvent`: each element at most once; nothing without a controller. -/
def recordOnce : List Nat → List Nat → List Nat
  | [], _ => []
  | e :: es, seen => if e ∈ seen then recordOnce es seen else e :: recordOnce es (e :: seen)

theorem duplicate_element_recorded_once : recordOnce [3, 1, 3] [] = [3, 1] := by decide

def records (hasController : Bool) (anyRecorded : Bool) : Bool := hasController && anyRecorded

theorem no_controller_no_record (r : Bool) : records false r = false := rfl

/-- `NotifyAnimationTimelineMutation`: deferred while callbacks are being dispatched. -/
inductive Notify | ignored | deferred | refreshed
  deriving DecidableEq, Repr

def notify (hasController dispatching : Bool) : Notify :=
  if !hasController then .ignored else if dispatching then .deferred else .refreshed

theorem mutation_during_dispatch_deferred : notify true true = .deferred := rfl
theorem mutation_without_controller (d : Bool) : notify false d = .ignored := rfl

/-! ## JavaScript -/

inductive Init | disabled | missingFactory | created
  deriving DecidableEq, Repr

/-- `InitializeJavaScriptRuntime`. -/
def initRuntime (enabled hasFactory : Bool) : Init :=
  if !enabled then .disabled else if !hasFactory then .missingFactory else .created

theorem scripting_off_no_runtime (f : Bool) : initRuntime false f = .disabled := rfl
theorem missing_factory_error : initRuntime true false = .missingFactory := rfl

structure Result where
  executed : Bool
  mutated : Bool
  cancelBubble : Bool
  defaultPrevented : Bool
  deriving DecidableEq, Repr

/-- `CombineJavaScriptEventResults`. -/
def combine (a b : Result) : Result :=
  if !a.executed then b else if !b.executed then a
  else ⟨true, a.mutated || b.mutated, a.cancelBubble || b.cancelBubble, a.defaultPrevented || b.defaultPrevented⟩

theorem combine_prevent_default (a b : Result) (ha : a.executed = true) (hb : b.executed = true) (h : a.defaultPrevented = true) :
    (combine a b).defaultPrevented = true := by simp [combine, ha, hb, h]

/-- `ExecuteJavaScriptEventHandlerAndListeners` on a `use` instance hit. -/
def executeOnInstance (corresponding useResult : Result) : Result :=
  if corresponding.cancelBubble then corresponding else combine corresponding useResult

theorem cancelled_bubble_skips_use (c u : Result) (h : c.cancelBubble = true) : executeOnInstance c u = c := by
  simp [executeOnInstance, h]

/-- `DispatchJavaScriptEvent`: no runtime → not executed; a DOM mutation forces a re-render. -/
def dispatchRerenders (hasRuntime : Bool) (versionBefore versionAfter : Nat) : Bool :=
  hasRuntime && versionBefore != versionAfter

theorem unmutated_no_rerender (v : Nat) : dispatchRerenders true v v = false := by simp [dispatchRerenders]
theorem no_runtime_no_rerender (a b : Nat) : dispatchRerenders false a b = false := rfl

/-- `TryResolveJavaScriptUseInstanceTarget`: an instance target needs a `use` hit whose element is
    inside the instance tree. -/
def instanceTarget (isUse hitTargetsUse hitIsInstanceElement instanceFound : Bool) : Bool :=
  isUse && hitTargetsUse && hitIsInstanceElement && instanceFound

theorem plain_target_not_instance (a b c : Bool) : instanceTarget false a b c = false := rfl

/-- `NormalizeSourceDocumentElement` / `NormalizeAnimationEventElement`: elements of other
    documents (animated clones) map back to the source element at the same address. -/
def normalize (inSource : Bool) (resolved : Option Nat) (e : Nat) : Nat := if inSource then e else resolved.getD e

theorem source_element_unchanged (r : Option Nat) (e : Nat) : normalize true r e = e := rfl
theorem clone_maps_to_source (r e : Nat) : normalize false (some r) e = r := rfl

def normalizeOpt (inSource : Bool) (resolved : Option Nat) : Option Nat → Option Nat
  | some e => some (normalize inSource resolved e)
  | none => none

theorem null_event_element : normalizeOpt true none none = none := rfl

/-- `ToJavaScriptMouseButton`. -/
inductive Button | left | middle | right | x1 | x2 | none
  deriving DecidableEq, Repr

def jsButton : Button → Nat | .left => 0 | .middle => 1 | .right => 2 | .x1 => 3 | .x2 => 4 | .none => 5

theorem mouse_buttons_distinct (a b : Button) (h : jsButton a = jsButton b) : a = b := by
  cases a <;> cases b <;> simp_all [jsButton]

/-! ## Animation host adapter -/

/-- `CurrentTime`: the timeline-callback time while dispatching, else the clock. -/
def currentTime (callbackTime : Option Int) (clock : Int) : Int := callbackTime.getD clock

theorem callback_time_wins (c k : Int) : currentTime (some c) k = c := rfl

/-- `TranslateOffset`: offsets relative to the callback time become clock-relative. -/
def translate (callbackTime : Option Int) (clock offset : Int) : Int :=
  match callbackTime with | some c => c - clock + offset | none => offset

theorem translate_lands_on_callback_time (c k o : Int) : k + translate (some c) k o = c + o := by
  simp [translate]; omega

theorem translate_without_callback (k o : Int) : translate none k o = o := rfl

/-- `BeginElement` / `EndElement` notify the timeline only when scheduled. -/
def adapterNotifies (scheduled : Bool) : Bool := scheduled

theorem unscheduled_no_notify : adapterNotifies false = false := rfl

theorem scheduled_end_notifies : adapterNotifies true = true := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg"
  let f := "src/Svg.Skia/SKSvg.Model.Part03.cs"
  [ ⟨``no_document_no_render, .impl, s, f, "L17-L44", [], "Without a document there is no animated render."⟩,
    ⟨``replace_disposes_old, .memory, s, f, "L46-L64", [], "Replacing the controller disposes the old one."⟩,
    ⟨``clearing_subscribes_nothing, .memory, s, f, "L46-L64", [], "Clearing the controller leaves no subscription."⟩,
    ⟨``stale_controller_ignored, .impl, s, f, "L66-L74", [], "Frames from a replaced controller are ignored."⟩,
    ⟨``no_controller_no_record, .impl, s, f, "L91-L116", [], "Without animations pointer events are not recorded."⟩,
    ⟨``duplicate_element_recorded_once, .impl, s, f, "L91-L116", ["animate.TimingAttributes#1"], "Each element records a pointer event once."⟩,
    ⟨``target_receives_event, .impl, s, f, "L124-L135", ["animate.TimingAttributes#1"], "The event target always receives the event."⟩,
    ⟨``no_target_no_events, .impl, s, f, "L124-L135", [], "Without a target no element receives the event."⟩,
    ⟨``non_use_no_instances, .impl, s, f, "L137-L163", ["struct.UseElement"], "Only use hits have instance elements."⟩,
    ⟨``instance_chain_stops_at_use, .impl, s, f, "L137-L163", ["struct.UseElement"], "Instance elements stop at the use element."⟩,
    ⟨``mutation_during_dispatch_deferred, .impl, s, f, "L180-L194", [], "Timeline mutations during callbacks are deferred."⟩,
    ⟨``mutation_without_controller, .impl, s, f, "L180-L194", [], "Without a controller mutations are ignored."⟩,
    ⟨``scripting_off_no_runtime, .impl, s, f, "L207-L242", ["script.Chapter"], "Disabled scripting creates no runtime."⟩,
    ⟨``missing_factory_error, .impl, s, f, "L207-L242", [], "Enabled scripting without a runtime factory is an error."⟩,
    ⟨``unmutated_no_rerender, .perf, s, f, "L263-L321", [], "Handlers that do not mutate the DOM cause no re-render."⟩,
    ⟨``no_runtime_no_rerender, .impl, s, f, "L263-L321", [], "Without a runtime events are not executed."⟩,
    ⟨``cancelled_bubble_skips_use, .impl, s, f, "L323-L362", ["struct.UseElement"], "Cancelled bubbling stops at the instance element."⟩,
    ⟨``combine_prevent_default, .impl, s, f, "L323-L362", [], "preventDefault from either handler is kept."⟩,
    ⟨``plain_target_not_instance, .impl, s, f, "L385-L419", [], "Non-use targets are not instance targets."⟩,
    ⟨``null_event_element, .impl, s, f, "L426-L429", [], "A null event element stays null."⟩,
    ⟨``source_element_unchanged, .impl, s, f, "L431-L441", [], "Source document elements are kept."⟩,
    ⟨``clone_maps_to_source, .impl, s, f, "L431-L441", [], "Clone elements map back to the source document."⟩,
    ⟨``mouse_buttons_distinct, .impl, s, f, "L467-L478", [], "Mouse buttons map one-to-one."⟩,
    ⟨``callback_time_wins, .impl, s, f, "L491-L491", [], "Inside timeline callbacks the callback time is current."⟩,
    ⟨``unscheduled_no_notify, .impl, s, f, "L498-L507", [], "Unscheduled beginElement does not notify."⟩,
    ⟨``scheduled_end_notifies, .impl, s, f, "L509-L518", [], "endElement notifies only when scheduled."⟩,
    ⟨``translate_lands_on_callback_time, .impl, s, f, "L530-L538", [], "Callback-relative offsets land at the callback time."⟩,
    ⟨``translate_without_callback, .impl, s, f, "L530-L538", [], "Outside callbacks offsets are unchanged."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgAnimationScripting

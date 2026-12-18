import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.Model.Part05.cs — selection refresh, timeline callbacks and animation frames

  * Selection refresh re-renders the current animation frame when animated, else the retained scene.
  * Timeline callbacks (`onbegin`/`onend`/`onrepeat`, SVG 1.1 §19.4) run only with a scripting
    runtime; the frame is re-evaluated when a handler mutated the DOM or changed the timeline, and a
    DOM mutation forces a full re-render.
  * Frame rendering: an equivalent frame is skipped (unless a callback forced it); frames closer than
    the minimum render interval are deferred as pending (unless bypassed); rendering falls back from
    animation layers to the retained scene to a fresh compile of the animated document.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgAnimationFrames

inductive Refresh | animationFrame | retainedScene | nothing
  deriving DecidableEq, Repr

/-- `RefreshTextSelectionRendering`. -/
def refresh (animated hasScene : Bool) : Refresh :=
  if animated then .animationFrame else if hasScene then .retainedScene else .nothing

theorem animated_selection_refreshes_frame (h : Bool) : refresh true h = .animationFrame := rfl
theorem static_selection_refreshes_scene : refresh false true = .retainedScene := rfl

/-! ## Timeline callbacks -/

/-- `DispatchAnimationTimelineCallbacks` outcome: (re-evaluate frame, force render). -/
def dispatch (hasDocument hasController hasRuntime : Bool) (callbacks : Nat) (mutated timelineChanged : Bool) : Bool × Bool :=
  if !hasDocument || !hasController || !hasRuntime || callbacks = 0 then (false, false)
  else (mutated || timelineChanged, mutated)

theorem no_runtime_no_callbacks (d c : Bool) (n : Nat) (m t : Bool) : dispatch d c false n m t = (false, false) := by
  cases d <;> cases c <;> rfl

theorem no_callbacks_nothing (m t : Bool) : dispatch true true true 0 m t = (false, false) := rfl

theorem dom_mutation_forces_render (n : Nat) (h : 0 < n) (t : Bool) : dispatch true true true n true t = (true, true) := by
  simp [dispatch]; omega

theorem timeline_change_reevaluates_only (n : Nat) (h : 0 < n) : dispatch true true true n false true = (true, false) := by
  simp [dispatch]; omega

/-- Callbacks run only for addresses that still resolve to animation elements. -/
def runnable (resolved : List (Option Nat)) : List Nat := resolved.filterMap id

theorem removed_animation_skipped (rest : List (Option Nat)) : runnable (none :: rest) = runnable rest := rfl

/-! ## Frames -/

/-- `RenderAnimationFrame(time, …)`: nothing without a document and a controller. -/
def renderAt (hasDocument hasController : Bool) (render : Bool) : Bool := hasDocument && hasController && render

theorem no_controller_no_frame (d r : Bool) : renderAt d false r = false := by cases d <;> rfl

inductive Frame | skipped | deferred | rendered | failed
  deriving DecidableEq, Repr

/-- `RenderAnimationFrame(frameState, …)` decision. -/
def frame (forced equivalent bypass : Bool) (interval sinceLast : Nat) (hasLast : Bool) (layers retained recompiled : Bool) : Frame :=
  if !forced && equivalent then .skipped
  else if !bypass && interval > 0 && hasLast && sinceLast < interval then .deferred
  else if layers || retained || recompiled then .rendered
  else .failed

theorem equivalent_frame_skipped (b : Bool) (i s : Nat) (h l r c : Bool) : frame false true b i s h l r c = .skipped := rfl

theorem forced_frame_not_skipped (i s : Nat) (h : Bool) : frame true true true i s h true false false = .rendered := rfl

theorem throttled_frame_deferred (s : Nat) (l r c : Bool) (h : s < 16) : frame false false false 16 s true l r c = .deferred := by
  simp [frame, h]

theorem bypass_ignores_throttle (s : Nat) : frame false false true 16 s true false true false = .rendered := rfl

theorem fallback_chain_order (r c : Bool) : frame false false true 0 0 false true r c = .rendered := rfl

theorem all_renderers_failed : frame false false true 0 0 false false false false = .failed := rfl

/-- After a rendered frame the pending frame is cleared and the time recorded (monotone bookkeeping). -/
def afterRender (time : Nat) (_pending : Option Nat) : Option Nat × Nat := (none, time)

theorem rendered_clears_pending (t : Nat) (p : Option Nat) : (afterRender t p).1 = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg"
  let f := "src/Svg.Skia/SKSvg.Model.Part05.cs"
  [ ⟨``animated_selection_refreshes_frame, .impl, s, f, "L88-L100", [], "Animated documents refresh the selection through the frame."⟩,
    ⟨``static_selection_refreshes_scene, .impl, s, f, "L88-L100", [], "Static documents refresh the retained scene."⟩,
    ⟨``no_runtime_no_callbacks, .impl, s, f, "L102-L175", ["animate.InterfaceTimeEvent"], "Timeline callbacks need a scripting runtime."⟩,
    ⟨``no_callbacks_nothing, .perf, s, f, "L102-L175", [], "Without callbacks nothing is re-evaluated."⟩,
    ⟨``dom_mutation_forces_render, .impl, s, f, "L102-L175", [], "DOM mutations in callbacks force a render."⟩,
    ⟨``timeline_change_reevaluates_only, .impl, s, f, "L102-L175", [], "Timeline changes in callbacks re-evaluate the frame."⟩,
    ⟨``removed_animation_skipped, .impl, s, f, "L102-L175", [], "Callbacks of removed animations are skipped."⟩,
    ⟨``no_controller_no_frame, .impl, s, f, "L177-L186", [], "Without a controller no frame is rendered."⟩,
    ⟨``equivalent_frame_skipped, .perf, s, f, "L188-L270", [], "Equivalent frames are not re-rendered."⟩,
    ⟨``forced_frame_not_skipped, .impl, s, f, "L188-L270", [], "Callback-forced frames are rendered."⟩,
    ⟨``throttled_frame_deferred, .perf, s, f, "L188-L270", [], "Frames inside the minimum interval are deferred."⟩,
    ⟨``bypass_ignores_throttle, .impl, s, f, "L188-L270", [], "Bypassing the throttle renders immediately."⟩,
    ⟨``fallback_chain_order, .impl, s, f, "L188-L270", [], "Animation layers render first."⟩,
    ⟨``all_renderers_failed, .impl, s, f, "L188-L270", [], "A frame fails only if every renderer fails."⟩,
    ⟨``rendered_clears_pending, .impl, s, f, "L188-L270", [], "Rendering clears the pending frame."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgAnimationFrames

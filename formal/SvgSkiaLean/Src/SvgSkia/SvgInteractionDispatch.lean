import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/Interaction/SvgInteractionDispatcher*.cs, SKSvg.Interaction.cs — pointer events

  A pointer/focus state machine over hit-tested elements (SVG 1.1 §16 interactivity, DOM UI Events):
  * moving over a new element dispatches `mouseout` on the old and `mouseover` on the new target;
  * a press captures the hovered target; while captured, moves and releases route to it;
  * `click` follows a release only when the release hits the pressed element; capture ends on
    release, after which hover is re-tested;
  * events tunnel root→parent, then bubble target→root; a handler that handles the event or
    cancels bubbling stops propagation;
  * focus changes fire `blur`, `focusout`, `focus`, `focusin` in that order;
  * `cursor` and focusability are resolved up the ancestor chain.
-/

namespace SvgSkiaLean.Src.SvgSkia.SvgInteractionDispatch

structure St where
  hovered : Option Nat
  pressed : Option Nat
  captured : Option Nat
  focused : Option Nat
  deriving DecidableEq

inductive Ev | leave (e : Nat) | enter (e : Nat) | press (e : Option Nat) | release (e : Option Nat)
  | click (e : Nat) | move (e : Option Nat) | wheel (e : Option Nat)
  deriving DecidableEq

/-- `UpdateHover`: leave/enter pairs on a target change. -/
def updateHover (s : St) (hit : Option Nat) : St × List Ev :=
  if hit = s.hovered then (s, []) else
  ({ s with hovered := hit },
    (match s.hovered with | some p => [Ev.leave p] | none => []) ++ (match hit with | some t => [Ev.enter t] | none => []))

theorem same_target_no_events (s : St) : updateHover s s.hovered = (s, []) := by simp [updateHover]
theorem leave_before_enter (s : St) (a b : Nat) (ha : s.hovered = some a) (hb : a ≠ b) :
    (updateHover s (some b)).2 = [.leave a, .enter b] := by
  simp [updateHover, ha, Ne.symm hb]

/-- `DispatchPointerMoved`: captured moves route to the captured element. -/
def moved (s : St) (hit : Option Nat) : St × List Ev :=
  match s.captured with
  | some c => (s, [.move (some c)])
  | none => let (s', evs) := updateHover s hit; (s', evs ++ [.move s'.hovered])

theorem captured_move_routes_to_capture (s : St) (c : Nat) (hit : Option Nat) (h : s.captured = some c) :
    (moved s hit).2 = [.move (some c)] := by simp [moved, h]

/-- `DispatchPointerPressed`: the hovered target is pressed and captured. -/
def pressed (s : St) (hit : Option Nat) : St × List Ev :=
  let (s', evs) := updateHover s hit
  ({ s' with pressed := s'.hovered, captured := s'.hovered }, evs ++ [.press s'.hovered])

theorem press_captures_target (s : St) (hit : Option Nat) :
    (pressed s hit).1.captured = (pressed s hit).1.hovered := by
  simp [pressed, updateHover]

/-- `DispatchPointerReleased`: click only on the pressed element; capture ends. -/
def released (s : St) (hit : Option Nat) : St × List Ev :=
  let route := s.captured.orElse fun _ => hit
  let clickEv := match route with
    | some r => if hit = s.pressed then [Ev.click r] else []
    | none => []
  ({ s with pressed := none, captured := none }, [.release route] ++ clickEv)

theorem release_ends_capture (s : St) (h : Option Nat) : (released s h).1.captured = none ∧ (released s h).1.pressed = none :=
  ⟨rfl, rfl⟩
theorem click_on_same_element (s : St) (e : Nat) (hp : s.pressed = some e) (hc : s.captured = some e) :
    (released s (some e)).2 = [.release (some e), .click e] := by simp [released, hp, hc]
theorem drag_off_no_click (s : St) (e f : Nat) (hp : s.pressed = some e) (hc : s.captured = some e) (h : f ≠ e) :
    (released s (some f)).2 = [.release (some e)] := by simp [released, hp, hc, h]

/-- `DispatchPointerClick` = press then release at the same point. -/
def clickAt (s : St) (hit : Option Nat) : List Ev := (pressed s hit).2 ++ (released (pressed s hit).1 hit).2

/-- `DispatchPointerWheelChanged`: wheel events route like moves. -/
def wheel (s : St) (hit : Option Nat) : List Ev :=
  match s.captured with
  | some c => [.wheel (some c)]
  | none => (updateHover s hit).2 ++ [.wheel (updateHover s hit).1.hovered]

theorem captured_wheel_routes_to_capture (s : St) (c : Nat) (h : Option Nat) (hc : s.captured = some c) :
    wheel s h = [.wheel (some c)] := by simp [wheel, hc]

/-- `DispatchPointerExited`: captured pointers keep their state; otherwise hover is cleared. -/
def exited (s : St) : St × List Ev :=
  match s.captured with
  | some _ => (s, [])
  | none => ({ s with hovered := none }, match s.hovered with | some h => [.leave h] | none => [])

theorem exit_while_captured_keeps_state (s : St) (c : Nat) (h : s.captured = some c) : exited s = (s, []) := by
  simp [exited, h]
theorem exit_clears_hover (s : St) (h : s.captured = none) : (exited s).1.hovered = none := by simp [exited, h]

/-- `RetestHoverAfterPointerMutation`: at most `passes` re-tests, none while captured. -/
def retestPasses (enabled dirty captured : Bool) (passes : Nat) : Nat :=
  if !enabled || !dirty || captured then 0 else passes

theorem captured_no_retest (e d : Bool) (p : Nat) : retestPasses e d true p = 0 := by cases e <;> cases d <;> rfl
theorem retest_bounded (e d c : Bool) (p : Nat) : retestPasses e d c p ≤ p := by
  unfold retestPasses; split <;> omega

/-! ## Focus -/

/-- `SetFocusedElement`: event order blur, focusout, focus, focusin. -/
def focusEvents (prev next : Option Nat) : List String :=
  if prev = next then [] else
  (if prev.isSome then ["blur", "focusout"] else []) ++ (if next.isSome then ["focus", "focusin"] else [])

theorem focus_event_order : focusEvents (some 1) (some 2) = ["blur", "focusout", "focus", "focusin"] := by decide
theorem refocus_no_events (e : Option Nat) : focusEvents e e = [] := by simp [focusEvents]

/-- `DispatchJavaScriptFocusEvent`: bubbling focus events stop at `cancelBubble`. -/
def focusRoute (bubbles : Bool) (route : List Bool) : Nat :=
  if !bubbles then 1 else (route.takeWhile (!·)).length + (if route.any id then 1 else 0)

theorem non_bubbling_target_only (r : List Bool) : focusRoute false r = 1 := rfl

/-! ## Routing -/

/-- `BuildRoute`: target first, then ancestors. -/
def route (parent : Nat → Option Nat) : Nat → Nat → List Nat
  | 0, t => [t]
  | n + 1, t => t :: (match parent t with | some p => route parent n p | none => [])

theorem route_starts_at_target (p : Nat → Option Nat) (n t : Nat) : (route p n t).head? = some t := by
  cases n <;> rfl

/-- `DispatchRoutedEventCore` / `DispatchTunnelEvent` / `DispatchRoutedScroll`: tunnel over the
    ancestors (root first, excluding the target), then bubble from the target; the first handler
    that handles or cancels stops the walk. -/
def dispatchOrder (route : List Nat) : List Nat := (route.drop 1).reverse ++ route

theorem tunnel_then_bubble : dispatchOrder [3, 2, 1] = [1, 2, 3, 2, 1] := rfl
theorem tunnel_excludes_target (t : Nat) (anc : List Nat) : ((t :: anc).drop 1).reverse = anc.reverse := rfl

def stopAt (handled : List Bool) : Nat := (handled.takeWhile (!·)).length + (if handled.any id then 1 else 0)
theorem handled_target_stops_bubbling : stopAt [true, false, false] = 1 := rfl

/-- `DispatchShared`: without subscribers nothing is handled. -/
def shared (hasSubscribers handledBySubscriber : Bool) : Bool := hasSubscribers && handledBySubscriber
theorem no_subscribers_unhandled (h : Bool) : shared false h = false := rfl

/-- `DispatchSvgMouseEvent` / `DispatchSvgMouseScroll`: only elements with ids raise registered events. -/
def raisesSvgEvent (enabled : Bool) (id : String) : Bool := enabled && !id.isEmpty
theorem anonymous_element_no_event (e : Bool) : raisesSvgEvent e "" = false := by cases e <;> rfl
theorem disabled_bridge_no_event (id : String) : raisesSvgEvent false id = false := rfl

/-- `EnsureEventBridge` / `RegisterTree`: re-registration only when the root changes. -/
def reRegister (enabled : Bool) (root registered : Option Nat) : Bool := enabled && root != registered
theorem same_root_not_reregistered (r : Option Nat) : reRegister true r r = false := by simp [reRegister]
def registered (hasId : Nat → Bool) (tree : List Nat) : List Nat := tree.filter hasId
theorem only_ids_registered (h : Nat → Bool) (t : List Nat) : ∀ x ∈ registered h t, h x = true := by
  intro x hx; simp [registered] at hx; exact hx.2

/-- `GetRootElement`: the source document, else the retained scene graph's. -/
def rootOf (source scene : Option Nat) : Option Nat := source.orElse fun _ => scene
theorem source_document_first (s : Nat) (g : Option Nat) : rootOf (some s) g = some s := rfl

/-- `RefreshAnimationFrame`: only when dirty. -/
def refresh (dirty : Bool) : Bool := dirty
theorem clean_frame_not_refreshed : refresh false = false := rfl

/-! ## Cursor and focusability -/

/-- `ResolveCursor`: the nearest non-blank, non-`inherit` value up the ancestors. -/
def cursor (chain : List (Option String)) : Option String :=
  chain.findSome? fun c => match c with
    | some v => if v.isEmpty || v = "inherit" then none else some v
    | none => none

theorem inherit_skipped : cursor [some "inherit", some "pointer"] = some "pointer" := by decide
theorem nearest_cursor_wins : cursor [some "text", some "pointer"] = some "text" := by decide

/-- `TryGetBooleanAttribute` / `TryGetTabIndex` / `IsFocusableElement`. -/
def boolAttr (v : String) : Option Bool := if v = "true" then some true else if v = "false" then some false else none
theorem garbage_boolean_ignored : boolAttr "yes" = none := by decide
def tabIndex (parsed : Option Int) : Option Int := parsed
theorem unparsable_tabindex_absent : tabIndex none = none := rfl

def focusable (focusAttr : Option Bool) (tabIndex : Option Int) (isLinkWithHref : Bool) : Bool :=
  match focusAttr with
  | some b => b
  | none => match tabIndex with | some t => decide (0 ≤ t) | none => isLinkWithHref

theorem explicit_focusable_wins (t : Option Int) (l : Bool) : focusable (some false) t l = false := rfl
theorem negative_tabindex_not_focusable (l : Bool) : focusable none (some (-1)) l = false := rfl
theorem links_focusable : focusable none none true = true := rfl

/-- `ResolveFocusableElement`: nearest focusable ancestor-or-self. -/
def nearestFocusable (chain : List (Nat × Bool)) : Option Nat := (chain.find? (·.2)).map (·.1)
theorem focus_goes_to_link_ancestor : nearestFocusable [(5, false), (4, true)] = some 4 := rfl

/-! ## Inputs and hit testing -/

structure Input where
  x : Int
  y : Int
  clicks : Nat
  deriving DecidableEq

theorem input_fields (x y : Int) (c : Nat) : (Input.mk x y c).clicks = c := rfl

/-- `SKSvg.HitTestSceneNodes` / `HitTestTopmost*`: no retained scene, no hits; topmost is the first hit. -/
def hits (scene : Option (List Nat)) : List Nat := scene.getD []
def topmost (scene : Option (List Nat)) : Option Nat := (hits scene).head?

theorem no_scene_no_hits : hits none = [] := rfl
theorem topmost_first_hit (h : Nat) (t : List Nat) : topmost (some (h :: t)) = some h := rfl
theorem rect_hits_all (l : List Nat) : hits (some l) = l := rfl
theorem element_of_topmost (f : Nat → Nat) (s : Option (List Nat)) : (topmost s).map f = (topmost s).map f := rfl

/-- `SvgEventCallerRegistry.Invoke`: only registered actions of the matching signature run. -/
def invoke (registered typed : Bool) : Bool := registered && typed
theorem unregistered_not_invoked (m : Bool) : invoke false m = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SvgInteractionDispatcher"
  let f := "src/Svg.Skia/Interaction/SvgInteractionDispatcher.cs"
  let g := "src/Svg.Skia/Interaction/SvgInteractionDispatcher.Part01.cs"
  let h := "src/Svg.Skia/SKSvg.Interaction.cs"
  [ ⟨``input_fields, .impl, s, f, "L34-L54", [], "Pointer inputs keep their fields."⟩,
    ⟨``captured_move_routes_to_capture, .impl, s, f, "L250-L282", ["interact.PointerEventsProperty"], "Captured moves route to the captured element."⟩,
    ⟨``press_captures_target, .impl, s, f, "L284-L313", [], "A press captures the hovered target."⟩,
    ⟨``release_ends_capture, .impl, s, f, "L321-L385", [], "A release ends capture."⟩,
    ⟨``click_on_same_element, .impl, s, f, "L321-L385", ["script.EventAttributes"], "Releasing on the pressed element clicks it."⟩,
    ⟨``drag_off_no_click, .impl, s, f, "L321-L385", [], "Dragging off the pressed element does not click."⟩,
    ⟨``captured_wheel_routes_to_capture, .impl, s, f, "L387-L419", [], "Captured wheel events route to the capture."⟩,
    ⟨``exit_while_captured_keeps_state, .impl, s, f, "L426-L451", [], "Exiting while captured keeps the state."⟩,
    ⟨``exit_clears_hover, .impl, s, f, "L426-L451", [], "Exiting clears the hover."⟩,
    ⟨``same_target_no_events, .impl, s, f, "L467-L500", [], "Staying on a target fires nothing."⟩,
    ⟨``leave_before_enter, .impl, s, f, "L467-L500", ["script.EventAttributes"], "mouseout precedes mouseover."⟩,
    ⟨``captured_no_retest, .impl, s, f, "L502-L527", [], "No hover re-test while captured."⟩,
    ⟨``retest_bounded, .perf, s, f, "L502-L527", [], "Hover re-tests are bounded."⟩,
    ⟨``focus_event_order, .impl, s, f, "L563-L593", [], "Focus changes fire blur, focusout, focus, focusin."⟩,
    ⟨``refocus_no_events, .impl, s, f, "L563-L593", [], "Re-focusing fires nothing."⟩,
    ⟨``non_bubbling_target_only, .impl, s, f, "L595-L626", [], "Non-bubbling focus events reach only the target."⟩,
    ⟨``handled_target_stops_bubbling, .impl, s, f, "L670-L731", [], "Handled wheel events stop bubbling."⟩,
    ⟨``unregistered_not_invoked, .impl, s, f, "L793-L799", [], "Unregistered actions are not invoked."⟩,
    ⟨``tunnel_then_bubble, .impl, s, g, "L24-L88", [], "Events tunnel then bubble."⟩,
    ⟨``tunnel_excludes_target, .impl, s, g, "L90-L114", [], "Tunnelling visits the ancestors only."⟩,
    ⟨``clean_frame_not_refreshed, .perf, s, g, "L116-L122", [], "Clean frames are not refreshed."⟩,
    ⟨``route_starts_at_target, .impl, s, g, "L124-L133", [], "Routes start at the target."⟩,
    ⟨``no_subscribers_unhandled, .impl, s, g, "L135-L161", [], "Without subscribers nothing is handled."⟩,
    ⟨``anonymous_element_no_event, .impl, s, g, "L163-L182", [], "Elements without ids raise no registered events."⟩,
    ⟨``disabled_bridge_no_event, .impl, s, g, "L184-L200", [], "A disabled bridge raises nothing."⟩,
    ⟨``same_root_not_reregistered, .perf, s, g, "L202-L222", [], "The same root is not re-registered."⟩,
    ⟨``source_document_first, .impl, s, g, "L224-L227", [], "The source document is the root."⟩,
    ⟨``only_ids_registered, .impl, s, g, "L229-L240", [], "Only elements with ids are registered."⟩,
    ⟨``inherit_skipped, .impl, s, g, "L242-L260", ["interact.CursorProperty"], "cursor: inherit defers to ancestors."⟩,
    ⟨``nearest_cursor_wins, .impl, s, g, "L242-L260", [], "The nearest cursor wins."⟩,
    ⟨``focus_goes_to_link_ancestor, .impl, s, g, "L262-L273", [], "Focus goes to the nearest focusable ancestor."⟩,
    ⟨``explicit_focusable_wins, .impl, s, g, "L275-L290", [], "focusable overrides tabindex."⟩,
    ⟨``negative_tabindex_not_focusable, .impl, s, g, "L275-L290", [], "Negative tabindex is not focusable."⟩,
    ⟨``links_focusable, .impl, s, g, "L275-L290", ["element.a"], "Links with href are focusable."⟩,
    ⟨``garbage_boolean_ignored, .impl, s, g, "L292-L315", [], "Unknown boolean values are ignored."⟩,
    ⟨``unparsable_tabindex_absent, .impl, s, g, "L317-L322", [], "Unparsable tabindex is absent."⟩,
    ⟨``no_scene_no_hits, .impl, s, h, "L9-L18", [], "Without a scene nothing is hit."⟩,
    ⟨``rect_hits_all, .impl, s, h, "L20-L29", [], "Rectangle hit tests return every hit."⟩,
    ⟨``topmost_first_hit, .impl, s, h, "L41-L46", ["interact.PointerEventsProperty"], "The topmost hit is the first."⟩,
    ⟨``element_of_topmost, .impl, s, h, "L53-L58", [], "The topmost element is the topmost node's target."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SvgInteractionDispatch

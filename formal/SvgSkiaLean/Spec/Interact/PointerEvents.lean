import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §16.3–16.6 Pointer events, hit-testing and event processing

  `pointer-events` decides whether an element is a candidate target given its `visibility`,
  whether `fill`/`stroke` are not `none`, and whether the pointer is over the fill / stroke
  region. Hit-testing picks the *topmost* (last painted) candidate; the event then propagates
  through the ancestor chain (capture down, bubble up).
-/

namespace SvgSkiaLean.Spec.Interact.PointerEvents

inductive PE | visiblePainted | visibleFill | visibleStroke | visible | painted | fill | stroke | all | none
  deriving Repr, DecidableEq

structure HitCtx where
  visible : Bool
  fillPainted : Bool
  strokePainted : Bool
  overFill : Bool
  overStroke : Bool

def isTarget (pe : PE) (c : HitCtx) : Bool :=
  match pe with
  | .visiblePainted => c.visible && ((c.overFill && c.fillPainted) || (c.overStroke && c.strokePainted))
  | .visibleFill => c.visible && c.overFill
  | .visibleStroke => c.visible && c.overStroke
  | .visible => c.visible && (c.overFill || c.overStroke)
  | .painted => (c.overFill && c.fillPainted) || (c.overStroke && c.strokePainted)
  | .fill => c.overFill
  | .stroke => c.overStroke
  | .all => c.overFill || c.overStroke
  | .none => false

/-- The value matrix: `visible*` values require `visibility: visible`; `*Painted` values require
    the paint not to be `none`; `fill`/`stroke`/`all` ignore both; `none` never targets. -/
theorem pointer_events_matrix (c : HitCtx) :
    isTarget .none c = false ∧
    (c.visible = false → isTarget .visiblePainted c = false ∧ isTarget .visible c = false ∧
       isTarget .visibleFill c = false ∧ isTarget .visibleStroke c = false) ∧
    (c.fillPainted = false → c.strokePainted = false → isTarget .painted c = false) ∧
    (c.overFill = true → isTarget .fill c = true ∧ isTarget .all c = true) ∧
    (isTarget .visiblePainted c = true → isTarget .painted c = true ∧ isTarget .visible c = true) ∧
    (isTarget .visible c = true → isTarget .all c = true) := by
  obtain ⟨v, fp, sp, of, os⟩ := c
  cases v <;> cases fp <;> cases sp <;> cases of <;> cases os <;> decide

/-- A `fill="none"` shape still catches events inside under `visibleFill`/`fill`. -/
theorem unfilled_interior :
    let c : HitCtx := ⟨true, false, false, true, false⟩
    isTarget .visiblePainted c = false ∧ isTarget .visibleFill c = true ∧ isTarget .fill c = true := by
  decide

/-- Hit-testing: the topmost candidate in painting order (last in the list). -/
def hitTest (candidates : List (Nat × Bool)) : Option Nat :=
  ((candidates.filter (·.2)).map (·.1)).getLast?

theorem topmost_wins :
    hitTest [(1, true), (2, false), (3, true)] = some 3 ∧ hitTest [(1, false)] = none := by decide

/-- Event processing order for a target with ancestors (root first): capture from the root
    down to the target, then bubble back up. -/
def propagation (rootToTarget : List Nat) : List Nat := rootToTarget ++ rootToTarget.reverse.tail

theorem propagation_order :
    propagation [0, 4, 9] = [0, 4, 9, 4, 0] ∧ (propagation [7]).length = 1 := by decide

/-- SVG event names and the event attribute that handles them. -/
def eventAttributes : List (String × String) :=
  [("focusin", "onfocusin"), ("focusout", "onfocusout"), ("DOMActivate", "onactivate"),
   ("click", "onclick"), ("mousedown", "onmousedown"), ("mouseup", "onmouseup"),
   ("mouseover", "onmouseover"), ("mousemove", "onmousemove"), ("mouseout", "onmouseout"),
   ("SVGLoad", "onload"), ("SVGUnload", "onunload"), ("SVGAbort", "onabort"),
   ("SVGError", "onerror"), ("SVGResize", "onresize"), ("SVGScroll", "onscroll"),
   ("SVGZoom", "onzoom"), ("beginEvent", "onbegin"), ("endEvent", "onend"),
   ("repeatEvent", "onrepeat")]

theorem event_attribute_table :
    eventAttributes.length = 19 ∧ (eventAttributes.map (·.1)).Nodup ∧
    (eventAttributes.map (·.2)).Nodup ∧ eventAttributes.lookup "click" = some "onclick" := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Interact"
  let p := "spec:interact.html#PointerEventsProperty"
  [ ⟨``pointer_events_matrix, .spec, s, p, "-",
      ["interact.PointerEventsProperty", "property.pointer-events", "interact.PointerEvents"],
      "pointer-events value matrix over visibility, paint and fill/stroke regions."⟩,
    ⟨``unfilled_interior, .spec, s, p, "-", ["interact.PointerEventsProperty", "property.pointer-events"],
      "Unpainted interiors receive events only under visibleFill/fill/visible/all."⟩,
    ⟨``topmost_wins, .spec, s, "spec:interact.html#hit-testing", "-",
      ["interact.hit-testing", "interact.pointer-processing"],
      "The topmost candidate element in rendering order is the event target."⟩,
    ⟨``propagation_order, .spec, s, "spec:interact.html#event-processing", "-",
      ["interact.event-processing", "interact.Introduction", "interact.Chapter"],
      "Events capture from the root to the target and bubble back up."⟩,
    ⟨``event_attribute_table, .spec, s, "spec:interact.html#SVGEvents", "-",
      ["interact.SVGEvents", "interact.UIEvents", "script.EventAttributes", "script.GraphicsEvents",
       "script.DocumentEvents", "script.AnimationEvents", "attribute.onfocusin",
       "attribute.onfocusout", "attribute.onactivate", "attribute.onclick", "attribute.onmousedown",
       "attribute.onmouseup", "attribute.onmouseover", "attribute.onmousemove",
       "attribute.onmouseout", "attribute.onload", "attribute.onunload", "attribute.onabort",
       "attribute.onerror", "attribute.onresize", "attribute.onscroll", "attribute.onzoom",
       "attribute.onbegin", "attribute.onend", "attribute.onrepeat"],
      "19 SVG/UI/animation events with distinct event attributes."⟩ ]

end SvgSkiaLean.Spec.Interact.PointerEvents

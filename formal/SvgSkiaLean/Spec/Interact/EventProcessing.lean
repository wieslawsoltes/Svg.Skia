import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §16.5.2 Event processing order

  After DOM dispatch, for the target element: `preventDefault()` stops further processing;
  otherwise an associated title/description is shown when the user agent can display it;
  hyperlink activation that changes context ends processing; text-selection events run the
  selection algorithm; and events associated with special UI controls (e.g. right-click)
  evoke the user agent's own behaviour (context menu, zoom/pan controls).
-/

namespace SvgSkiaLean.Spec.Interact.EventProcessing

structure Ctx where
  preventDefault : Bool
  hasTitle : Bool
  uaShowsTitles : Bool
  linkActivationChangingContext : Bool
  textSelectionEvent : Bool
  specialUiEvent : Bool
  deriving DecidableEq, Repr

inductive Action | showTitle | traverseLink | textSelection | userAgentControls
  deriving DecidableEq, Repr

def processEvent (c : Ctx) : List Action :=
  if c.preventDefault then [] else
  (if c.hasTitle && c.uaShowsTitles then [.showTitle] else []) ++
  (if c.linkActivationChangingContext then [.traverseLink] else
    (if c.textSelectionEvent then [.textSelection] else []) ++
    (if c.specialUiEvent then [.userAgentControls] else []))

theorem title_displayed (c : Ctx) :
    Action.showTitle ∈ processEvent c ↔
      (c.preventDefault = false ∧ c.hasTitle = true ∧ c.uaShowsTitles = true) := by
  unfold processEvent
  cases c.preventDefault <;> cases c.hasTitle <;> cases c.uaShowsTitles <;>
    cases c.linkActivationChangingContext <;> cases c.textSelectionEvent <;>
    cases c.specialUiEvent <;> decide

theorem special_ui_controls (c : Ctx) (hp : c.preventDefault = false)
    (hl : c.linkActivationChangingContext = false) (hs : c.specialUiEvent = true) :
    Action.userAgentControls ∈ processEvent c := by
  simp [processEvent, hp, hl, hs]

theorem prevent_default_stops (c : Ctx) (h : c.preventDefault = true) : processEvent c = [] := by
  simp [processEvent, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Interact"
  let a := "spec:interact.html#event-processing"
  [ ⟨``title_displayed, .spec, s, a, "-", ["interact.event-processing#1"],
      "A title/description is displayed exactly when present, displayable and not prevented."⟩,
    ⟨``special_ui_controls, .spec, s, a, "-", ["interact.event-processing#3"],
      "Special UI events (e.g. right-click) evoke the user agent's own controls."⟩,
    ⟨``prevent_default_stops, .spec, s, a, "-", ["interact.event-processing#1", "interact.event-processing#3"],
      "preventDefault() suppresses all further default processing."⟩ ]

end SvgSkiaLean.Spec.Interact.EventProcessing

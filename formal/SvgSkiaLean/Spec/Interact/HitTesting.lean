import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §16.5.1 Hit-testing: events that hit no graphics element

  A pointer event is dispatched to the topmost graphics element that is hit. If no graphics
  element is hit, the event should evoke user-agent-specific window behaviour (context menu,
  zoom and pan controls).
-/

namespace SvgSkiaLean.Spec.Interact.HitTesting

inductive Target | element (id : Nat) | userAgentWindow
  deriving DecidableEq, Repr

/-- Elements in painting order with their hit test at the pointer. -/
def dispatchTarget (els : List (Nat × Bool)) : Target :=
  match (els.reverse.find? (·.2)) with
  | some (id, _) => .element id
  | none => .userAgentWindow

theorem no_hit_goes_to_user_agent (els : List (Nat × Bool)) :
    dispatchTarget els = .userAgentWindow ↔ ∀ e ∈ els, e.2 = false := by
  unfold dispatchTarget
  cases h : els.reverse.find? (·.2) with
  | none =>
    simp only [true_iff]
    intro e he
    have := List.find?_eq_none.mp h e (List.mem_reverse.mpr he)
    simpa using this
  | some e =>
    simp only [reduceCtorEq, false_iff]
    intro hall
    have := List.find?_some h
    have hm := List.mem_reverse.mp (List.mem_of_find?_eq_some h)
    simp [hall e hm] at this

theorem topmost_hit_wins :
    dispatchTarget [(1, true), (2, true), (3, false)] = .element 2 ∧
    dispatchTarget [(1, false)] = .userAgentWindow := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:interact.html#hit-testing"
  [ ⟨``no_hit_goes_to_user_agent, .spec, "Spec/Interact", a, "-", ["interact.hit-testing#1"],
      "A pointer event with no positive hit evokes user-agent window behaviour."⟩,
    ⟨``topmost_hit_wins, .spec, "Spec/Interact", a, "-", ["interact.hit-testing#1"],
      "Hits go to the topmost hit element; misses go to the user agent."⟩ ]

end SvgSkiaLean.Spec.Interact.HitTesting

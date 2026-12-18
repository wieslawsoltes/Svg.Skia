import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §19.5 `ElementTimeControl`: DOM-driven timing

  Authors *may* declare `begin="indefinite"` (or `end="indefinite"`) so that an element is
  started only by `beginElement()`/`beginElementAt()`. Declaring it is optional: DOM calls add
  instance times whatever the declared `begin` list is.
-/

namespace SvgSkiaLean.Spec.Animate.InterfaceElementTimeControl

inductive BeginValue | offset (t : Rat) | indefinite
  deriving DecidableEq, Repr

def declaredTimes : List BeginValue → List Rat
  | [] => []
  | .offset t :: rest => t :: declaredTimes rest
  | .indefinite :: rest => declaredTimes rest

/-- Begin instance times: declared offsets plus times added by `beginElementAt` calls. -/
def beginTimes (spec : List BeginValue) (domCalls : List Rat) : List Rat :=
  declaredTimes spec ++ domCalls

theorem indefinite_responds_only_to_dom (domCalls : List Rat) :
    beginTimes [.indefinite] domCalls = domCalls ∧ beginTimes [.indefinite] [] = [] := by
  simp [beginTimes, declaredTimes]

theorem dom_calls_not_requiring_indefinite (spec : List BeginValue) (domCalls : List Rat) :
    ∀ t ∈ domCalls, t ∈ beginTimes spec domCalls := by
  intro t ht; simp [beginTimes, ht]

theorem declared_offsets_kept (spec : List BeginValue) (domCalls : List Rat) (t : Rat)
    (h : BeginValue.offset t ∈ spec) : t ∈ beginTimes spec domCalls := by
  simp only [beginTimes, List.mem_append]
  left
  induction spec with
  | nil => simp at h
  | cons v rest ih =>
    rcases List.mem_cons.mp h with rfl | hr
    · simp [declaredTimes]
    · cases v <;> simp [declaredTimes, ih hr]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Animate"
  let a := "spec:animate.html#InterfaceElementTimeControl"
  [ ⟨``indefinite_responds_only_to_dom, .spec, s, a, "-", ["animate.InterfaceElementTimeControl#1"],
      "begin=\"indefinite\" makes the element start only through DOM beginElement calls."⟩,
    ⟨``dom_calls_not_requiring_indefinite, .spec, s, a, "-", ["animate.InterfaceElementTimeControl#1"],
      "Declaring indefinite is optional: DOM calls start the element whatever begin says."⟩,
    ⟨``declared_offsets_kept, .spec, s, a, "-", ["animate.InterfaceElementTimeControl#1"],
      "Declared begin offsets remain instance times alongside DOM-added ones."⟩ ]

end SvgSkiaLean.Spec.Animate.InterfaceElementTimeControl

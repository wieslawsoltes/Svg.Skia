import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §19.2.4 The animation target element

  `xlink:href` must identify exactly one element of the current SVG document fragment that can
  be the target of this animation; a missing, ambiguous, foreign or incapable target is an
  error (the animation has no effect).
-/

namespace SvgSkiaLean.Spec.Animate.TargetElement

/-- Target resolution from the elements matching the IRI. -/
def resolveTarget (matching : List Nat) (inFragment capable : Nat → Bool) : Option Nat :=
  match matching with
  | [t] => if inFragment t && capable t then some t else none
  | _ => none

theorem target_resolution (t u : Nat) (inF cap : Nat → Bool) :
    (inF t = true → cap t = true → resolveTarget [t] inF cap = some t) ∧
    resolveTarget [] inF cap = none ∧ resolveTarget [t, u] inF cap = none ∧
    (inF t = false → resolveTarget [t] inF cap = none) ∧
    (cap t = false → resolveTarget [t] inF cap = none) := by
  refine ⟨fun h1 h2 => ?_, rfl, rfl, fun h => ?_, fun h => ?_⟩ <;> simp [resolveTarget, *]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``target_resolution, .spec, "Spec/Animate", "spec:animate.html#TargetElement", "-",
      ["animate.TargetElement#1", "animate.TargetElement#2", "animate.TargetElement#3"],
      "The animation target is exactly one capable element of the current fragment, else error."⟩ ]

end SvgSkiaLean.Spec.Animate.TargetElement

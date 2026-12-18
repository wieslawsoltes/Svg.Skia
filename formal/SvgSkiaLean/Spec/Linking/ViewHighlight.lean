import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §17.3.4 Highlighting views

  Target elements of a link may be highlighted, but the user agent cannot tell what would make
  them more visible, so the highlight styling is decided by the author (e.g. a CSS `:target`
  rule): without an author rule the user agent leaves the target's style unchanged, and an
  author rule affects only the targeted elements.
-/

namespace SvgSkiaLean.Spec.Linking.ViewHighlight

/-- Style of an element given the author's optional `:target` rule. -/
def styled {S : Type} (authorRule : Option (S → S)) (isTarget : Bool) (base : S) : S :=
  if isTarget then (authorRule.getD id) base else base

theorem highlight_is_author_styled {S : Type} (rule : S → S) (base : S) (t : Bool) :
    styled none t base = base ∧ styled (some rule) true base = rule base ∧
    styled (some rule) false base = base := by
  cases t <;> simp [styled]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``highlight_is_author_styled, .spec, "Spec/Linking", "spec:linking.html#ViewHighlight", "-",
      ["linking.ViewHighlight#1"],
      "Target highlighting comes only from author rules, applied only to targeted elements."⟩ ]

end SvgSkiaLean.Spec.Linking.ViewHighlight

import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Animate.Composition

/-!
  # SVG 1.1 §19.5 Base values changing during animation

  The presentation value is recomputed from the *current* base value: with additive layers, a
  change `d` of the base value shifts the animated value by exactly `d`; a replacing layer on
  top hides the base value entirely.
-/

namespace SvgSkiaLean.Spec.Animate.DOMAnimationExample
open SvgSkiaLean.Spec.Animate.Composition

theorem additive_tracks_base (ls : List Layer) (hadd : ∀ l ∈ ls, l.additive = true) (b d : Rat) :
    sandwich (b + d) ls = sandwich b ls + d := by
  induction ls generalizing b with
  | nil => rfl
  | cons l ls ih =>
    have hl : l.additive = true := hadd l (by simp)
    have hrest : ∀ x ∈ ls, x.additive = true := fun x hx => hadd x (by simp [hx])
    simp only [sandwich, List.foldl_cons, hl, ite_true] at ih ⊢
    rw [show b + d + l.value = (b + l.value) + d by grind]
    exact ih hrest (b + l.value)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``additive_tracks_base, .spec, "Spec/Animate", "spec:animate.html#DOMAnimationExample", "-",
      ["animate.DOMAnimationExample#1"],
      "Additive animations follow base-value changes immediately (shift by the same amount)."⟩ ]

end SvgSkiaLean.Spec.Animate.DOMAnimationExample

import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.17 `feGaussianBlur`: `stdDeviation` errors

  `stdDeviation` takes one or two numbers (one number is used for both axes). A negative value
  is an error (error processing applies to the document); zero in both axes disables the
  primitive (the result is the input image); zero in one axis blurs only along the other.
-/

namespace SvgSkiaLean.Spec.Filters.FeGaussianBlurElement

inductive Outcome | inError | passThrough | blur (sx sy : Rat)
  deriving DecidableEq, Repr

/-- Expand the one- or two-number attribute value. -/
def expand : List Rat → Option (Rat × Rat)
  | [s] => some (s, s)
  | [sx, sy] => some (sx, sy)
  | _ => none

def blurOutcome (sx sy : Rat) : Outcome :=
  if sx < 0 ∨ sy < 0 then .inError else if sx = 0 ∧ sy = 0 then .passThrough else .blur sx sy

theorem negative_std_deviation_error (sx sy : Rat) :
    (blurOutcome sx sy = .inError ↔ (sx < 0 ∨ sy < 0)) ∧
    (∀ s, expand [s] = some (s, s)) ∧ blurOutcome 0 0 = .passThrough ∧
    (0 ≤ sx → 0 ≤ sy → (sx ≠ 0 ∨ sy ≠ 0) → blurOutcome sx sy = .blur sx sy) := by
  refine ⟨?_, fun _ => rfl, by decide, fun hx hy hn => ?_⟩
  · unfold blurOutcome; split
    · simp_all
    · split <;> simp_all
  · unfold blurOutcome
    have h1 : ¬(sx < 0 ∨ sy < 0) := by grind
    have h2 : ¬(sx = 0 ∧ sy = 0) := by grind
    simp only [h1, h2, ite_false]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``negative_std_deviation_error, .spec, "Spec/Filters", "spec:filters.html#feGaussianBlurElement",
      "-", ["filters.feGaussianBlurElement#1", "attribute.stdDeviation"],
      "A negative stdDeviation is an error; zero disables the blur; otherwise it blurs."⟩ ]

end SvgSkiaLean.Spec.Filters.FeGaussianBlurElement

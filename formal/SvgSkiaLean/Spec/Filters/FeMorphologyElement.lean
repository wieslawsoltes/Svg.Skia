import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.20 `feMorphology`: `radius` errors

  `radius` takes one or two numbers. A negative value is an error; a zero value disables the
  primitive (transparent black result); otherwise the kernel is a `2rx × 2ry` rectangle whose
  component-wise maximum (dilate) or minimum (erode) is taken. Dilation never decreases and
  erosion never increases a sample.
-/

namespace SvgSkiaLean.Spec.Filters.FeMorphologyElement

inductive Outcome | inError | transparentBlack | apply (rx ry : Rat)
  deriving DecidableEq, Repr

def morphologyOutcome (rx ry : Rat) : Outcome :=
  if rx < 0 ∨ ry < 0 then .inError else if rx = 0 ∨ ry = 0 then .transparentBlack else .apply rx ry

/-- Dilation over a non-empty window (component maximum). -/
def dilate (center : Nat) (window : List Nat) : Nat := window.foldl max center

theorem negative_radius_error (rx ry : Rat) :
    (morphologyOutcome rx ry = .inError ↔ (rx < 0 ∨ ry < 0)) ∧
    morphologyOutcome 0 0 = .transparentBlack ∧
    (0 < rx → 0 < ry → morphologyOutcome rx ry = .apply rx ry) := by
  refine ⟨?_, by decide, fun hx hy => ?_⟩
  · unfold morphologyOutcome; split
    · simp_all
    · split <;> simp_all
  · unfold morphologyOutcome
    have h1 : ¬(rx < 0 ∨ ry < 0) := by grind
    have h2 : ¬(rx = 0 ∨ ry = 0) := by grind
    simp only [h1, h2, ite_false]

theorem dilate_extensive (c : Nat) (w : List Nat) : c ≤ dilate c w := by
  unfold dilate
  induction w generalizing c with
  | nil => simp
  | cons x xs ih => simp only [List.foldl_cons]; exact Nat.le_trans (Nat.le_max_left c x) (ih _)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:filters.html#feMorphologyElement"
  [ ⟨``negative_radius_error, .spec, "Spec/Filters", a, "-",
      ["filters.feMorphologyElement#1", "attribute.radius"],
      "A negative radius is an error; zero disables the primitive; positive radii apply it."⟩,
    ⟨``dilate_extensive, .spec, "Spec/Filters", a, "-", ["filters.feMorphologyElement#1"],
      "Applied dilation never decreases a sample."⟩ ]

end SvgSkiaLean.Spec.Filters.FeMorphologyElement

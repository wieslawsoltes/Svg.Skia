import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §20.3 The `font` element

  * Glyph advances (`horiz-adv-x`) are required to be non-negative, even for right-to-left
    scripts: the direction only changes which way the pen moves. With non-negative advances
    the pen moves monotonically in the inline direction for both directions.
  * Each `font` element must have a `font-face` child.
-/

namespace SvgSkiaLean.Spec.Fonts.FontElement

inductive Dir | ltr | rtl
  deriving DecidableEq, Repr

def advancesValid (advs : List Rat) : Bool := advs.all fun a => decide (0 ≤ a)

/-- Pen positions after each glyph, starting at `x`. -/
def penPositions (d : Dir) (x : Rat) : List Rat → List Rat
  | [] => [x]
  | a :: rest => x :: penPositions d (if d = .ltr then x + a else x - a) rest

theorem rtl_pen_monotone : ∀ (advs : List Rat) (x : Rat), advancesValid advs = true →
    ∀ i (h : i + 1 < (penPositions .rtl x advs).length),
      (penPositions .rtl x advs)[i + 1] ≤ (penPositions .rtl x advs)[i]
  | [], _, _, i, h => by simp [penPositions] at h
  | a :: rest, x, hv, i, h => by
    simp only [advancesValid, List.all_cons, Bool.and_eq_true, decide_eq_true_eq] at hv
    cases i with
    | zero => cases rest <;> simp [penPositions] <;> grind
    | succ j =>
      have := rtl_pen_monotone rest (x - a) hv.2 j (by simp [penPositions] at h ⊢; omega)
      simpa [penPositions] using this

theorem ltr_pen_monotone : ∀ (advs : List Rat) (x : Rat), advancesValid advs = true →
    ∀ i (h : i + 1 < (penPositions .ltr x advs).length),
      (penPositions .ltr x advs)[i] ≤ (penPositions .ltr x advs)[i + 1]
  | [], _, _, i, h => by simp [penPositions] at h
  | a :: rest, x, hv, i, h => by
    simp only [advancesValid, List.all_cons, Bool.and_eq_true, decide_eq_true_eq] at hv
    cases i with
    | zero => cases rest <;> simp [penPositions] <;> grind
    | succ j =>
      have := ltr_pen_monotone rest (x + a) hv.2 j (by simp [penPositions] at h ⊢; omega)
      simpa [penPositions] using this

theorem negative_advance_invalid (pre post : List Rat) (a : Rat) (h : a < 0) :
    advancesValid (pre ++ a :: post) = false := by
  simp only [advancesValid, List.all_append, List.all_cons, Bool.and_eq_false_iff]
  right; left; simp; grind

inductive Child | fontFace | missingGlyph | glyph | hkern | vkern
  deriving DecidableEq, Repr

def fontValid (children : List Child) : Bool := children.contains .fontFace

theorem font_needs_font_face (cs : List Child) :
    fontValid cs = true ↔ Child.fontFace ∈ cs := by simp [fontValid]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:fonts.html#FontElement"
  [ ⟨``rtl_pen_monotone, .spec, "Spec/Fonts", a, "-", ["fonts.FontElement#1", "attribute.horiz-adv-x"],
      "Non-negative advances move the pen monotonically leftwards in right-to-left text."⟩,
    ⟨``ltr_pen_monotone, .spec, "Spec/Fonts", a, "-", ["fonts.FontElement#1"],
      "Non-negative advances move the pen monotonically rightwards in left-to-right text."⟩,
    ⟨``negative_advance_invalid, .spec, "Spec/Fonts", a, "-", ["fonts.FontElement#1"],
      "A negative glyph advance violates the non-negativity requirement."⟩,
    ⟨``font_needs_font_face, .spec, "Spec/Fonts", a, "-", ["fonts.FontElement#2", "element.font"],
      "A font element is valid only with a font-face child."⟩ ]

end SvgSkiaLean.Spec.Fonts.FontElement

import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Text.Positioning

/-!
  # SVG 1.1 §10.4–10.5 `text` / `tspan`: `textLength` errors, nested `textLength`, `rotate`

  * `textLength`: a negative value is an error, so no length adjustment is derived from it
    (Svg.Skia's `TryGetOwnTextLength` only accepts lengths `> 0`);
  * a `tspan` with its own `textLength` inside an ancestor with `textLength`: the ancestor's
    *other* content must be fitted to `L_ancestor - L_tspan`, so the ancestor still ends
    exactly `L_ancestor` after its start;
  * `rotate` on an ancestor: characters beyond the ancestor's list (also inside a child that
    specifies no `rotate`) use the ancestor's last number.
-/

namespace SvgSkiaLean.Spec.Text.TextElement
open SvgSkiaLean.Spec.Text.Positioning

/-- Validity of a `textLength` value: negative is an error (`none`); otherwise the target. -/
def textLengthTarget (L : Rat) : Option Rat := if L < 0 then none else some L

theorem text_length_negative_is_error (L : Rat) :
    (textLengthTarget L = none ↔ L < 0) ∧ (0 ≤ L → textLengthTarget L = some L) := by
  unfold textLengthTarget
  constructor
  · split <;> simp_all
  · intro h; have : ¬ L < 0 := by grind
    simp [this]

/-- Advance the ancestor's remaining content must occupy (§10.5 `textLength` on `tspan`). -/
def remainingAdvance (ancestorLength childLength : Rat) : Rat := ancestorLength - childLength

/-- Fitting the ancestor's other content to the remainder (here with `lengthAdjust="spacing"`)
    makes the whole ancestor exactly `L_ancestor` long, whatever the child's length. -/
theorem nested_text_length_total (others : List Rat) (La Lc : Rat) (h : others ≠ []) :
    (adjustSpacing others (remainingAdvance La Lc)).sum + Lc = La := by
  rw [text_length_spacing others _ h]; simp only [remainingAdvance]; grind

/-- An ancestor `text` with `rotate="10 20"` over five characters and a child `tspan`
    (characters 3–4) without `rotate`: the extra characters use the ancestor's last value 20,
    while a child with its own `rotate="5"` reuses 5. -/
theorem rotate_ancestor_last_value :
    rotateValue [⟨3, 5, []⟩, ⟨0, 5, [10, 20]⟩] 4 = some 20 ∧
    rotateValue [⟨3, 5, []⟩, ⟨0, 5, [10, 20]⟩] 2 = some 20 ∧
    rotateValue [⟨3, 5, [5]⟩, ⟨0, 5, [10, 20]⟩] 4 = some 5 := by
  refine ⟨?_, ?_, ?_⟩ <;> simp [rotateValue]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let a := "spec:text.html#TextElement"
  let t := "spec:text.html#TSpanElement"
  [ ⟨``text_length_negative_is_error, .spec, s, a, "-",
      ["text.TextElement#1", "text.TSpanElement#4", "attribute.textLength"],
      "textLength: a negative value is an error and yields no length adjustment."⟩,
    ⟨``nested_text_length_total, .spec, s, t, "-", ["text.TSpanElement#3", "attribute.textLength"],
      "Nested textLength: other ancestor content fills L_ancestor - L_tspan."⟩,
    ⟨``rotate_ancestor_last_value, .spec, s, t, "-",
      ["text.TSpanElement#2", "text.TSpanElement#5", "attribute.rotate"],
      "rotate: characters past an ancestor's list use its last number."⟩ ]

end SvgSkiaLean.Spec.Text.TextElement

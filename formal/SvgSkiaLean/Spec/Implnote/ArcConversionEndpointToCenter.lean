import SvgSkiaLean.Spec.Implnote.ArcConversion

/-!
  # SVG 1.1 §F.6.5 Conversion from endpoint to center parameterization: primed values

  The primed coordinates are intermediate values: the endpoints expressed in a frame translated
  to the chord midpoint and rotated by `-φ`. Mapping them back (rotate by `φ`, translate by the
  midpoint) recovers the original endpoints, which is how step 3 turns the primed center
  `(cx', cy')` into the required `(cx, cy)`.
-/

namespace SvgSkiaLean.Spec.Implnote.ArcConversionEndpointToCenter

open SvgSkiaLean.Spec.Implnote.ArcConversion

/-- Step 3 map from the primed frame back to user space. -/
def unprime (c s x1 y1 x2 y2 : Rat) (p : Rat × Rat) : Rat × Rat :=
  (c * p.1 - s * p.2 + (x1 + x2) / 2, s * p.1 + c * p.2 + (y1 + y2) / 2)

theorem primed_values_are_intermediate {c s : Rat} (h : c * c + s * s = 1) (x1 y1 x2 y2 : Rat) :
    unprime c s x1 y1 x2 y2 (primed c s x1 y1 x2 y2) = (x1, y1) ∧
    unprime c s x1 y1 x2 y2 (-(primed c s x1 y1 x2 y2).1, -(primed c s x1 y1 x2 y2).2) = (x2, y2) ∧
    unprime c s x1 y1 x2 y2 (0, 0) = ((x1 + x2) / 2, (y1 + y2) / 2) := by
  simp only [unprime, primed, Prod.mk.injEq]
  refine ⟨⟨?_, ?_⟩, ⟨?_, ?_⟩, ⟨?_, ?_⟩⟩ <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``primed_values_are_intermediate, .spec, "Spec/Implnote",
      "spec:implnote.html#ArcConversionEndpointToCenter", "-",
      ["implnote.ArcConversionEndpointToCenter#1"],
      "Primed values are endpoint coordinates in the midpoint frame; step 3 maps them back."⟩ ]

end SvgSkiaLean.Spec.Implnote.ArcConversionEndpointToCenter

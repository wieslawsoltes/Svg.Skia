import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.15 `feDisplacementMap`: the `in` image keeps its colour space

  `color-interpolation-filters` applies to `in2` (the displacement map) only; `in` pixels are
  moved, never recomputed. Any colour-space round trip `fromSpace ∘ toSpace = id` applied
  around the move (as Svg.Skia does when it converts `in` to the primitive's space and back)
  therefore leaves the result identical to moving the pixels in their own space.
-/

namespace SvgSkiaLean.Spec.Filters.FeDisplacementMapElement

/-- Displaced image: each output pixel copies the input pixel at the displaced position. -/
def displace {P C : Type} (img : P → C) (offset : P → P) (p : P) : C := img (offset p)

theorem in_keeps_color_space {P C : Type} (img : P → C) (offset : P → P)
    (toSpace fromSpace : C → C) (h : ∀ c, fromSpace (toSpace c) = c) (p : P) :
    fromSpace (displace (fun q => toSpace (img q)) offset p) = displace img offset p := by
  simp [displace, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``in_keeps_color_space, .spec, "Spec/Filters", "spec:filters.html#feDisplacementMapElement", "-",
      ["filters.feDisplacementMapElement#1"],
      "feDisplacementMap moves in pixels without recomputing their colours."⟩ ]

end SvgSkiaLean.Spec.Filters.FeDisplacementMapElement

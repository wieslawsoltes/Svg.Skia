import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.25 `feTurbulence`: `baseFrequency` and `seed`

  A negative base frequency is an error (Svg.Skia: `CreateTurbulence` returns no filter). The
  seed is truncated towards zero before it reaches the noise set-up (Skia:
  `SkScalarTruncToInt`), not rounded.
-/

namespace SvgSkiaLean.Spec.Filters.FeTurbulenceElement

def baseFrequencyValid (fx fy : Rat) : Bool := decide (0 ≤ fx) && decide (0 ≤ fy)

def truncSeed (s : Rat) : Int := if 0 ≤ s then s.floor else -((-s).floor)

theorem turbulence_attribute_rules :
    baseFrequencyValid (-1 / 10) (1 / 10) = false ∧ baseFrequencyValid 0 (1 / 20) = true ∧
    truncSeed (27 / 10) = 2 ∧ truncSeed (-27 / 10) = -2 ∧ truncSeed 5 = 5 ∧
    truncSeed (99 / 100) = 0 := by decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let a := "spec:filters.html#feTurbulenceElement"
  [ ⟨``turbulence_attribute_rules, .spec, s, a, "-",
      ["filters.feTurbulenceElement#1", "filters.feTurbulenceElement#2", "attribute.seed",
       "attribute.baseFrequency"],
      "Negative baseFrequency is an error; seed is truncated towards zero."⟩ ]

end SvgSkiaLean.Spec.Filters.FeTurbulenceElement

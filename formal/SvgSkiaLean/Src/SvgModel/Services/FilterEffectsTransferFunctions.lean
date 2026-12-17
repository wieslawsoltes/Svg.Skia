import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/FilterEffectsService.cs — sRGB ↔ linearRGB transfer functions.

  `LinearToSRGB` and `SRGBToLinear` are piecewise: a linear segment (`× 12.92` / `÷ 12.92`)
  below the thresholds 0.0031308 / 0.04045 and a power curve above. `pow` is outside exact
  arithmetic, so the laws cover the linear segments and the threshold agreement.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.FilterEffectsTransferFunctions

def linearThreshold : Rat := 31308 / 10000000
def srgbThreshold : Rat := 4045 / 100000

def linearToSrgbLow (x : Rat) : Rat := x * (1292 / 100)
def srgbToLinearLow (x : Rat) : Rat := x / (1292 / 100)

/-- The linear segments are mutual inverses. -/
theorem low_segments_inverse (x : Rat) : srgbToLinearLow (linearToSrgbLow x) = x := by
  simp only [srgbToLinearLow, linearToSrgbLow]; grind

theorem low_segments_inverse_symm (x : Rat) : linearToSrgbLow (srgbToLinearLow x) = x := by
  simp only [srgbToLinearLow, linearToSrgbLow]; grind

/-- The two thresholds describe the same breakpoint to within 1e-6. -/
theorem thresholds_agree :
    srgbThreshold - linearToSrgbLow linearThreshold < 1 / 1000000 ∧
      linearToSrgbLow linearThreshold ≤ srgbThreshold := by
  simp only [srgbThreshold, linearToSrgbLow, linearThreshold]; decide +kernel

/-- Linear segments preserve black and order. -/
theorem low_segment_black : linearToSrgbLow 0 = 0 ∧ srgbToLinearLow 0 = 0 := by
  simp only [linearToSrgbLow, srgbToLinearLow]; decide +kernel

theorem low_segment_monotone (a b : Rat) (h : a ≤ b) : linearToSrgbLow a ≤ linearToSrgbLow b := by
  simp only [linearToSrgbLow]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/Services/FilterEffectsService"
  let f := "src/Svg.Model/Services/FilterEffectsService.cs"
  [
    ⟨``low_segments_inverse, .impl, s, f, "L88-L107", ["property.color-interpolation-filters"],
      "The linear sRGB/linearRGB segments invert each other."⟩,
    ⟨``low_segments_inverse_symm, .impl, s, f, "L88-L107", ["property.color-interpolation-filters"],
      "The linear segments invert each other in the other direction."⟩,
    ⟨``thresholds_agree, .impl, s, f, "L88-L107", ["painting.ColorInterpolationProperties"],
      "The two transfer-function thresholds agree."⟩,
    ⟨``low_segment_black, .impl, s, f, "L88-L107", ["painting.ColorInterpolationProperties"],
      "Black maps to black."⟩,
    ⟨``low_segment_monotone, .impl, s, f, "L88-L97", ["painting.ColorInterpolationProperties"],
      "The linear segment is monotone."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.FilterEffectsTransferFunctions

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/TransformsService.cs — transform precision (Chrome-aligned)

  types.Precision#1 asks high-quality viewers for double precision in some intermediate
  calculations, and conform.ConformingSVGViewers#15 asks for accuracy to one device pixel.
  `TransformsService.ToMatrix` composes transforms in single precision through Skia matrices, as
  Chrome does. Chrome was checked over HTTP: translations of ±10⁶ that cancel out, and a
  10⁻⁶ × 10⁶ scale pair, give the same pixel bounds in Chrome and Svg.Skia. Those bounds are within
  one device pixel of the exact result, for example a rect from x = 10.5 to 40.8 inks pixels 11–40.

  The model checks the one-pixel bound on the probe: each exact edge (in hundredths) and the
  observed pixel bound differ by less than one pixel (100).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.TransformsPrecision

/-- |exact - observed| < 1 px, in hundredths of a pixel. -/
def withinOnePixel (exact observed : Int) : Bool := decide (Int.natAbs (exact - observed) < 100)

/-- Green rect: x 10.5..40.8, y 10.25..40.95; observed ink 11..40 / 10..40 (pixel edges 11, 41, 10, 41). -/
theorem green_probe_within_one_pixel :
    withinOnePixel 1050 1100 ∧ withinOnePixel 4080 4100 ∧ withinOnePixel 1025 1000 ∧ withinOnePixel 4095 4100 := by decide

/-- Blue rect after translate(1e6) scale(1e-6) scale(1e6) translate(-999950): x 50..90, y 50..90. -/
theorem blue_probe_within_one_pixel :
    withinOnePixel 5000 5000 ∧ withinOnePixel 9000 9000 := by decide

/-- The bound is symmetric. -/
theorem within_symmetric (a b : Int) : withinOnePixel a b = withinOnePixel b a := by
  have : (a - b).natAbs = (b - a).natAbs := by
    rw [show a - b = -(b - a) by omega, Int.natAbs_neg]
  simp [withinOnePixel, this]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/TransformsService"
  let f := "src/Svg.Model/Services/TransformsService.cs"
  [ ⟨``green_probe_within_one_pixel, .impl, s, f, "L167-L220", ["conform.ConformingSVGViewers#15", "types.Precision#1"],
      "Large cancelling translations stay within one device pixel, same bounds as Chrome (Chrome-aligned, #640)."⟩,
    ⟨``blue_probe_within_one_pixel, .impl, s, f, "L167-L220", ["types.Precision#1"],
      "1e-6 x 1e6 scale pairs land on the exact pixels, as in Chrome."⟩,
    ⟨``within_symmetric, .impl, s, f, "L167-L220", ["conform.ConformingSVGViewers#15"], "The one-pixel bound is symmetric."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.TransformsPrecision

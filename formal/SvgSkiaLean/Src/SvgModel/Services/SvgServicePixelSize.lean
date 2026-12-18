import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgModel.Services.TransformsServiceUnits

/-!
  # src/Svg.Model/Services/SvgService.cs — the static constructor (`SvgDocument.PointsPerInch = 96`)

  SVG 1.1 §7.3 / CSS2 §4.3.2: the size of the `px` unit is the CSS reference pixel, 1/96 inch, so
  `1in = 96px`, `1pt = 4/3 px`, `1pc = 16px`, `1cm = 96/2.54 px`.

  `SvgService`'s static constructor fixes `SvgDocument.PointsPerInch = 96`, which
  `TransformsService.ToDeviceValue` uses as `ppi` for every absolute unit (see
  `TransformsServiceUnits.toDevice`).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServicePixelSize

open SvgSkiaLean.Src.SvgModel.Services.TransformsServiceUnits

/-- `SvgDocument.PointsPerInch` as set by `SvgService`. -/
def pointsPerInch : Rat := 96

/-- With the 96-ppi setting, absolute units have their CSS2 sizes in px. -/
theorem css_reference_pixel :
    toDevice pointsPerInch .inch 1 = 96 ∧ toDevice pointsPerInch .pt 3 = 4 ∧
    toDevice pointsPerInch .pc 1 = 16 ∧ toDevice pointsPerInch .px 1 = 1 ∧
    toDevice pointsPerInch .user 1 = toDevice pointsPerInch .px 1 := by
  simp only [toDevice, pointsPerInch]; refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``css_reference_pixel, .impl, "Svg.Model/SvgService", "src/Svg.Model/Services/SvgService.cs",
      "L169-L173",
      ["coords.InitialCoordinateSystem#1", "coords.InitialCoordinateSystem#2", "coords.Units"],
      "The px unit is the CSS2 reference pixel (96 per inch)."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServicePixelSize

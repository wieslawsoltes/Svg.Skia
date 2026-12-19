import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/PaintingService.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingServiceDepth

inductive Interp | auto | srgb | linearRgb | other deriving DecidableEq

/-- `GetColorInterpolation`: only `linearRGB` interpolates in linear space; `auto` and unknown
    values use sRGB (SVG 1.1 `color-interpolation` initial value). -/
def colorInterpolation : Interp → Interp
  | .linearRgb => .linearRgb
  | _ => .srgb

theorem color_interpolation_spec (i : Interp) :
    colorInterpolation i = (if i = .linearRgb then .linearRgb else .srgb) ∧
    colorInterpolation (colorInterpolation i) = colorInterpolation i := by
  cases i <;> simp [colorInterpolation]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService"
  let f := "src/Svg.Model/Services/PaintingService.cs"
  [ ⟨``color_interpolation_spec, .impl, s, f, "L238-L247", [], "Only linearRGB interpolates linearly; auto and unknown values use sRGB."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingServiceDepth

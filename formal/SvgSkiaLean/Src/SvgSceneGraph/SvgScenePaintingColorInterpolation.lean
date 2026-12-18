import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.cs — gradient `color-interpolation`

  SVG 1.1 §11.7.1: `color-interpolation` on a gradient element selects the colour space in which
  the gradient's colours are interpolated: `sRGB` (and `auto`) in sRGB, `linearRGB` in the
  linearised RGB space.

  `GetColorInterpolation` maps `auto`/`sRGB`/unknown to `sRGB` and `linearRGB` to `linearRGB`.
  `TryApplyPaintServer` reads it from the *gradient server* (`svgLinearGradientServer`,
  `svgRadialGradientServer`) and picks `SKColorSpace.SrgbLinear` or `SKColorSpace.Srgb` for the
  shader; `CreateGradientStopColor` converts every stop colour with `ToLinear` (the sRGB transfer
  function `FilterEffectsService.SRGBToLinear`) exactly when the space is linear. The shader then
  interpolates the stop values linearly in that tagged space (`SkiaModel` passes `Settings.Srgb`
  or `Settings.SrgbLinear` to `SKShader.CreateLinearGradient`/`CreateTwoPointConicalGradient`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingColorInterpolation

/-- `SvgColourInterpolation` (`other` covers `inherit` and out-of-range values). -/
inductive ColourInterpolation | auto | sRGB | linearRGB | other
  deriving DecidableEq, Repr

/-- `SvgScenePaintingService.GetColorInterpolation`. -/
def getColorInterpolation : ColourInterpolation → ColourInterpolation
  | .auto => .sRGB
  | .linearRGB => .linearRGB
  | _ => .sRGB

inductive ColorSpace | srgb | srgbLinear
  deriving DecidableEq, Repr

/-- `isLinearRgb ? SKColorSpace.SrgbLinear : SKColorSpace.Srgb`. -/
def shaderSpace (ci : ColourInterpolation) : ColorSpace :=
  if getColorInterpolation ci = .linearRGB then .srgbLinear else .srgb

/-- `CreateGradientStopColor`: `isLinearRgb ? ToLinear(stopColor) : stopColor`. -/
def stopColor {C : Type} (toLinear : C → C) (ci : ColourInterpolation) (c : C) : C :=
  if getColorInterpolation ci = .linearRGB then toLinear c else c

/-- The gradient shader: its interpolation space and the stop values it interpolates. -/
def gradient {C : Type} (toLinear : C → C) (ci : ColourInterpolation) (stops : List C) :
    ColorSpace × List C :=
  (shaderSpace ci, stops.map (stopColor toLinear ci))

/-- `sRGB` and `auto`: the stop colours are interpolated unchanged, in sRGB. -/
theorem srgb_interpolates_in_srgb {C : Type} (toLinear : C → C) (stops : List C)
    (ci : ColourInterpolation) (h : ci ≠ .linearRGB) :
    gradient toLinear ci stops = (.srgb, stops) := by
  have h1 : stopColor toLinear ci = id := by
    funext c; cases ci <;> simp_all [stopColor, getColorInterpolation]
  have h2 : shaderSpace ci = .srgb := by cases ci <;> simp_all [shaderSpace, getColorInterpolation]
  simp [gradient, h1, h2]

/-- `linearRGB`: every stop is linearised and the shader interpolates in linear sRGB. -/
theorem linear_rgb_interpolates_linearised {C : Type} (toLinear : C → C) (stops : List C) :
    gradient toLinear .linearRGB stops = (.srgbLinear, stops.map toLinear) := by
  simp [gradient, shaderSpace, stopColor, getColorInterpolation]

/-- The stop conversion and the shader space always agree (no mixed-space gradient). -/
theorem stops_match_space {C : Type} (toLinear : C → C) (ci : ColourInterpolation) (c : C) :
    (shaderSpace ci = .srgbLinear ∧ stopColor toLinear ci c = toLinear c) ∨
    (shaderSpace ci = .srgb ∧ stopColor toLinear ci c = c) := by
  cases ci <;> simp [shaderSpace, stopColor, getColorInterpolation]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  [ ⟨``srgb_interpolates_in_srgb, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L458-L508",
      ["painting.ColorInterpolationProperties#1", "property.color-interpolation"],
      "color-interpolation sRGB/auto: gradient stops are interpolated unchanged in sRGB."⟩,
    ⟨``linear_rgb_interpolates_linearised, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs", "L444-L454",
      ["painting.ColorInterpolationProperties#2", "property.color-interpolation"],
      "color-interpolation linearRGB: stops are linearised and interpolated in linear sRGB."⟩,
    ⟨``stops_match_space, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs", "L172-L180", ["painting.ColorInterpolationProperties"],
      "Stop conversion and shader colour space always agree."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingColorInterpolation

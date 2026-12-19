import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs — quantified laws

  Filter primitives resolve `color-interpolation-filters` to a concrete colour space.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart01Depth

inductive ColourInterpolation | auto | sRGB | linearRGB | inherit
  deriving DecidableEq

/-- `GetColorInterpolationFilters`: `auto` (and anything unknown) means linearRGB. -/
def colorInterpolationFilters : ColourInterpolation → ColourInterpolation
  | .sRGB => .sRGB
  | _ => .linearRGB

/-- The result is always a concrete space, sRGB exactly when requested, and resolving twice
    changes nothing. -/
theorem color_interpolation_filters_concrete (c : ColourInterpolation) :
    (colorInterpolationFilters c = .sRGB ∨ colorInterpolationFilters c = .linearRGB) ∧
    (colorInterpolationFilters c = .sRGB ↔ c = .sRGB) ∧
    colorInterpolationFilters (colorInterpolationFilters c) = colorInterpolationFilters c := by
  cases c <;> simp [colorInterpolationFilters]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext.Part01"
  let f := "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs"
  [ ⟨``color_interpolation_filters_concrete, .impl, s, f, "L446-L456", [], "color-interpolation-filters resolves to sRGB only when requested, otherwise linearRGB."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart01Depth

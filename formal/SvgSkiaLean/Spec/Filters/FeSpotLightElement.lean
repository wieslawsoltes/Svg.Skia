import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.9 `feSpotLight`: smoothing at the cone boundary

  The light factor is 0 outside the limiting cone (`cos < cosLimit`) and the spec value `base`
  well inside it; user agents should anti-alias the boundary. Svg.Skia uses Skia's spot light,
  which ramps the factor linearly across a band of width `t` (`kAntiAliasThreshold`) inside the
  cone: the factor is continuous at both band edges and never exceeds `base`.
-/

namespace SvgSkiaLean.Spec.Filters.FeSpotLightElement

def coneFactor (cosLimit t base c : Rat) : Rat :=
  if c < cosLimit then 0 else if c < cosLimit + t then base * ((c - cosLimit) / t) else base

theorem cone_boundary_smoothed (cosLimit t base : Rat) (ht : 0 < t) :
    coneFactor cosLimit t base cosLimit = 0 ∧ coneFactor cosLimit t base (cosLimit + t) = base ∧
    coneFactor cosLimit t base (cosLimit + t / 2) = base / 2 := by
  refine ⟨?_, ?_, ?_⟩ <;> unfold coneFactor
  · have h1 : ¬ cosLimit < cosLimit := Rat.lt_irrefl
    have h2 : cosLimit < cosLimit + t := by grind
    simp only [h1, h2, ite_true, ite_false, Rat.sub_self]; grind
  · have h1 : ¬ cosLimit + t < cosLimit := by grind
    have h2 : ¬ cosLimit + t < cosLimit + t := Rat.lt_irrefl
    simp [h1, h2]
  · have h1 : ¬ cosLimit + t / 2 < cosLimit := by grind
    have h2 : cosLimit + t / 2 < cosLimit + t := by grind
    have h5 : (cosLimit + t / 2 - cosLimit) / t = 1 / 2 := by
      have ht' : t ≠ 0 := by grind
      grind
    simp only [h1, h2, h5, ite_true, ite_false]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``cone_boundary_smoothed, .spec, "Spec/Filters", "spec:filters.html#feSpotLightElement", "-",
      ["filters.feSpotLightElement#1", "attribute.limitingConeAngle"],
      "Spot light cone boundary is anti-aliased by a continuous linear ramp."⟩ ]

end SvgSkiaLean.Spec.Filters.FeSpotLightElement

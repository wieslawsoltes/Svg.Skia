import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part05.cs — non-interpolable `d` switches discretely (Chrome-aligned)

  SVG 1.1 8.3.1 (paths.PathElement#1) calls an animation between path data with different
  command lists an error. SVG 2 and Chrome, checked over HTTP, switch discretely at the half-way
  point instead: width 10 at 40%, 100 at 60%. `ResolveNonInterpolableFallbackValue` returns `to`
  once the local progress reaches 0.5. Malformed path values still disable the animation
  (`SvgAnimationValueLegality.path_needs_moveto`).
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationPathDiscreteFallback

/-- `ResolveNonInterpolableFallbackValue`, progress as a percentage. -/
def fallback (fromV toV : String) (progressPct : Nat) : String := if progressPct ≥ 50 then toV else fromV

theorem before_half_keeps_from (f t : String) (p : Nat) (h : p < 50) : fallback f t p = f := by
  simp [fallback]; omega

theorem from_half_takes_to (f t : String) (p : Nat) (h : 50 ≤ p) : fallback f t p = t := by
  simp [fallback, h]

/-- Chrome's observation: 40% shows the first path, 60% the second. -/
theorem chrome_samples : fallback "M0 0 L10 0" "M0 0 L100 0 Q100 20 100 20" 40 = "M0 0 L10 0" ∧
    fallback "M0 0 L10 0" "M0 0 L100 0 Q100 20 100 20" 60 = "M0 0 L100 0 Q100 20 100 20" := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part05.cs"
  let r := ["paths.PathElement#1"]
  [ ⟨``before_half_keeps_from, .impl, s, f, "L145-L148", r, "Before 50% the first path data shows (Chrome-aligned, #621)."⟩,
    ⟨``from_half_takes_to, .impl, s, f, "L145-L148", r, "From 50% the second path data shows (Chrome-aligned, #621)."⟩,
    ⟨``chrome_samples, .impl, s, f, "L145-L148", r, "Matches Chrome at 40% and 60%."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationPathDiscreteFallback

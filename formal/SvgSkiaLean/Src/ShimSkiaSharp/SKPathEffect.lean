import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKPathEffect.cs — `CreateDash(intervals, phase)`.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKPathEffect

/-- Skia requires an even, positive-sum interval list; SVG repeats odd-length dash arrays. -/
def svgDashToSkia (xs : List Nat) : List Nat := if xs.length % 2 = 1 then xs ++ xs else xs

theorem svg_dash_to_skia_even (xs : List Nat) : (svgDashToSkia xs).length % 2 = 0 := by
  unfold svgDashToSkia; split <;> (try simp only [List.length_append]) <;> omega

/-- The dash period is preserved up to doubling: sum doubles for odd lists. -/
theorem svg_dash_period (xs : List Nat) :
    (svgDashToSkia xs).sum = if xs.length % 2 = 1 then 2 * xs.sum else xs.sum := by
  unfold svgDashToSkia; split <;> simp [List.sum_append]; omega

/-- Phase is periodic modulo the pattern length. -/
theorem dash_phase_periodic (phase period k : Nat) (_h : 0 < period) :
    (phase + k * period) % period = phase % period := by
  simp [Nat.add_mul_mod_self_right]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKPathEffect"
  [
    ⟨``svg_dash_to_skia_even, .impl, s, "src/ShimSkiaSharp/SKPathEffect.cs", "L9-L40", ["painting.StrokeDasharrayProperty", "property.stroke-dasharray"],
      "Odd SVG dash arrays are repeated to an even Skia interval list."⟩,
    ⟨``svg_dash_period, .impl, s, "src/ShimSkiaSharp/SKPathEffect.cs", "L9-L40", ["painting.StrokeDasharrayProperty"],
      "Repeating an odd dash array doubles the period."⟩,
    ⟨``dash_phase_periodic, .impl, s, "src/ShimSkiaSharp/SKPathEffect.cs", "L9-L40", ["painting.StrokeDashoffsetProperty", "property.stroke-dashoffset"],
      "Dash phase is periodic in the pattern length."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKPathEffect

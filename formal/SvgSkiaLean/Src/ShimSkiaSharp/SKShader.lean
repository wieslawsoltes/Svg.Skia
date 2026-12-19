import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/ShimSkiaSharp/SKShader.cs — gradient/picture/noise shader records.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKShader

open SvgSkiaLean.Core.Models.Rat

/-- Gradient stop positions passed as `colorPos` must be non-decreasing in `[0,1]`; SVG clamps each
    offset to `[0,1]` and to at least the previous offset. -/
def normalizeStops : Rat → List Rat → List Rat
  | _, [] => []
  | prev, x :: xs => let y := rmax prev (clamp 0 1 x); y :: normalizeStops y xs

theorem normalize_stops_ge_prev (prev : Rat) (xs : List Rat) : ∀ y ∈ normalizeStops prev xs, prev ≤ y := by
  induction xs generalizing prev with
  | nil => simp [normalizeStops]
  | cons x xs ih =>
      intro y hy
      simp only [normalizeStops, List.mem_cons] at hy
      rcases hy with rfl | hy
      · exact le_rmax_left _ _
      · exact Rat.le_trans (le_rmax_left _ _) (ih _ y hy)

theorem normalize_stops_length (prev : Rat) (xs : List Rat) : (normalizeStops prev xs).length = xs.length := by
  induction xs generalizing prev with
  | nil => rfl
  | cons x xs ih => simp [normalizeStops, ih]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKShader"
  [
    ⟨``normalize_stops_ge_prev, .impl, s, "src/ShimSkiaSharp/SKShader.cs", "L12-L85", ["pservers.GradientStops", "element.stop", "attribute.offset"],
      "Normalised gradient stops are monotone (>= previous)."⟩,
    ⟨``normalize_stops_length, .impl, s, "src/ShimSkiaSharp/SKShader.cs", "L12-L85", ["pservers.GradientStops"],
      "Stop normalisation keeps one position per color."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKShader

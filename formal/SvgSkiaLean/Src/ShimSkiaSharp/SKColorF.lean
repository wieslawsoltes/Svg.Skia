import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Color

/-!
  # src/ShimSkiaSharp/SKColorF.cs

  `implicit operator SKColor(SKColorF)` computes `(byte)(channel * 255.0f)`: truncation toward
  zero, no rounding and no clamping. We prove the truncation bias (DEFECT: 0.5 → 127, a
  rounding conversion gives 128) and that in-range values stay in byte range.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKColorF
open SvgSkiaLean.Core.Models.Color

/-- `(byte)(v * 255f)` for in-range `v` (truncation of a non-negative value = floor). -/
def truncByte (v : Rat) : Int := (v * 255).floor

/-- Round-to-nearest conversion used by CSS/Skia (`SkScalarRoundToInt`). -/
def roundByte (v : Rat) : Int := (v * 255 + 1 / 2).floor

theorem floor_eq_of_bounds {x : Rat} {n : Int} (h1 : (n : Rat) ≤ x) (h2 : x < (n : Rat) + 1) :
    x.floor = n := by
  have a : n ≤ x.floor := Rat.le_floor_iff.mpr h1
  have b : x.floor < n + 1 := by
    rw [Rat.floor_lt_iff]; push_cast; exact h2
  omega

/-- DEFECT: truncation is biased; mid-grey `0.5` becomes 127 instead of 128. -/
theorem trunc_vs_round_counterexample : truncByte (1 / 2) = 127 ∧ roundByte (1 / 2) = 128 := by
  unfold truncByte roundByte
  constructor
  · apply floor_eq_of_bounds <;> push_cast <;> grind
  · apply floor_eq_of_bounds <;> push_cast <;> grind

/-- In-range inputs produce byte-range outputs (`0 ≤ v ≤ 1 ⇒ 0 ≤ trunc ≤ 255`). -/
theorem trunc_in_byte_range {v : Rat} (h : InUnit v) : 0 ≤ truncByte v ∧ truncByte v ≤ 255 := by
  obtain ⟨h0, h1⟩ := h
  unfold truncByte
  constructor
  · rw [Rat.le_floor_iff]; grind
  · have := Rat.floor_le (v * 255)
    have : ((v * 255).floor : Rat) ≤ 255 := by grind
    have h256 : (v * 255).floor < ((256 : Int)) := by rw [Rat.floor_lt_iff]; grind
    omega

/-- Truncation error is in `[0, 1)` (always rounds down, never up). -/
theorem trunc_error_bounds (v : Rat) :
    (truncByte v : Rat) ≤ v * 255 ∧ v * 255 < (truncByte v : Rat) + 1 := by
  unfold truncByte
  exact ⟨Rat.floor_le _, by have := Rat.lt_floor_add_one (v * 255); grind⟩

/-- Exact round trip for byte-valued channels: `c / 255 * 255 = c`, so truncation returns `c`
    *in exact arithmetic*; float rounding of `c * (1/255f) * 255f` can still drop to `c - 1`
    (checked by the C# conformance replay). -/
theorem exact_round_trip (c : Fin 256) : truncByte (unit8 c) = c.val := by
  unfold truncByte unit8
  rw [Rat.div_mul_cancel (by decide)]
  exact Rat.floor_intCast (c.val : Int) |>.trans (by simp)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKColorF"
  let f := "src/ShimSkiaSharp/SKColorF.cs"
  [ ⟨``trunc_vs_round_counterexample, .impl, s, f, "L26-L33", ["color.ColorIntroduction"],
      "DEFECT: SKColorF -> SKColor truncates (0.5 -> 127) instead of rounding (128)."⟩,
    ⟨``trunc_in_byte_range, .impl, s, f, "L26-L33", [], "In-range channels convert within [0,255]."⟩,
    ⟨``trunc_error_bounds, .impl, s, f, "L26-L33", [], "Truncation error lies in [0,1)."⟩,
    ⟨``exact_round_trip, .impl, s, f, "L26-L33", [], "Byte -> unit -> byte round trip is exact in exact arithmetic."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKColorF

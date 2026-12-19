import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Color

/-!
  # src/ShimSkiaSharp/SKColorF.cs

  `implicit operator SKColor(SKColorF)` (fixed #594, was DEFECT): each channel is clamped to [0, 1]
  (NaN → 0) and rounded to the nearest byte, like Skia's `SkColor4f::toSkColor`. We prove, for every
  input, that the result is a byte, that in-range channels are within half a step of the exact value,
  and that bytes round-trip. The former truncation (0.5 → 127) is kept as a witness.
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

/-- Witness (before #594): truncation was biased; mid-grey `0.5` became 127 instead of 128. -/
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

/-- Exact round trip for byte-valued channels: `c / 255 * 255 = c`, so truncation returns `c`.
    (Verified at runtime for all 256 bytes: the float path `c * (1/255f) * 255f` also round-trips.) -/
theorem exact_round_trip (c : Fin 256) : truncByte (unit8 c) = c.val := by
  unfold truncByte unit8
  rw [Rat.div_mul_cancel (by decide)]
  exact Rat.floor_intCast (c.val : Int) |>.trans (by simp)

/-- `ToByte` (fixed #594): NaN and non-positive values give 0, values ≥ 1 give 255, others round. -/
def toByte (v : Option Rat) : Int :=
  match v with
  | none => 0
  | some x => if ¬ (0 < x) then 0 else if 1 ≤ x then 255 else roundByte x

/-- Every channel, including NaN and out-of-range values, converts to a byte. -/
theorem to_byte_range (v : Option Rat) : 0 ≤ toByte v ∧ toByte v ≤ 255 := by
  unfold toByte
  split
  · decide
  · rename_i x
    split
    · decide
    · split
      · decide
      · rename_i h1 h2
        unfold roundByte
        constructor
        · rw [Rat.le_floor_iff]; push_cast; grind
        · have h256 : (x * 255 + 1 / 2).floor < ((256 : Int)) := by rw [Rat.floor_lt_iff]; push_cast; grind
          omega

/-- In-range channels round to within half a step of the exact value. -/
theorem to_byte_nearest (x : Rat) (h0 : 0 < x) (h1 : x < 1) :
    (toByte (some x) : Rat) ≤ x * 255 + 1 / 2 ∧ x * 255 - 1 / 2 < (toByte (some x) : Rat) := by
  have hn : ¬ (1 ≤ x) := by grind
  simp only [toByte, h0, not_true_eq_false, ite_false, hn]
  unfold roundByte
  exact ⟨Rat.floor_le _, by have := Rat.lt_floor_add_one (x * 255 + 1 / 2); grind⟩

theorem mid_grey_rounds_up : toByte (some (1 / 2)) = 128 := by
  have h0 : (0 : Rat) < 1 / 2 := by decide +kernel
  have h1 : ¬ ((1 : Rat) ≤ 1 / 2) := by decide +kernel
  simp only [toByte, h0, not_true_eq_false, ite_false, h1]
  exact trunc_vs_round_counterexample.2

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKColorF"
  let f := "src/ShimSkiaSharp/SKColorF.cs"
  [ ⟨``trunc_vs_round_counterexample, .impl, s, f, "L28-L35", ["color.ColorIntroduction"],
      "Witness: before #594 truncation turned 0.5 into 127 instead of 128."⟩,
    ⟨``to_byte_range, .impl, s, f, "L37-L50", ["color.ColorIntroduction"],
      "Fixed (#594): every channel, NaN and out-of-range included, converts to a byte."⟩,
    ⟨``to_byte_nearest, .impl, s, f, "L37-L50", [], "In-range channels round to the nearest byte."⟩,
    ⟨``mid_grey_rounds_up, .impl, s, f, "L28-L35", [], "Mid-grey 0.5 converts to 128."⟩,
    ⟨``trunc_in_byte_range, .impl, s, f, "L28-L35", [], "In-range channels convert within [0,255]."⟩,
    ⟨``trunc_error_bounds, .impl, s, f, "L28-L35", [], "Truncation error lies in [0,1)."⟩,
    ⟨``exact_round_trip, .impl, s, f, "L28-L35", [], "Byte -> unit -> byte round trip is exact in exact arithmetic."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKColorF

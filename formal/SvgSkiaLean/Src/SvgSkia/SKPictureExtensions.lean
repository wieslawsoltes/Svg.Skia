import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.Skia/SKPictureExtensions.cs — rasterisation scales and memory budget.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKPictureExtensions

open SvgSkiaLean.Core.Models.Rat

/-- `GetRasterRenderScale(scale, oversample)`: downscaled targets are rendered at
    `min(scale·oversample, 1)`; scales ≥ 1 are used as is. -/
def renderScale (scale oversample : Rat) : Rat :=
  if 1 ≤ scale then scale else if scale * oversample < 1 then scale * oversample else 1

/-- Render scale is never below the target scale (supersample-then-downsample, never upsample). -/
theorem render_scale_ge_target {scale o : Rat} (hs : 0 ≤ scale) (ho : 1 ≤ o) : scale ≤ renderScale scale o := by
  unfold renderScale
  split
  · exact Rat.le_refl
  · split
    · have := Rat.mul_le_mul_of_nonneg_left ho hs; grind
    · grind

/-- Bounded oversample `o ≤ sqrt(Max / target)` keeps the intermediate raster within budget:
    with `o² · target ≤ Max`, the render raster `(o·W)(o·H) ≤ Max`. -/
theorem bounded_oversample_within_budget {W H o M : Rat} (h : o * o * (W * H) ≤ M) :
    (o * W) * (o * H) ≤ M := by grind

/-- The budget `16·1024·1024` pixels = 64 MiB of RGBA8. -/
theorem raster_budget_bytes : (16 * 1024 * 1024 : Nat) * 4 = 64 * 1024 * 1024 := by decide

/-- MEMORY DEFECT: scales ≥ 1 skip the budget entirely; a `1000×1000` picture exported at scale
    `64` allocates `64000 × 64000` pixels (≈ 16.4 GB RGBA), `244×` the downsampling budget. -/
theorem upscale_raster_unbounded :
    (1000 * 64) * (1000 * 64) * 4 = (16384000000 : Nat) ∧ (1000 * 64) * (1000 * 64) > 244 * (16 * 1024 * 1024) := by
  decide

/-- `(int)width` truncation: positive sub-pixel widths become 0-pixel bitmaps (not rejected). -/
theorem subpixel_width_truncates_to_zero : (Int.toNat ((1 : Int) / 2)) = 0 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKPictureExtensions"
  [
    ⟨``render_scale_ge_target, .impl, s, "src/Svg.Skia/SKPictureExtensions.cs", "L281-L290", [],
      "Raster render scale never drops below the requested scale."⟩,
    ⟨``bounded_oversample_within_budget, .memory, s, "src/Svg.Skia/SKPictureExtensions.cs", "L243-L279", [],
      "Bounded oversampling keeps intermediate rasters within the pixel budget."⟩,
    ⟨``raster_budget_bytes, .memory, s, "src/Svg.Skia/SKPictureExtensions.cs", "L9-L10", [],
      "Downsample raster budget is 16 Mpx = 64 MiB RGBA."⟩,
    ⟨``upscale_raster_unbounded, .memory, s, "src/Svg.Skia/SKPictureExtensions.cs", "L47-L82", [],
      "MEMORY DEFECT: ToBitmap/ToImage upscales are not budgeted (scale 64 on 1000px -> 16.4 GB)."⟩,
    ⟨``subpixel_width_truncates_to_zero, .impl, s, "src/Svg.Skia/SKPictureExtensions.cs", "L229-L241", [],
      "Sub-pixel export sizes truncate to zero-width bitmaps."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKPictureExtensions

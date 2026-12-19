import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Painting.RenderingProperties

/-!
  # SVG 1.1 §15.17 `feImage` resampling

  When the referenced image is resampled to device space, high-quality viewers should
  interpolate (bilinear or better). Svg.Skia draws `feImage` content with
  `SKFilterQuality.High` (SvgSceneFilterContext.cs), i.e. bicubic.
-/

namespace SvgSkiaLean.Spec.Filters.FeImageElement
open SvgSkiaLean.Spec.Painting.RenderingProperties

def feImageSampling : Sampling := .bicubic

theorem fe_image_interpolates : Sampling.bilinear.rank ≤ feImageSampling.rank := by decide

/-- For every `image-rendering` value, `feImage` resampling meets the high-quality minimum
  (at least bilinear interpolation), never nearest-neighbour. -/
theorem fe_image_high_quality (v : ImageRendering) :
    (minimumSampling true v).rank ≤ feImageSampling.rank ∧ feImageSampling ≠ .nearest := by
  cases v <;> decide

/-- Bilinear interpolation of four samples (the minimum interpolation technique). -/
def interp (a b t : Rat) : Rat := a + (b - a) * t
def bilinear (a00 a10 a01 a11 tx ty : Rat) : Rat := interp (interp a00 a10 tx) (interp a01 a11 tx) ty

/-- Interpolating resampling reproduces the source pixels at grid positions and varies
  linearly in between (unlike nearest-neighbour, which jumps). -/
theorem bilinear_interpolates (a00 a10 a01 a11 tx ty : Rat) :
    bilinear a00 a10 a01 a11 0 0 = a00 ∧ bilinear a00 a10 a01 a11 1 0 = a10 ∧
    bilinear a00 a10 a01 a11 0 1 = a01 ∧ bilinear a00 a10 a01 a11 1 1 = a11 ∧
    bilinear a00 a10 a00 a10 tx ty = interp a00 a10 tx := by
  simp only [bilinear, interp]
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``fe_image_interpolates, .spec, "Spec/Filters", "spec:filters.html#feImageElement", "-",
      ["filters.feImageElement#1"],
      "feImage resampling uses at least bilinear interpolation (Svg.Skia: high quality)."⟩,
    ⟨``fe_image_high_quality, .spec, "Spec/Filters", "spec:filters.html#feImageElement", "-",
      ["filters.feImageElement#1"],
      "For every image-rendering value feImage resamples with at least bilinear interpolation."⟩,
    ⟨``bilinear_interpolates, .spec, "Spec/Filters", "spec:filters.html#feImageElement", "-",
      ["filters.feImageElement#1"],
      "Bilinear resampling reproduces grid samples and interpolates linearly between them."⟩ ]

end SvgSkiaLean.Spec.Filters.FeImageElement

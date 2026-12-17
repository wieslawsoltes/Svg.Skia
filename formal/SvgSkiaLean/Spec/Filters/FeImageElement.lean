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

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``fe_image_interpolates, .spec, "Spec/Filters", "spec:filters.html#feImageElement", "-",
      ["filters.feImageElement#1"],
      "feImage resampling uses at least bilinear interpolation (Svg.Skia: high quality)."⟩ ]

end SvgSkiaLean.Spec.Filters.FeImageElement

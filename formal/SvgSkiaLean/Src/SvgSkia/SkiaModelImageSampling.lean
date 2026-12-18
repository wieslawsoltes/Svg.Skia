import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.cs — `ToSKSamplingOptions` and the `DrawImageCanvasCommand` replay

  SVG 1.1 §11.7.5 (`image-rendering`) and the Conforming SVG Viewer rules (§G.7): raster images are
  resampled at least as well as bilinear interpolation (high-quality viewers), in a truecolor
  space.

  * `SvgSceneCompiler.CreateDirectImageModel` (src/Svg.SceneGraph/SvgSceneCompiler.cs) and the
    `feImage` raster branch (src/Svg.SceneGraph/SvgSceneFilterContext.cs) record
    `DrawImage(image, src, dest, new SKPaint { IsAntialias = true, FilterQuality = High })` with no
    explicit sampling; `image-rendering` is never read.
  * `SkiaModel` replays a `DrawImageCanvasCommand` with `Sampling ?? ToSKSamplingOptions(
    Paint?.FilterQuality ?? None)`, and `ToSKSamplingOptions(High)` is the Mitchell cubic
    resampler.
  * `SKSvg.Model` rasterises into `SKColorType.Rgba8888` bitmaps (8 bits per channel).
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelImageSampling

/-- `ShimSkiaSharp.SKFilterQuality` (+ out-of-range values). -/
inductive FilterQuality | none | low | medium | high | other
  deriving DecidableEq, Repr

/-- The SkiaSharp sampling kinds `ToSKSamplingOptions` produces. -/
inductive Sampling | nearest | linear | linearMipmap | cubicMitchell | defaultNearest
  deriving DecidableEq, Repr

/-- Resampling quality order: nearest < bilinear < bilinear+mipmaps < bicubic. -/
def rank : Sampling → Nat
  | .nearest => 0 | .defaultNearest => 0 | .linear => 1 | .linearMipmap => 2 | .cubicMitchell => 3

/-- `SkiaModel.ToSKSamplingOptions(SKFilterQuality)`. -/
def toSampling : FilterQuality → Sampling
  | .none => .nearest
  | .low => .linear
  | .medium => .linearMipmap
  | .high => .cubicMitchell
  | .other => .defaultNearest

/-- Replay of `DrawImageCanvasCommand`: explicit sampling wins, else the paint's filter quality. -/
def replaySampling (explicit : Option Sampling) (paintQuality : Option FilterQuality) : Sampling :=
  match explicit with
  | some s => s
  | none => toSampling (paintQuality.getD .none)

/-- `image-rendering` values (parsed, never read by the scene compiler). -/
inductive ImageRendering | auto | optimizeSpeed | optimizeQuality
  deriving DecidableEq, Repr

/-- The command recorded for a raster `image` / `feImage`: `FilterQuality = High`, no sampling. -/
def recordedImageDraw (_ir : ImageRendering) : Option Sampling × Option FilterQuality :=
  (none, some .high)

def imageSampling (ir : ImageRendering) : Sampling :=
  replaySampling (recordedImageDraw ir).1 (recordedImageDraw ir).2

/-- Every raster image is resampled bicubically, whatever `image-rendering` says. -/
theorem image_sampling_is_bicubic (ir : ImageRendering) : imageSampling ir = .cubicMitchell := rfl

/-- The resampler is at least bilinear (and strictly better than nearest neighbour). -/
theorem image_sampling_at_least_bilinear (ir : ImageRendering) :
    rank .linear ≤ rank (imageSampling ir) ∧ rank .nearest < rank (imageSampling ir) := by
  simp [imageSampling, recordedImageDraw, replaySampling, toSampling, rank]

/-- `ToSKSamplingOptions` is monotone in the requested filter quality. -/
theorem to_sampling_monotone :
    rank (toSampling .none) ≤ rank (toSampling .low) ∧
    rank (toSampling .low) ≤ rank (toSampling .medium) ∧
    rank (toSampling .medium) ≤ rank (toSampling .high) := by decide

/-- `SkiaSharp.SKColorType` values used for rasterisation, with their bits per channel. -/
inductive ColorType | rgba8888 | other (bitsPerChannel : Nat)

def bitsPerChannel : ColorType → Nat
  | .rgba8888 => 8
  | .other b => b

/-- `SKSvg.Save` / `TrySaveModelImage` / `TrySaveBlankModelImage`: the target bitmap colour type
    is fixed to `Rgba8888`; `SKSvgSettings.ColorType` is not consulted. -/
def exportColorType (_settingsColorType : ColorType) : ColorType := .rgba8888

/-- Raster output is truecolor (8 bits per channel, 24-bit RGB plus alpha) for any settings. -/
theorem export_is_truecolor (c : ColorType) : 3 * bitsPerChannel (exportColorType c) ≥ 24 := by
  simp [exportColorType, bitsPerChannel]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  [ ⟨``image_sampling_is_bicubic, .impl, s, "src/Svg.Skia/SkiaModel.Part02.cs", "L489-L499",
      ["painting.ImageRenderingProperty#4", "painting.ImageRenderingProperty#8",
       "conform.ConformingSVGViewers#8", "property.image-rendering", "filters.feImageElement#1"],
      "Raster images are always resampled with the Mitchell bicubic filter (quality over speed)."⟩,
    ⟨``image_sampling_at_least_bilinear, .impl, s, "src/Svg.Skia/SkiaModel.Part04.cs", "L325-L330",
      ["painting.ImageRenderingProperty#1", "painting.ImageRenderingProperty#2",
       "painting.ImageRenderingProperty#3", "painting.ImageRenderingProperty#5",
       "conform.ConformingSVGViewers#21", "render.PaintingRasterImages#1"],
      "Raster image resampling is at least bilinear (better than nearest neighbour)."⟩,
    ⟨``to_sampling_monotone, .impl, s, "src/Svg.Skia/SkiaModel.Part02.cs", "L489-L499", ["property.image-rendering"],
      "ToSKSamplingOptions is monotone in filter quality."⟩,
    ⟨``export_is_truecolor, .impl, "Svg.Skia/SKSvg.Model", "src/Svg.Skia/SKSvg.Model.Part02.cs", "L117-L162",
      ["painting.ImageRenderingProperty#9"],
      "Rasterisation targets are Rgba8888 bitmaps (truecolor), independent of settings."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelImageSampling

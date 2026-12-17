import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §11.7.2–11.7.5 Rendering hints: `color-`, `shape-`, `text-`, `image-rendering`

  Each keyword names the goal the user agent must favour. The Svg.Skia side is modelled from
  the C#: `shape-rendering` → `PaintingService.IsAntialias` (src/Svg.Model/Services/
  PaintingService.cs); images are always drawn with `SKFilterQuality.High` (bicubic, never
  below bilinear; `image-rendering` is not read, SvgSceneCompiler.cs) after decoding to 32-bit
  RGBA; text is always drawn anti-aliased with LCD and subpixel rendering
  (`PaintingService.SetPaintText`); colour operations always run at full precision
  (`color-rendering` is not read).
-/

namespace SvgSkiaLean.Spec.Painting.RenderingProperties

inductive ShapeRendering | auto | optimizeSpeed | crispEdges | geometricPrecision
  deriving DecidableEq, Repr

inductive ShapeGoal | speed | crispEdges | precision
  deriving DecidableEq, Repr

/-- Goal favoured by each keyword (`auto`: geometric precision over speed and crispness). -/
def shapeGoal : ShapeRendering → ShapeGoal
  | .auto | .geometricPrecision => .precision
  | .optimizeSpeed => .speed
  | .crispEdges => .crispEdges

/-- Svg.Skia `PaintingService.IsAntialias`. -/
def isAntialias : ShapeRendering → Bool
  | .auto | .geometricPrecision => true
  | .optimizeSpeed | .crispEdges => false

/-- Anti-aliasing serves geometric precision; aliased edges are faster and crisp. -/
def servesShapeGoal (aa : Bool) : ShapeGoal → Bool
  | .precision => aa
  | .speed | .crispEdges => !aa

theorem shape_rendering_goals (v : ShapeRendering) : servesShapeGoal (isAntialias v) (shapeGoal v) = true := by
  cases v <;> rfl

inductive Sampling | nearest | bilinear | bicubic
  deriving DecidableEq, Repr

def Sampling.rank : Sampling → Nat
  | .nearest => 0 | .bilinear => 1 | .bicubic => 2

inductive ImageRendering | auto | optimizeSpeed | optimizeQuality
  deriving DecidableEq, Repr

/-- Minimum resampling quality required by each keyword (high-quality viewers: bilinear). -/
def minimumSampling (highQualityViewer : Bool) : ImageRendering → Sampling
  | .optimizeQuality => .bilinear
  | _ => if highQualityViewer then .bilinear else .nearest

/-- Svg.Skia draws every image with `SKFilterQuality.High`. -/
def svgSkiaSampling (_ : ImageRendering) : Sampling := .bicubic

theorem image_sampling_meets_minimum (hq : Bool) (v : ImageRendering) :
    (minimumSampling hq v).rank ≤ (svgSkiaSampling v).rank ∧
    Sampling.bilinear.rank ≤ (svgSkiaSampling v).rank := by
  cases hq <;> cases v <;> decide

inductive PixelFormat | indexed8 | gray8 | rgb888 | rgba8888
  deriving DecidableEq, Repr

def PixelFormat.bits : PixelFormat → Nat
  | .indexed8 | .gray8 => 8 | .rgb888 => 24 | .rgba8888 => 32

def PixelFormat.truecolor (f : PixelFormat) : Bool := f != .indexed8 && f != .gray8 && 24 ≤ f.bits

/-- Images are decoded to 32-bit RGBA before resampling. -/
def resamplingFormat (_ : PixelFormat) : PixelFormat := .rgba8888

theorem resampling_truecolor (f : PixelFormat) : (resamplingFormat f).truecolor = true := rfl

inductive ColorRendering | auto | optimizeSpeed | optimizeQuality
  deriving DecidableEq, Repr

/-- Keywords for which quality must take precedence over speed. -/
def qualityFirst : ColorRendering → Bool
  | .auto | .optimizeQuality => true
  | .optimizeSpeed => false

inductive Precision | reduced | full
  deriving DecidableEq, Repr

/-- Svg.Skia's colour pipeline precision (independent of `color-rendering`). -/
def svgSkiaColorPrecision (_ : ColorRendering) : Precision := .full

theorem color_rendering_quality (v : ColorRendering) (h : qualityFirst v = true) :
    svgSkiaColorPrecision v = .full ∧ (v = .auto ∨ v = .optimizeQuality) := by
  refine ⟨rfl, ?_⟩; cases v <;> simp_all [qualityFirst]

inductive TextRendering | auto | optimizeSpeed | optimizeLegibility | geometricPrecision
  deriving DecidableEq, Repr

/-- Keywords for which legibility takes precedence. -/
def legibilityFirst : TextRendering → Bool
  | .auto | .optimizeLegibility => true
  | _ => false

structure TextRaster where
  antialias : Bool
  lcd : Bool
  subpixel : Bool

/-- `PaintingService.SetPaintText`: anti-aliased, LCD and subpixel text for every keyword. -/
def svgSkiaTextRaster (_ : TextRendering) : TextRaster := ⟨true, true, true⟩

theorem text_rendering_legibility (v : TextRendering) (h : legibilityFirst v = true) :
    (svgSkiaTextRaster v).antialias = true ∧ (svgSkiaTextRaster v).lcd = true ∧
    (v = .auto ∨ v = .optimizeLegibility) := by
  refine ⟨rfl, rfl, ?_⟩; cases v <;> simp_all [legibilityFirst]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let r := "spec:painting.html#RenderingProperties"
  [ ⟨``shape_rendering_goals, .spec, s, r, "-",
      ["painting.ShapeRenderingProperty#1", "painting.ShapeRenderingProperty#2",
       "painting.ShapeRenderingProperty#3", "painting.ShapeRenderingProperty#4",
       "property.shape-rendering"],
      "shape-rendering: Svg.Skia's anti-aliasing choice serves each keyword's goal."⟩,
    ⟨``image_sampling_meets_minimum, .spec, s, r, "-",
      ["render.PaintingRasterImages#1", "painting.ImageRenderingProperty#1", "painting.ImageRenderingProperty#2",
       "painting.ImageRenderingProperty#3", "painting.ImageRenderingProperty#4",
       "painting.ImageRenderingProperty#5", "painting.ImageRenderingProperty#8",
       "conform.ConformingSVGViewers#8", "conform.ConformingSVGViewers#21"],
      "Image resampling is never below the keyword's minimum (always at least bilinear)."⟩,
    ⟨``resampling_truecolor, .spec, s, r, "-", ["painting.ImageRenderingProperty#9"],
      "Resampling happens on 32-bit RGBA data, even for indexed sources."⟩,
    ⟨``color_rendering_quality, .spec, s, r, "-",
      ["painting.ColorRenderingProperty#2", "painting.ColorRenderingProperty#4",
       "property.color-rendering"],
      "color-rendering auto/optimizeQuality: colour operations run at full precision."⟩,
    ⟨``text_rendering_legibility, .spec, s, r, "-",
      ["painting.TextRenderingProperty#1", "painting.TextRenderingProperty#3",
       "property.text-rendering"],
      "text-rendering auto/optimizeLegibility: text is rendered anti-aliased with LCD text."⟩ ]

end SvgSkiaLean.Spec.Painting.RenderingProperties

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/PaintingService.cs — `IsAntialias`, `SetPaintText`

  SVG 1.1 §11.7.3–§11.7.4: `shape-rendering` and `text-rendering` are hints.

  * `IsAntialias` maps `shape-rendering` to the paint's anti-aliasing flag: `auto`,
    `geometricPrecision` (and `inherit`/unknown) keep anti-aliasing on (geometric precision),
    `optimizeSpeed` and `crispEdges` turn it off (speed, crisp pixel-aligned edges).
  * `SetPaintText` always sets `LcdRenderText = true` and `SubpixelText = true`; it never reads
    `text-rendering`. `SkiaModel.ToSKFontEdging(SKPaint)` (src/Svg.Skia/SkiaModel.cs) turns an
    anti-aliased LCD paint into `SKFontEdging.SubpixelAntialias`, the most legible edging.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingServiceRenderingHints

/-- `SvgShapeRendering` (with the `_` arm as `other`). -/
inductive ShapeRendering | inherit | auto | geometricPrecision | optimizeSpeed | crispEdges | other
  deriving DecidableEq, Repr

/-- `PaintingService.IsAntialias`. -/
def isAntialias : ShapeRendering → Bool
  | .inherit => true
  | .auto => true
  | .geometricPrecision => true
  | .optimizeSpeed => false
  | .crispEdges => false
  | .other => true

/-- `auto`: geometric precision wins over speed and crisp edges (anti-aliasing stays on). -/
theorem auto_keeps_geometric_precision : isAntialias .auto = true := rfl

/-- `geometricPrecision` always anti-aliases, and agrees with `auto`. -/
theorem geometric_precision_antialiased :
    isAntialias .geometricPrecision = true ∧ isAntialias .geometricPrecision = isAntialias .auto :=
  ⟨rfl, rfl⟩

/-- `optimizeSpeed` and `crispEdges` turn anti-aliasing off (fast, pixel-aligned edges). -/
theorem speed_and_crisp_edges_alias :
    isAntialias .optimizeSpeed = false ∧ isAntialias .crispEdges = false := ⟨rfl, rfl⟩

/-- Exactly the two speed/contrast values disable anti-aliasing. -/
theorem antialias_iff (v : ShapeRendering) :
    isAntialias v = false ↔ v = .optimizeSpeed ∨ v = .crispEdges := by
  cases v <;> simp [isAntialias]

/-- `SvgTextRendering` values. -/
inductive TextRendering | auto | optimizeSpeed | optimizeLegibility | geometricPrecision
  deriving DecidableEq, Repr

/-- Font flags written by `SetPaintText` (text-rendering is an argument that is never read). -/
structure TextPaint where
  isAntialias : Bool
  lcdRenderText : Bool
  subpixelText : Bool

/-- `SetPaintText` + `IsAntialias(svgTextBase)` for the text paint. -/
def textPaint (sr : ShapeRendering) (_tr : TextRendering) : TextPaint :=
  { isAntialias := isAntialias sr, lcdRenderText := true, subpixelText := true }

inductive Edging | alias | antialias | subpixelAntialias
  deriving DecidableEq, Repr

/-- `SkiaModel.ToSKFontEdging(SKPaint)`. -/
def toEdging (p : TextPaint) : Edging :=
  if !p.isAntialias then .alias else if p.lcdRenderText then .subpixelAntialias else .antialias

/-- For every `text-rendering` value (in particular `auto` and `optimizeLegibility`), text is
    rendered with LCD sub-pixel anti-aliasing and sub-pixel positioning, unless `shape-rendering`
    explicitly asks for aliased edges. -/
theorem text_uses_subpixel_antialias (sr : ShapeRendering) (tr : TextRendering)
    (h : isAntialias sr = true) :
    toEdging (textPaint sr tr) = .subpixelAntialias ∧ (textPaint sr tr).subpixelText = true := by
  simp [toEdging, textPaint, h]

/-- `text-rendering` never changes the text paint. -/
theorem text_rendering_not_read (sr : ShapeRendering) (a b : TextRendering) :
    textPaint sr a = textPaint sr b := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService"
  [ ⟨``auto_keeps_geometric_precision, .impl, s, "src/Svg.Model/Services/PaintingService.Part01.cs", "L263-L274",
      ["painting.ShapeRenderingProperty#1", "property.shape-rendering"],
      "shape-rendering:auto keeps anti-aliasing on (geometric precision over speed and crisp edges)."⟩,
    ⟨``geometric_precision_antialiased, .impl, s, "src/Svg.Model/Services/PaintingService.Part01.cs", "L263-L274",
      ["painting.ShapeRenderingProperty#4"],
      "shape-rendering:geometricPrecision always anti-aliases."⟩,
    ⟨``speed_and_crisp_edges_alias, .impl, s, "src/Svg.Model/Services/PaintingService.Part01.cs", "L263-L274",
      ["painting.ShapeRenderingProperty#2", "painting.ShapeRenderingProperty#3"],
      "shape-rendering:optimizeSpeed and crispEdges turn anti-aliasing off."⟩,
    ⟨``antialias_iff, .impl, s, "src/Svg.Model/Services/PaintingService.Part01.cs", "L263-L274", ["property.shape-rendering"],
      "Only optimizeSpeed and crispEdges disable anti-aliasing."⟩,
    ⟨``text_uses_subpixel_antialias, .impl, s, "src/Svg.Model/Services/PaintingService.Part02.cs", "L60-L68",
      ["painting.TextRenderingProperty#1", "painting.TextRenderingProperty#3"],
      "Text is always drawn with LCD sub-pixel anti-aliasing (the most legible edging)."⟩,
    ⟨``text_rendering_not_read, .impl, s, "src/Svg.Model/Services/PaintingService.Part02.cs", "L60-L68", ["property.text-rendering"],
      "SetPaintText never reads text-rendering."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingServiceRenderingHints

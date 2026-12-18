import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/PaintingService.Part02.cs, src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs — rendering hints

  SVG 1.1 11.7.5–11.7.6 describe `text-rendering` and `image-rendering` as quality/speed hints.
  Chrome, checked over HTTP with screenshots:
  - `text-rendering="optimizeSpeed"` renders exactly like `font-variant-ligatures: none`
    (kerning stays on). `SetPaintText` now sets `FontVariantLigatures = "none"` for it unless
    `font-variant-ligatures` is given explicitly (painting.TextRenderingProperty#2).
  - `geometricPrecision` and `optimizeLegibility` render like `auto`; Svg.Skia does not read them
    (TextRenderingProperty#4, Chrome-aligned).
  - `image-rendering` optimizeSpeed and optimizeQuality render like `auto` (smooth). Only
    `pixelated`/`crisp-edges` sample nearest-neighbour (`GetImageFilterQuality`;
    ImageRenderingProperty#6/#7, Chrome-aligned).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PaintingTextRenderingHints

inductive TextRendering | auto | optimizeSpeed | optimizeLegibility | geometricPrecision
  deriving DecidableEq

/-- `font-variant-ligatures` as resolved: `none` = not specified (or `normal`). -/
def ligatures (tr : TextRendering) (explicitLigatures : Option String) : Option String :=
  match explicitLigatures with
  | some v => some v
  | none => if tr = .optimizeSpeed then some "none" else none

theorem optimize_speed_disables_ligatures : ligatures .optimizeSpeed none = some "none" := rfl

theorem explicit_ligatures_win (tr : TextRendering) (v : String) : ligatures tr (some v) = some v := rfl

/-- geometricPrecision and optimizeLegibility leave shaping as for auto (Chrome). -/
theorem quality_hints_like_auto (e : Option String) :
    ligatures .geometricPrecision e = ligatures .auto e ∧ ligatures .optimizeLegibility e = ligatures .auto e := by
  cases e <;> simp [ligatures]

/-- Kerning is not affected by text-rendering (Chrome keeps kerning for optimizeSpeed). -/
def kerning (_tr : TextRendering) (explicitKerning : Option String) : Option String := explicitKerning

theorem optimize_speed_keeps_kerning (k : Option String) : kerning .optimizeSpeed k = kerning .auto k := rfl

inductive ImageRendering | auto | optimizeSpeed | optimizeQuality | pixelated | crispEdges
  deriving DecidableEq

inductive Sampling | smooth | nearest
  deriving DecidableEq

/-- `GetImageFilterQuality`. -/
def sampling : ImageRendering → Sampling
  | .pixelated | .crispEdges => .nearest
  | _ => .smooth

/-- optimizeSpeed/optimizeQuality sample like auto (Chrome); smooth is at least nearest quality. -/
theorem speed_hints_like_auto : sampling .optimizeSpeed = sampling .auto ∧ sampling .optimizeQuality = sampling .auto := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PaintingService"
  let f := "src/Svg.Model/Services/PaintingService.Part02.cs"
  [ ⟨``optimize_speed_disables_ligatures, .impl, s, f, "L90-L98", ["painting.TextRenderingProperty#2"],
      "optimizeSpeed turns ligatures off, exactly as Chrome renders it."⟩,
    ⟨``explicit_ligatures_win, .impl, s, f, "L90-L98", ["painting.TextRenderingProperty#2"],
      "An explicit font-variant-ligatures value wins over the hint."⟩,
    ⟨``optimize_speed_keeps_kerning, .impl, s, f, "L227-L231", ["painting.TextRenderingProperty#2"],
      "Kerning stays on for optimizeSpeed (Chrome)."⟩,
    ⟨``quality_hints_like_auto, .impl, s, f, "L227-L231", ["painting.TextRenderingProperty#4"],
      "geometricPrecision/optimizeLegibility render like auto, as in Chrome (Chrome-aligned, #630)."⟩,
    ⟨``speed_hints_like_auto, .impl, "Svg.SceneGraph/SvgSceneCompiler", "src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs", "L48-L58",
      ["painting.ImageRenderingProperty#6", "painting.ImageRenderingProperty#7"],
      "image-rendering optimizeSpeed/optimizeQuality sample smoothly like auto, as in Chrome (Chrome-aligned, #630)."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PaintingTextRenderingHints

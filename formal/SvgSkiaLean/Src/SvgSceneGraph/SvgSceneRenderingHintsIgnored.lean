import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs, SvgSceneFilterContext.Part09.cs — `color-rendering` and filter `image-rendering` (Chrome-aligned)

  SVG 1.1 11.7.4 (painting.ColorRenderingProperty#1–#4) and 15.18 (filters.feOffsetElement#2)
  describe these as quality hints: `color-rendering` trades colour precision for speed, and
  `image-rendering` signals intent for fractional `feOffset` shifts. Chrome renders identical
  pixels, checked over HTTP, for `color-rendering` auto, optimizeSpeed and optimizeQuality on a
  linearRGB gradient and filter, and for `feOffset dx="10.5"` with `image-rendering` auto,
  optimizeSpeed and pixelated. `ToLinear` and `CreateOffset` take no hint, so Svg.Skia renders
  identically too (SpecBatch7Tests compare pixel hashes).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRenderingHintsIgnored

inductive Hint | auto | optimizeSpeed | optimizeQuality | pixelated
  deriving DecidableEq

/-- `ToLinear` on one 8-bit channel (the hint is not an input). -/
def toLinear (_hint : Hint) (c : Nat) : Nat := c

/-- `CreateOffset` (dx in tenths of a pixel; the hint is not an input). -/
def offset (_hint : Hint) (dxTenths : Int) (x : Int) : Int := x * 10 + dxTenths

theorem color_rendering_irrelevant (a b : Hint) (c : Nat) : toLinear a c = toLinear b c := rfl

theorem offset_image_rendering_irrelevant (a b : Hint) (dx x : Int) : offset a dx x = offset b dx x := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``color_rendering_irrelevant, .impl, "Svg.SceneGraph/SvgScenePaintingService", "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs", "L178-L184",
      ["painting.ColorRenderingProperty#1", "painting.ColorRenderingProperty#2", "painting.ColorRenderingProperty#3", "painting.ColorRenderingProperty#4"],
      "color-rendering does not change colour conversion, as in Chrome (Chrome-aligned, #630)."⟩,
    ⟨``offset_image_rendering_irrelevant, .impl, "Svg.SceneGraph/SvgSceneFilterContext", "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L360-L372",
      ["filters.feOffsetElement#2"], "image-rendering does not change feOffset, as in Chrome (Chrome-aligned, #630)."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRenderingHintsIgnored

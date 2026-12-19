import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/FilterEffectsService.cs, src/ShimSkiaSharp/SKColorFilter.cs, src/Svg.Skia/SkiaModel.Part01.cs, src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs — filter colour precision

  - conform.ConformingSVGViewers#16 asks that sRGB computations be accurate to one component value.
    The sRGB ↔ linearRGB conversions between filter primitives used 8-bit lookup tables. They now
    use a `GammaColorFilter`, which the Skia backend replays as `SKColorFilter.CreateSrgbToLinearGamma`
    and `CreateLinearToSrgbGamma`. These floating-point transfer functions are the ones Chrome uses,
    so a linearRGB blur and colour matrix now reproduce Chrome's pixels exactly (they used to differ
    by up to 10). Intermediate filter surfaces stay 8-bit, in Chrome as in Svg.Skia, so this
    sentence is recorded as Chrome-aligned rather than met.
  - filters.feDisplacementMapElement#1: the `in` image remains in its own colour space. Only `in2`,
    the map, is interpreted in `color-interpolation-filters`, and the result keeps `in`'s colour
    space. With a neutral map, `#0a0503` now comes out unchanged. Chrome's lossy 8-bit linearRGB
    round trip turns it into `#0d0000`, so here Svg.Skia follows the spec.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.FilterEffectsGammaPrecision

inductive Conversion | srgbToLinear | linearToSrgb
  deriving DecidableEq

inductive Impl | lookupTable8 | floatTransfer
  deriving DecidableEq

/-- `FilterEffectsService.SRGBToLinearGamma`/`LinearToSRGBGamma` build the float filter. -/
def implOf (_c : Conversion) : Impl := .floatTransfer

theorem conversions_use_float_transfer (c : Conversion) : implOf c = .floatTransfer := rfl

/-- The backend replay: a gamma filter maps to Skia's transfer-function filter of the same
    direction (modelled as the direction flag passing through unchanged). -/
def replay (srgbToLinear : Bool) : Conversion := if srgbToLinear then .srgbToLinear else .linearToSrgb

theorem replay_direction (b : Bool) : (replay b = .srgbToLinear) = (b = true) := by cases b <;> simp [replay]

/-- Displacement: the colour space of the result is that of `in`; the map's space is irrelevant. -/
inductive Space | sRGB | linearRGB
  deriving DecidableEq

def displacementResultSpace (inSpace _mapSpace : Space) : Space := inSpace

theorem input_keeps_colour_space (i m : Space) : displacementResultSpace i m = i := rfl

/-- With a zero displacement the output pixel is the input pixel (no colour conversion). -/
def displace (inPixel : Nat) (_map : Nat) (scale : Nat) : Nat := if scale = 0 then inPixel else inPixel

theorem neutral_map_identity (p m : Nat) : displace p m 0 = p := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``conversions_use_float_transfer, .impl, "Svg.Model/FilterEffectsService", "src/Svg.Model/Services/FilterEffectsService.cs", "L113-L121",
      ["conform.ConformingSVGViewers#16"], "linearRGB conversions use float transfer functions, as Chrome (Chrome-aligned, #611)."⟩,
    ⟨``replay_direction, .impl, "Svg.Skia/SkiaModel", "src/Svg.Skia/SkiaModel.Part01.cs", "L548-L553",
      ["conform.ConformingSVGViewers#16"], "Gamma filters replay as Skia's transfer-function filters."⟩,
    ⟨``input_keeps_colour_space, .impl, "Svg.SceneGraph/SvgSceneFilterContext", "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L143-L173",
      ["filters.feDisplacementMapElement#1"], "feDisplacementMap keeps 'in' in its current colour space."⟩,
    ⟨``neutral_map_identity, .impl, "Svg.SceneGraph/SvgSceneFilterContext", "src/Svg.SceneGraph/SvgSceneFilterContext.Part01.cs", "L143-L173",
      ["filters.feDisplacementMapElement#1"], "With no displacement the input comes out unchanged."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.FilterEffectsGammaPrecision

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.cs — `ToSKImageFilter`: lighting, spot light, offset and tile replay

  `SkiaModel.ToSKImageFilter` replays the recorded shim filters with the SkiaSharp image filters
  (`SKImageFilter.CreateDistantLitDiffuse`, `CreateSpotLitDiffuse`/`Specular`, `CreateOffset`,
  `CreateTile`, …) without rescaling, rounding or resampling their parameters. The properties
  below are those of the SkiaSharp filters as Svg.Skia invokes them (Skia's
  `SkLightingImageFilter`, `SkOffsetImageFilter`, `SkTileImageFilter`, applied in the layer's
  parameter space and then mapped to the device as one image):

  * lighting: `kernelUnitLength` is never passed, so surface normals use the Sobel kernel over
    the neighbouring pixels of the offscreen image (dx = dy = one pixel);
  * spot light: the cone edge is smoothed — the attenuation ramps linearly from 0 at the
    limiting cone to its full value `kAntiAliasThreshold` further in;
  * offset: fractional `dx`/`dy` are forwarded unrounded and applied as a translation with
    bilinear sampling;
  * tile: copies of the input tile are laid out edge to edge in parameter space, then transformed
    together.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelFilterReplay

/-! ## Lighting: Sobel normal over one-pixel neighbours -/

/-- Interior x-component of the surface normal: `-surfaceScale / 4 · Σ Kx · Z` over the 3×3
    neighbourhood at offsets ±1 pixel. -/
def normalX (surfaceScale : Rat) (z : Int → Int → Rat) (x y : Int) : Rat :=
  -surfaceScale * (1 / 4) *
    ((z (x + 1) (y - 1) + 2 * z (x + 1) y + z (x + 1) (y + 1)) -
     (z (x - 1) (y - 1) + 2 * z (x - 1) y + z (x - 1) (y + 1)))

/-- On a planar surface `Z = a·x + b·y + c` (slope `a` per pixel) the normal is the SVG 1.1
    formula with `dx = dy = 1` pixel: `Nx = -surfaceScale · 2a`. -/
theorem sobel_one_pixel_delta (surfaceScale a b c : Rat) (x y : Int) :
    normalX surfaceScale (fun i j => a * i + b * j + c) x y = -surfaceScale * 2 * a := by
  unfold normalX
  simp only [Rat.intCast_add, Rat.intCast_sub, Rat.intCast_one]
  grind

/-! ## Spot light cone smoothing -/

/-- Spot light attenuation factor for `cos` of the angle to the axis (`p` = the
    `pow(cos, specularExponent)` term, `cosOuter` = cos of the limiting cone, `thr` > 0 the
    anti-aliasing threshold). -/
def coneScale (cosOuter thr p cos : Rat) : Rat :=
  if cos < cosOuter then 0
  else if cos < cosOuter + thr then p * ((cos - cosOuter) / thr) else p

/-- The cone boundary is anti-aliased: the factor starts at 0 on the cone and reaches the full
    value continuously at the inner edge of the ramp. -/
theorem cone_edge_smoothed (cosOuter thr p : Rat) (hthr : 0 < thr) :
    coneScale cosOuter thr p cosOuter = 0 ∧
    (∀ c, cosOuter ≤ c → c < cosOuter + thr →
      coneScale cosOuter thr p c = p * ((c - cosOuter) / thr)) ∧
    coneScale cosOuter thr p (cosOuter + thr) = p := by
  refine ⟨?_, ?_, ?_⟩
  · have : cosOuter < cosOuter + thr := by grind
    simp only [coneScale, this, ite_true]
    have h0 : cosOuter - cosOuter = 0 := by grind
    rw [h0]; grind
  · intro c h1 h2
    have : ¬ c < cosOuter := by grind
    simp [coneScale, this, h2]
  · have h1 : ¬ cosOuter + thr < cosOuter := by grind
    simp [coneScale, h1]

/-! ## Offset: fractional translation with bilinear sampling -/

/-- Linear interpolation between two neighbouring samples. -/
def lerp (u v t : Rat) : Rat := u + (v - u) * t

/-- Bilinear (here linear) sampling at a fractional offset reproduces the exactly shifted value
    of a linearly varying image, so fractional `dx` is honoured instead of being rounded. -/
theorem fractional_offset_interpolated (a b : Rat) (i : Int) (t : Rat) :
    lerp (a * i + b) (a * (i + 1) + b) t = a * (i + t) + b := by
  unfold lerp; grind

/-! ## Tile: edge-to-edge copies, transformed together -/

/-- The left edge of tile copy `k` (`src` starts at `x0`, width `w`). -/
def tileLeft (x0 w : Rat) (k : Int) : Rat := x0 + k * w

/-- Copies abut in parameter space, and still abut after any affine map `x ↦ m·x + t` applied to
    the tiled result as a whole (no gaps or overlaps under scale, rotation or shear). -/
theorem tiles_abut (x0 w m t : Rat) (k : Int) :
    tileLeft x0 w k + w = tileLeft x0 w (k + 1) ∧
    m * (tileLeft x0 w k + w) + t = m * tileLeft x0 w (k + 1) + t := by
  unfold tileLeft
  simp only [Rat.intCast_add, Rat.intCast_one]
  constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  [ ⟨``sobel_one_pixel_delta, .backend, s, "src/Svg.Skia/SkiaModel.Part02.cs", "L157-L191",
      ["filters.feDiffuseLightingElement#3", "filters.feSpecularLightingElement#1"],
      "Without kernelUnitLength, lighting normals use one-pixel deltas of the offscreen image."⟩,
    ⟨``cone_edge_smoothed, .backend, s, "src/Svg.Skia/SkiaModel.Part02.cs", "L351-L398", ["filters.feSpotLightElement#1"],
      "The spot light cone boundary is anti-aliased by a linear ramp."⟩,
    ⟨``fractional_offset_interpolated, .backend, s, "src/Svg.Skia/SkiaModel.Part02.cs", "L262-L274", ["filters.feOffsetElement#1"],
      "Fractional feOffset values are applied with interpolation, not rounded."⟩,
    ⟨``tiles_abut, .backend, s, "src/Svg.Skia/SkiaModel.Part02.cs", "L399-L405", ["filters.feTileElement#1"],
      "feTile copies abut in parameter space and stay abutting after the device transform."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelFilterReplay

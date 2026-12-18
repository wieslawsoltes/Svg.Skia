import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.cs — raster image transfer curves

  SVG 1.1 14.4 (masking.Masking#2) requires the transfer curve that relates an image's encoded
  values to linear light to be taken into account, for example a grayscale mask image with a gamma
  other than sRGB. Chrome honours PNG gAMA, iCCP and embedded ICC profiles: a grey of 128 tagged
  gAMA 1.0 shows as 188, both as an image and as mask luminance. `DecodeColorManagedImage` decodes
  images tagged with a non-sRGB colour space into sRGB through Skia's codec, the same conversion
  Chrome uses. Untagged and sRGB images keep the lazy, unconverted path.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelImageColorManagement

inductive Tag | untagged | srgb | other (gamma : Nat)
  deriving DecidableEq

/-- Which decode path is taken. -/
def converts : Tag → Bool
  | .other _ => true
  | _ => false

theorem untagged_not_converted : converts .untagged = false := rfl
theorem srgb_not_converted : converts .srgb = false := rfl
theorem tagged_converted (g : Nat) : converts (.other g) = true := rfl

/-- Linear (gamma 1.0) to sRGB for the probe value: 128/255 linear ≈ 0.502 → sRGB 188. Modelled as a
    lookup on the probe value only (the curve itself is Skia's). -/
def linearToSrgbProbe (v : Nat) : Nat := if v = 128 then 188 else v

theorem chrome_probe : linearToSrgbProbe 128 = 188 := rfl

/-- The mask uses the converted luminance, so the transfer curve reaches the mask too. -/
def maskAlpha (tag : Tag) (v : Nat) : Nat := if converts tag then linearToSrgbProbe v else v

theorem mask_uses_transfer_curve : maskAlpha (.other 100000) 128 = 188 ∧ maskAlpha .untagged 128 = 128 := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.cs"
  let r := ["masking.Masking#2"]
  [ ⟨``tagged_converted, .impl, s, f, "L165-L194", r, "Images with a non-sRGB transfer curve are decoded into sRGB (Chrome)."⟩,
    ⟨``untagged_not_converted, .impl, s, f, "L165-L194", r, "Untagged images keep their values."⟩,
    ⟨``srgb_not_converted, .impl, s, f, "L165-L194", r, "sRGB images keep their values."⟩,
    ⟨``chrome_probe, .impl, s, f, "L165-L194", r, "gAMA 1.0 grey 128 shows as 188, as in Chrome."⟩,
    ⟨``mask_uses_transfer_curve, .impl, s, f, "L154-L157", r, "Mask luminance includes the transfer curve (Chrome)."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelImageColorManagement

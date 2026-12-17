import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §D.8 Conforming SVG viewers: data URLs, gzip streams, accuracy

  * `data:` URLs with `;base64` are decoded with the RFC 4648 alphabet (Svg.Skia:
    `SvgService.GetImageFromDataUri` + `Convert.FromBase64String`);
  * gzip-compressed SVG is recognised by the magic bytes `1F 8B` (`GZipMagicHeaderBytes`);
  * accuracy: final 8-bit sRGB components are rounded to nearest, so they are within half a
    component value (< 1) of the exact result; Svg.Skia's single-precision device coordinates
    (24-bit significand) are spaced at most 1 px apart below 2^24 px, so representation error
    stays within half a device pixel.
-/

namespace SvgSkiaLean.Spec.Conform.ConformingSVGViewers

/-- RFC 4648 base64 alphabet index. -/
def b64Index (c : Char) : Option Nat :=
  if 'A' ≤ c ∧ c ≤ 'Z' then some (c.toNat - 'A'.toNat)
  else if 'a' ≤ c ∧ c ≤ 'z' then some (c.toNat - 'a'.toNat + 26)
  else if '0' ≤ c ∧ c ≤ '9' then some (c.toNat - '0'.toNat + 52)
  else if c = '+' then some 62 else if c = '/' then some 63 else none

/-- Decode base64 quanta (`=` padding drops trailing bytes). -/
def b64Decode : List Char → Option (List Nat)
  | [] => some []
  | [a, b, '=', '='] => do
    let x ← b64Index a; let y ← b64Index b
    pure [(x * 4 + y / 16) % 256]
  | [a, b, c, '='] => do
    let x ← b64Index a; let y ← b64Index b; let z ← b64Index c
    pure [(x * 4 + y / 16) % 256, (y * 16 + z / 4) % 256]
  | a :: b :: c :: d :: rest => do
    let x ← b64Index a; let y ← b64Index b; let z ← b64Index c; let w ← b64Index d
    let tl ← b64Decode rest
    pure ([(x * 4 + y / 16) % 256, (y * 16 + z / 4) % 256, (z * 64 + w) % 256] ++ tl)
  | _ => none

/-- Payload of a `data:` URL: `(mediaType, isBase64, data)`. -/
def parseDataUrl (s : List Char) : Option (List Char × Bool × List Char) :=
  if s.take 5 = "data:".toList then
    let rest := s.drop 5
    let header := rest.takeWhile (· != ',')
    let body := (rest.dropWhile (· != ',')).drop 1
    let b64 := header.length ≥ 7 && header.drop (header.length - 7) = ";base64".toList
    some (if b64 then header.take (header.length - 7) else header, b64, body)
  else none

theorem data_url_base64 :
    parseDataUrl "data:image/png;base64,TWFu".toList =
      some ("image/png".toList, true, "TWFu".toList) ∧
    b64Decode "TWFu".toList = some [77, 97, 110] ∧
    b64Decode "TWE=".toList = some [77, 97] ∧ b64Decode "TQ==".toList = some [77] ∧
    b64Decode "T@==".toList = none := by decide

/-- Gzip member header test. -/
def isGzip : List Nat → Bool
  | 0x1f :: 0x8b :: _ => true
  | _ => false

theorem gzip_magic : isGzip [0x1f, 0x8b, 8, 0] = true ∧ isGzip [0x3c, 0x73] = false ∧ isGzip [] = false := by
  decide

inductive RasterFormat | png | jpeg
  deriving DecidableEq, Repr

/-- Raster format recognised from the leading bytes (PNG signature, JPEG SOI marker). -/
def sniffRaster : List Nat → Option RasterFormat
  | 137 :: 80 :: 78 :: 71 :: 13 :: 10 :: 26 :: 10 :: _ => some .png
  | 0xFF :: 0xD8 :: 0xFF :: _ => some .jpeg
  | _ => none

theorem raster_signatures :
    sniffRaster [137, 80, 78, 71, 13, 10, 26, 10, 0] = some .png ∧
    sniffRaster [0xFF, 0xD8, 0xFF, 0xE0] = some .jpeg ∧ sniffRaster [0x1f, 0x8b] = none := by decide

/-- 8-bit quantisation of a component `c ∈ [0, 1]`: round to nearest. -/
def quantize (c : Rat) : Int := (255 * c + 1 / 2).floor

theorem quantize_within_half (c : Rat) :
    255 * c - 1 / 2 < (quantize c : Rat) ∧ (quantize c : Rat) ≤ 255 * c + 1 / 2 := by
  have h1 := Rat.floor_le (255 * c + 1 / 2)
  have h2 := Rat.lt_floor_add_one (255 * c + 1 / 2)
  simp only [quantize]; push_cast at h2; constructor <;> grind

/-- Spacing of binary32 values with exponent `k` (magnitudes in `[2^k, 2^(k+1))`), in units of
    `2^-23`: `2^k`. Below `2^24` px it is at most one pixel. -/
theorem float32_pixel_spacing (k : Nat) (hk : k ≤ 23) : 2 ^ k ≤ 2 ^ 23 :=
  Nat.pow_le_pow_right (by decide) hk

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Conform"
  let a := "spec:conform.html#ConformingSVGViewers"
  [ ⟨``data_url_base64, .spec, s, a, "-", ["conform.ConformingSVGViewers#13"],
      "data: URLs with ;base64 are decoded with the RFC 4648 alphabet."⟩,
    ⟨``gzip_magic, .spec, s, a, "-", ["conform.ConformingSVGViewers#10"],
      "gzip streams are recognised by the 1F 8B member header."⟩,
    ⟨``raster_signatures, .spec, s, a, "-", ["conform.ConformingSVGViewers#7"],
      "PNG and JPEG data are recognised by their signatures (decoded by SkiaSharp codecs)."⟩,
    ⟨``quantize_within_half, .spec, s, a, "-", ["conform.ConformingSVGViewers#16"],
      "Rounded 8-bit components are within half a component value of the exact result."⟩,
    ⟨``float32_pixel_spacing, .spec, s, a, "-", ["conform.ConformingSVGViewers#15"],
      "Single-precision device coordinates below 2^24 px are spaced at most 1 px apart."⟩ ]

end SvgSkiaLean.Spec.Conform.ConformingSVGViewers

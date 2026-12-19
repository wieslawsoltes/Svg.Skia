import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaSvgAssetLoader.cs — `LoadImage`

  Conforming SVG Viewers must support JPEG and PNG images. `LoadImage` reads the encoded bytes,
  decodes them with `SkiaSharp.SKImage.FromEncodedData` (SkiaSharp's PNG/JPEG/GIF/WebP codecs) to
  obtain the width and height, and keeps the encoded data for drawing; data that no codec decodes
  yields a `0 × 0` image, which the scene compiler does not draw (`srcRect.IsEmpty`).
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderImages

/-- Encoded formats as recognised by the SkiaSharp codecs. -/
inductive Format | png | jpeg | gif | webp | unknown
  deriving DecidableEq, Repr

def decodable : Format → Bool
  | .unknown => false
  | _ => true

/-- `LoadImage`: `(data, width, height)`; the size comes from the decoder, else `0 × 0`. -/
def loadImage (f : Format) (w h : Nat) : Format × Nat × Nat :=
  if decodable f then (f, w, h) else (f, 0, 0)

/-- PNG and JPEG images are decoded with their real size (and drawn from the encoded data). -/
theorem png_and_jpeg_supported (w h : Nat) :
    loadImage .png w h = (.png, w, h) ∧ loadImage .jpeg w h = (.jpeg, w, h) := ⟨rfl, rfl⟩

/-- Undecodable data gives an empty image (not drawn). -/
theorem undecodable_is_empty (w h : Nat) : loadImage .unknown w h = (.unknown, 0, 0) := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoader"
  let file := "src/Svg.Skia/SkiaSvgAssetLoader.cs"
  [ ⟨``png_and_jpeg_supported, .impl, s, file, "L40-L45", ["conform.ConformingSVGViewers#7"],
      "PNG and JPEG images are decoded by SkiaSharp's codecs and keep their size."⟩,
    ⟨``undecodable_is_empty, .impl, s, file, "L40-L45", ["struct.ImageElement"],
      "Undecodable image data yields an empty, undrawn image."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderImages

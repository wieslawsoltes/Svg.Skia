import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Painting/SvgPaintServerFactory.cs — `TryGetLegacyIccColorFallback`

  SVG 1.1 §12.1: if ICC colours are given and the user agent does not support ICC, the sRGB
  fallback colour must be used.

  Svg.Skia has no ICC colour management. `TryParseConcreteColor` first calls
  `TryGetLegacyIccColorFallback`, which, for a top-level `icc-color(...)` function preceded by
  white space and followed only by white space, returns the text before it (the sRGB colour), and
  parses that fallback colour.
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerIccFallback

/-- A paint colour value: an sRGB colour optionally followed by `icc-color(...)`. -/
structure ColorValue (C I : Type) where
  srgb : C
  icc : Option I

/-- The colour used: always the sRGB colour (`TryGetLegacyIccColorFallback` strips the ICC
    part; no ICC profile is ever applied). -/
def usedColor {C I : Type} (v : ColorValue C I) : C := v.srgb

/-- With an ICC colour specification the sRGB fallback colour is used. -/
theorem icc_falls_back_to_srgb {C I : Type} (c : C) (i : I) :
    usedColor ⟨c, some i⟩ = c := rfl

/-- The ICC part never changes the rendered colour. -/
theorem icc_part_ignored {C I : Type} (c : C) (i j : Option I) :
    usedColor ⟨c, i⟩ = usedColor ⟨c, j⟩ := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPaintServerFactory"
  let file := "src/Svg.Custom/Painting/SvgPaintServerFactory.cs"
  [ ⟨``icc_falls_back_to_srgb, .impl, s, file, "L184-L276",
      ["color.ColorIntroduction#2", "color.ColorIntroduction"],
      "Without ICC support the sRGB fallback colour of an icc-color value is used."⟩,
    ⟨``icc_part_ignored, .impl, s, file, "L216-L276", ["color.ColorIntroduction"],
      "The icc-color part never changes the rendered colour."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintServerIccFallback

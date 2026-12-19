import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 Appendix N / §6.1 Property index

  The 61 SVG 1.1 properties with their *inherited* and *animatable* flags and initial values
  exactly as tabulated in `propidx.html` (one row per property; the `marker-*` row expanded).
-/

namespace SvgSkiaLean.Spec.Styling.PropertyIndex

structure PropRow where
  name : String
  inherited : Bool
  animatable : Bool
  initial : String
  deriving Repr, DecidableEq

def propertyIndex : List PropRow := [
   ⟨"alignment-baseline", false, true, "see property description"⟩,
   ⟨"baseline-shift", false, true, "baseline"⟩,
   ⟨"clip", false, true, "auto"⟩,
   ⟨"clip-path", false, true, "none"⟩,
   ⟨"clip-rule", true, true, "nonzero"⟩,
   ⟨"color", true, true, "depends on user agent"⟩,
   ⟨"color-interpolation", true, true, "sRGB"⟩,
   ⟨"color-interpolation-filters", true, true, "linearRGB"⟩,
   ⟨"color-profile", true, true, "auto"⟩,
   ⟨"color-rendering", true, true, "auto"⟩,
   ⟨"cursor", true, true, "auto"⟩,
   ⟨"direction", true, false, "ltr"⟩,
   ⟨"display", false, true, "inline"⟩,
   ⟨"dominant-baseline", false, true, "auto"⟩,
   ⟨"enable-background", false, false, "accumulate"⟩,
   ⟨"fill", true, true, "black"⟩,
   ⟨"fill-opacity", true, true, "1"⟩,
   ⟨"fill-rule", true, true, "nonzero"⟩,
   ⟨"filter", false, true, "none"⟩,
   ⟨"flood-color", false, true, "black"⟩,
   ⟨"flood-opacity", false, true, "1"⟩,
   ⟨"font", true, true, "see individual properties"⟩,
   ⟨"font-family", true, true, "depends on user agent"⟩,
   ⟨"font-size", true, true, "medium"⟩,
   ⟨"font-size-adjust", true, true, "none"⟩,
   ⟨"font-stretch", true, true, "normal"⟩,
   ⟨"font-style", true, true, "normal"⟩,
   ⟨"font-variant", true, true, "normal"⟩,
   ⟨"font-weight", true, true, "normal"⟩,
   ⟨"glyph-orientation-horizontal", true, false, "0deg"⟩,
   ⟨"glyph-orientation-vertical", true, false, "auto"⟩,
   ⟨"image-rendering", true, true, "auto"⟩,
   ⟨"kerning", true, true, "auto"⟩,
   ⟨"letter-spacing", true, true, "normal"⟩,
   ⟨"lighting-color", false, true, "white"⟩,
   ⟨"marker", true, true, "see individual properties"⟩,
   ⟨"marker-end", true, true, "none"⟩,
   ⟨"marker-mid", true, true, "none"⟩,
   ⟨"marker-start", true, true, "none"⟩,
   ⟨"mask", false, true, "none"⟩,
   ⟨"opacity", false, true, "1"⟩,
   ⟨"overflow", false, true, "see prose"⟩,
   ⟨"pointer-events", true, true, "visiblePainted"⟩,
   ⟨"shape-rendering", true, true, "auto"⟩,
   ⟨"stop-color", false, true, "black"⟩,
   ⟨"stop-opacity", false, true, "1"⟩,
   ⟨"stroke", true, true, "none"⟩,
   ⟨"stroke-dasharray", true, true, "none"⟩,
   ⟨"stroke-dashoffset", true, true, "0"⟩,
   ⟨"stroke-linecap", true, true, "butt"⟩,
   ⟨"stroke-linejoin", true, true, "miter"⟩,
   ⟨"stroke-miterlimit", true, true, "4"⟩,
   ⟨"stroke-opacity", true, true, "1"⟩,
   ⟨"stroke-width", true, true, "1"⟩,
   ⟨"text-anchor", true, true, "start"⟩,
   ⟨"text-decoration", false, true, "none"⟩,
   ⟨"text-rendering", true, true, "auto"⟩,
   ⟨"unicode-bidi", false, false, "normal"⟩,
   ⟨"visibility", true, true, "visible"⟩,
   ⟨"word-spacing", true, true, "normal"⟩,
   ⟨"writing-mode", true, false, "lr-tb"⟩]

def lookup (n : String) : Option PropRow := propertyIndex.find? (·.name == n)

set_option maxRecDepth 100000 in
/-- 61 distinct properties: 43 inherited, 18 not; 55 animatable, 6 not. -/
theorem property_index_shape :
    propertyIndex.length = 61 ∧ (propertyIndex.map (·.name)).Nodup ∧
    (propertyIndex.filter (·.inherited)).length = 43 ∧
    (propertyIndex.filter (fun p => !p.animatable)).map (·.name) =
      ["direction", "enable-background", "glyph-orientation-horizontal",
       "glyph-orientation-vertical", "unicode-bidi", "writing-mode"] := by decide

set_option maxRecDepth 100000 in
/-- Spot checks of the painting and compositing rows. -/
theorem property_index_rows :
    lookup "fill" = some ⟨"fill", true, true, "black"⟩ ∧
    lookup "stroke" = some ⟨"stroke", true, true, "none"⟩ ∧
    lookup "stroke-miterlimit" = some ⟨"stroke-miterlimit", true, true, "4"⟩ ∧
    lookup "opacity" = some ⟨"opacity", false, true, "1"⟩ ∧
    lookup "display" = some ⟨"display", false, true, "inline"⟩ ∧
    lookup "visibility" = some ⟨"visibility", true, true, "visible"⟩ ∧
    lookup "pointer-events" = some ⟨"pointer-events", true, true, "visiblePainted"⟩ := by decide

set_option maxRecDepth 100000 in
/-- Non-inherited properties are exactly the compositing/filter/region and text-layout ones. -/
theorem non_inherited_properties :
    (propertyIndex.filter (fun p => !p.inherited)).map (·.name) =
      ["alignment-baseline", "baseline-shift", "clip", "clip-path", "display",
       "dominant-baseline", "enable-background", "filter", "flood-color", "flood-opacity",
       "lighting-color", "mask", "opacity", "overflow", "stop-color", "stop-opacity",
       "text-decoration", "unicode-bidi"] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Styling"
  let a := "spec:propidx.html"
  let all := [
       "property.alignment-baseline", "property.baseline-shift", "property.clip", "property.clip-path",
       "property.clip-rule", "property.color", "property.color-interpolation", "property.color-interpolation-filters",
       "property.color-profile", "property.color-rendering", "property.cursor", "property.direction",
       "property.display", "property.dominant-baseline", "property.enable-background", "property.fill",
       "property.fill-opacity", "property.fill-rule", "property.filter", "property.flood-color",
       "property.flood-opacity", "property.font", "property.font-family", "property.font-size",
       "property.font-size-adjust", "property.font-stretch", "property.font-style", "property.font-variant",
       "property.font-weight", "property.glyph-orientation-horizontal", "property.glyph-orientation-vertical", "property.image-rendering",
       "property.kerning", "property.letter-spacing", "property.lighting-color", "property.marker",
       "property.marker-end", "property.marker-mid", "property.marker-start", "property.mask",
       "property.opacity", "property.overflow", "property.pointer-events", "property.shape-rendering",
       "property.stop-color", "property.stop-opacity", "property.stroke", "property.stroke-dasharray",
       "property.stroke-dashoffset", "property.stroke-linecap", "property.stroke-linejoin", "property.stroke-miterlimit",
       "property.stroke-opacity", "property.stroke-width", "property.text-anchor", "property.text-decoration",
       "property.text-rendering", "property.unicode-bidi", "property.visibility", "property.word-spacing",
       "property.writing-mode"]
  [ ⟨``property_index_shape, .spec, s, a, "-", ["styling.SVGStylingProperties"] ++ all,
      "Property index: 61 distinct properties, 43 inherited, 6 not animatable."⟩,
    ⟨``property_index_rows, .spec, s, a, "-",
      ["styling.SVGStylingProperties", "property.fill", "property.stroke",
       "property.stroke-miterlimit", "property.opacity", "property.display", "property.visibility",
       "property.pointer-events"],
      "Initial/inherited/animatable spot checks of the property index."⟩,
    ⟨``non_inherited_properties, .spec, s, a, "-", ["styling.Inheritance", "styling.SVGStylingProperties"],
      "The 18 non-inherited SVG 1.1 properties."⟩ ]

end SvgSkiaLean.Spec.Styling.PropertyIndex

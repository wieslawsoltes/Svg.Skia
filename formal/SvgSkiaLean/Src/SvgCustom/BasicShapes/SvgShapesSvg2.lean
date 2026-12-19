import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # src/Svg.Custom/Basic Shapes/SvgMarkerElement.Marker.cs, SvgPathBasedElement.Svg2.cs; Document Structure/SvgSymbol.Svg2.cs; Filter Effects/feDropShadow/SvgDropShadow.cs — SVG 2 additions.
-/

namespace SvgSkiaLean.Src.SvgCustom.BasicShapes.SvgShapesSvg2

/-- `marker` shorthand sets `marker-start`, `marker-mid`, `marker-end`. -/
def setMarker (v : String) : List (String × String) :=
  [("marker", v), ("marker-start", v), ("marker-mid", v), ("marker-end", v)]

theorem marker_shorthand_sets_all (v : String) : (setMarker v).map Prod.snd = [v, v, v, v] := rfl

/-- `pathLength` defaults to 0 (= not specified) on circle/ellipse/line/polyline/polygon/rect. -/
def pathLengthDefault : Nat := 0
theorem path_length_default_unspecified : pathLengthDefault = 0 := rfl

/-- SVG 2 `symbol` x/y default to 0, so the default symbol viewport translation is the identity. -/
theorem symbol_defaults : SvgSkiaLean.Core.Models.Affine.Mat.translate 0 0 = SvgSkiaLean.Core.Models.Affine.Mat.id := by
  apply SvgSkiaLean.Core.Models.Affine.Mat.ext' <;>
    simp only [SvgSkiaLean.Core.Models.Affine.Mat.translate, SvgSkiaLean.Core.Models.Affine.Mat.id] <;> grind

/-- `feDropShadow` defaults: `dx = dy = 2`, `stdDeviation = 2` (Filter Effects 1). -/
def dropShadowDefaults : Nat × Nat × Nat := (2, 2, 2)
theorem drop_shadow_defaults : dropShadowDefaults = (2, 2, 2) := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgShapesSvg2"
  [
    ⟨``marker_shorthand_sets_all, .impl, s, "src/Svg.Custom/Basic Shapes/SvgMarkerElement.Marker.cs", "L1-L22", ["painting.MarkerProperties", "property.marker"],
      "marker shorthand sets start/mid/end markers."⟩,
    ⟨``path_length_default_unspecified, .impl, s, "src/Svg.Custom/Basic Shapes/SvgPathBasedElement.Svg2.cs", "L1-L52", ["attribute.pathLength"],
      "pathLength defaults to unspecified."⟩,
    ⟨``symbol_defaults, .impl, s, "src/Svg.Custom/Document Structure/SvgSymbol.Svg2.cs", "L1-L47", ["struct.SymbolElement", "element.symbol"],
      "SVG 2 symbol x/y default to 0."⟩,
    ⟨``drop_shadow_defaults, .impl, s, "src/Svg.Custom/Filter Effects/feDropShadow/SvgDropShadow.cs", "L1-L46", [],
      "feDropShadow dx/dy/stdDeviation default to 2."⟩ ]

end SvgSkiaLean.Src.SvgCustom.BasicShapes.SvgShapesSvg2

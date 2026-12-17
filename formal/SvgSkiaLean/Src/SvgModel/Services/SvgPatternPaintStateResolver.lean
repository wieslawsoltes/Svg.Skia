import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # src/Svg.Model/Services/SvgPatternPaintStateResolver.cs — pattern tile state

  `shaderMatrix = patternTransform · T(tile.left, tile.top)`; a non-invertible `patternTransform`
  disables the pattern; `patternContentUnits = objectBoundingBox` (no viewBox) scales content by
  the bbox size; `overflow` other than visible/auto/inherit clips the tile.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgPatternPaintStateResolver
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

def shaderMatrix (pt : Mat) (left top : Rat) : Mat := pt.concat (Mat.translate left top)

/-- The tile origin `(0,0)` in pattern space lands at `patternTransform(left, top)`. -/
theorem tile_origin_placement (pt : Mat) (l t : Rat) :
    (shaderMatrix pt l t).map ⟨0, 0⟩ = pt.map ⟨l, t⟩ := by
  simp only [shaderMatrix, Mat.concat, Mat.map, Mat.translate, Point.mk.injEq]; constructor <;> grind

/-- The pattern is skipped exactly when `patternTransform` is singular. -/
theorem singular_pattern_transform_skipped (pt : Mat) : pt.inv? = none ↔ pt.det = 0 := inv_none_iff pt

/-- objectBoundingBox content units: unit square content fills the bbox extents. -/
theorem bbox_content_scale (w h : Rat) : (Mat.scale w h).map ⟨1, 1⟩ = ⟨w, h⟩ := by
  simp only [Mat.map, Mat.scale, Point.mk.injEq]; constructor <;> grind

inductive Overflow | visible | auto | inherit | hidden | scroll
  deriving DecidableEq

def clipTile : Overflow → Bool
  | .visible | .auto | .inherit => false
  | _ => true

/-- Default `overflow` (`hidden`) clips pattern tiles (SVG 1.1 §13.3). -/
theorem default_overflow_clips : clipTile .hidden = true ∧ clipTile .visible = false := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgPatternPaintStateResolver"
  let f := "src/Svg.Model/Services/SvgPatternPaintStateResolver.cs"
  [ ⟨``tile_origin_placement, .impl, s, f, "L160-L168", ["pservers.PatternElement", "element.pattern", "attribute.patternTransform"],
      "Pattern tile origin is placed at patternTransform(x, y)."⟩,
    ⟨``singular_pattern_transform_skipped, .impl, s, f, "L160-L166", ["pservers.PatternElementPatternTransformAttribute"],
      "Singular patternTransform disables the pattern."⟩,
    ⟨``bbox_content_scale, .impl, s, f, "L181-L184", ["pservers.PatternElementPatternContentUnitsAttribute", "attribute.patternContentUnits", "attribute.patternUnits"],
      "objectBoundingBox content units scale content by the bbox size."⟩,
    ⟨``default_overflow_clips, .impl, s, f, "L150-L152", ["masking.OverflowProperty", "property.overflow"],
      "Default overflow clips pattern tiles."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgPatternPaintStateResolver

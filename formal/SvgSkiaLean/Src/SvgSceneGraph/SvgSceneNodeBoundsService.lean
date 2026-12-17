import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs — renderable/paint bounds.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeBoundsService

open SvgSkiaLean.Core.Models.Geometry

/-- `GetInflatedBounds`: inflate by `strokeWidth/2 · scale`. -/
def inflate (r : Rect) (k : Rat) : Rect := ⟨r.l - k, r.t - k, r.r + k, r.b + k⟩

theorem inflate_contains (r : Rect) {k : Rat} (hk : 0 ≤ k) : r.subset (inflate r k) := by
  simp only [Rect.subset, inflate]; refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- Miter join at the apex `(10, 0)` of the polyline `(0, 7.5) → (10, 0) → (0, -7.5)`:
    half-angle `α` with `sin α = 3/5`, so the miter ratio `1/sin α = 5/3 < 4` (default miterlimit)
    and the miter tip lies at `x = 10 + (w/2)·(5/3)` (SVG 1.1 §11.4 stroke-miterlimit). -/
def miterTipX (w : Rat) : Rat := 10 + w / 2 * (5 / 3)

/-- DEFECT: half-width inflation under-approximates the painted stroke for miter joins: the tip is
    outside `inflate(bbox, w/2)` for every positive stroke width. -/
theorem half_width_inflation_misses_miter (w : Rat) (hw : 0 < w) :
    (inflate ⟨0, -15 / 2, 10, 15 / 2⟩ (w / 2)).r < miterTipX w := by
  simp only [inflate, miterTipX]; grind

/-- `UnionNonEmpty` treats an empty rect as the identity (avoids the `SKRect.Empty` origin trap). -/
def unionNonEmpty (isEmpty : Rect → Bool) (cur cand : Rect) : Rect :=
  if isEmpty cand then cur else if isEmpty cur then cand else cur.union cand

theorem union_non_empty_identity (isEmpty : Rect → Bool) (r : Rect) (h : isEmpty Rect.zero = true) (hr : isEmpty r = false) :
    unionNonEmpty isEmpty Rect.zero r = r ∧ unionNonEmpty isEmpty r Rect.zero = r := by
  simp [unionNonEmpty, h, hr]

/-- `GetPixelAlignedBounds` (floor/ceil) encloses the original bounds. -/
theorem pixel_aligned_encloses (r : Rect) :
    (r.l.floor : Rat) ≤ r.l ∧ r.r ≤ (r.r.ceil : Rat) := by
  exact ⟨Rat.floor_le _, Rat.le_ceil⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneNodeBoundsService"
  [
    ⟨``inflate_contains, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L65-L89", ["painting.StrokeProperties"],
      "Stroke inflation encloses the geometry bounds."⟩,
    ⟨``half_width_inflation_misses_miter, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L65-L89", ["painting.StrokeMiterlimitProperty", "property.stroke-miterlimit", "property.stroke-linejoin"],
      "DEFECT: paint bounds inflated by w/2 miss miter-join tips (under-approximation)."⟩,
    ⟨``union_non_empty_identity, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L91-L101", [],
      "UnionNonEmpty treats empty rects as identity."⟩,
    ⟨``pixel_aligned_encloses, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L45-L63", [],
      "Pixel-aligned bounds enclose the original bounds."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeBoundsService

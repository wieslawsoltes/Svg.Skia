import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs — renderable/paint bounds.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeBoundsService

open SvgSkiaLean.Core.Models.Geometry

/-- `GetInflatedBounds`: inflate by `strokeWidth/2 · scale`. -/
def inflate (r : Rect) (k : Rat) : Rect := ⟨r.l - k, r.t - k, r.r + k, r.b + k⟩

theorem sq_nonneg_local (x : Rat) : 0 ≤ x * x := by
  by_cases h : 0 ≤ x
  · exact Rat.mul_nonneg h h
  · have := Rat.mul_nonneg (show 0 ≤ -x by grind) (show 0 ≤ -x by grind); grind

theorem inflate_contains (r : Rect) {k : Rat} (hk : 0 ≤ k) : r.subset (inflate r k) := by
  simp only [Rect.subset, inflate]; refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- Miter join at the apex `(10, 0)` of the polyline `(0, 7.5) → (10, 0) → (0, -7.5)`:
    half-angle `α` with `sin α = 3/5`, so the miter ratio `1/sin α = 5/3 < 4` (default miterlimit)
    and the miter tip lies at `x = 10 + (w/2)·(5/3)` (SVG 1.1 §11.4 stroke-miterlimit). -/
def miterTipX (w : Rat) : Rat := 10 + w / 2 * (5 / 3)

/-- Witness (before #587): half-width inflation under-approximated the painted stroke for miter
    joins: the tip is outside `inflate(bbox, w/2)` for every positive stroke width. -/
theorem half_width_inflation_misses_miter (w : Rat) (hw : 0 < w) :
    (inflate ⟨0, -15 / 2, 10, 15 / 2⟩ (w / 2)).r < miterTipX w := by
  simp only [inflate, miterTipX]; grind

inductive Join | miter | round | bevel deriving DecidableEq
inductive Cap | butt | round | square deriving DecidableEq

/-- The `Sqrt2` constant `1.4142136f`, rounded up from √2 (the float is at least this decimal). -/
def sqrt2Up : Rat := 14142136 / 10000000

theorem sqrt2_up_sq : 2 ≤ sqrt2Up * sqrt2Up := by
  unfold sqrt2Up; grind

/-- `GetStrokeOutsetFactor` (#587): miter joins reach the miter limit, square caps √2, otherwise 1. -/
def outsetFactor (join : Join) (cap : Cap) (miter : Rat) : Rat :=
  let f := if join = .miter ∧ 1 < miter then miter else 1
  if cap = .square ∧ f < sqrt2Up then sqrt2Up else f

theorem outset_factor_ge_one (join : Join) (cap : Cap) (miter : Rat) : 1 ≤ outsetFactor join cap miter := by
  simp only [outsetFactor, sqrt2Up]; split <;> split <;> grind

/-- A miter join whose ratio is within the limit (it is drawn as a miter) stays inside the factor. -/
theorem miter_within_factor (cap : Cap) {ratio miter : Rat} (h : ratio ≤ miter) :
    ratio ≤ outsetFactor .miter cap miter := by
  simp only [outsetFactor]; split <;> split <;> grind

/-- Square caps: the corner `end + (w/2)·d ± (w/2)·n` of a unit direction `d` moves at most
    `(w/2)·√2` along each axis, because `(dx ± dy)² ≤ 2(dx² + dy²) = 2`. -/
theorem square_cap_corner_within (join : Join) (miter dx dy : Rat) (hu : dx * dx + dy * dy = 1) :
    dx - dy ≤ outsetFactor join .square miter ∧ dx + dy ≤ outsetFactor join .square miter := by
  have hs : sqrt2Up ≤ outsetFactor join .square miter := by
    simp only [outsetFactor]; split <;> split <;> grind
  have h2 := sqrt2_up_sq
  have hp : 0 < sqrt2Up := by unfold sqrt2Up; grind
  have bound : ∀ x : Rat, x * x ≤ 2 → x ≤ sqrt2Up := by
    intro x hx
    by_cases hle : x ≤ sqrt2Up
    · exact hle
    · have hgt : sqrt2Up < x := by grind
      have := Rat.mul_lt_mul_of_pos_left hgt hp
      have := Rat.mul_lt_mul_of_pos_right hgt (show 0 < x by grind)
      grind
  have a := bound (dx - dy) (by have := sq_nonneg_local (dx + dy); grind)
  have b := bound (dx + dy) (by have := sq_nonneg_local (dx - dy); grind)
  exact ⟨Rat.le_trans a hs, Rat.le_trans b hs⟩

/-- Round joins with butt or round caps keep the plain half-width inflation. -/
theorem round_join_keeps_half_width (cap : Cap) (miter : Rat) (hc : cap ≠ .square) :
    outsetFactor .round cap miter = 1 := by
  simp [outsetFactor, hc]

/-- The fixed inflation encloses the witness tip for the default miter limit 4. -/
theorem fixed_inflation_contains_witness_tip (w : Rat) (hw : 0 < w) :
    miterTipX w ≤ (inflate ⟨0, -15 / 2, 10, 15 / 2⟩ (w / 2 * outsetFactor .miter .butt 4)).r := by
  have : outsetFactor .miter .butt 4 = 4 := by simp [outsetFactor]; decide
  rw [this]; simp only [inflate, miterTipX]; grind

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
    ⟨``inflate_contains, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L93-L117", ["painting.StrokeProperties"],
      "Stroke inflation encloses the geometry bounds."⟩,
    ⟨``half_width_inflation_misses_miter, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L93-L117", ["property.stroke-miterlimit", "property.stroke-miterlimit", "property.stroke-linejoin"],
      "Witness: before #587 paint bounds inflated by w/2 missed miter-join tips."⟩,
    ⟨``miter_within_factor, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L65-L91", ["property.stroke-miterlimit", "property.stroke-linejoin"],
      "Every miter drawn within the limit stays inside the outset factor."⟩,
    ⟨``square_cap_corner_within, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L65-L91", ["property.stroke-linecap"],
      "Square-cap corners stay inside the outset factor (√2 rounded up)."⟩,
    ⟨``outset_factor_ge_one, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L65-L91", ["painting.StrokeProperties"],
      "The outset factor never shrinks the half-width inflation."⟩,
    ⟨``round_join_keeps_half_width, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L65-L91", ["property.stroke-linejoin"],
      "Round joins without square caps keep the half-width inflation."⟩,
    ⟨``fixed_inflation_contains_witness_tip, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L93-L117", ["property.stroke-miterlimit"],
      "The fixed inflation encloses the former witness miter tip."⟩,
    ⟨``union_non_empty_identity, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L119-L129", [],
      "UnionNonEmpty treats empty rects as identity."⟩,
    ⟨``pixel_aligned_encloses, .impl, s, "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs", "L45-L63", [],
      "Pixel-aligned bounds enclose the original bounds."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeBoundsService

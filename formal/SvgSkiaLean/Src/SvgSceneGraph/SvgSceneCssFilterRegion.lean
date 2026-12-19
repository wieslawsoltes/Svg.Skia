import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — CSS filter-function regions.

  `CalculateCssFilterRegion` inflates by `3σ` for `blur(σ)` and unions the source with the
  offset, `3σ`-inflated shadow for `drop-shadow(dx dy σ)`; other functions keep the region.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCssFilterRegion

open SvgSkiaLean.Core.Models.Geometry

def inflate (r : Rect) (d : Rat) : Rect := ⟨r.l - d, r.t - d, r.r + d, r.b + d⟩
def offset (r : Rect) (dx dy : Rat) : Rect := ⟨r.l + dx, r.t + dy, r.r + dx, r.b + dy⟩

inductive CssFilterFn
  | blur (sigma : Rat)
  | dropShadow (dx dy sigma : Rat)
  | other

def region (src : Rect) : CssFilterFn → Rect
  | .blur s => inflate src (s * 3)
  | .dropShadow dx dy s => src.union (inflate (offset src dx dy) (s * 3))
  | .other => src

/-- Every CSS filter region contains the source bounds (non-negative blur radii). -/
theorem region_contains_source (src : Rect) (fn : CssFilterFn)
    (hσ : ∀ s, (fn = .blur s ∨ ∃ dx dy, fn = .dropShadow dx dy s) → 0 ≤ s) :
    src.subset (region src fn) := by
  cases fn with
  | blur s =>
      have := hσ s (Or.inl rfl)
      simp only [region, inflate, Rect.subset]; refine ⟨?_, ?_, ?_, ?_⟩ <;> grind
  | dropShadow dx dy s => exact rect_union_contains_left _ _
  | other => exact rect_subset_refl _

/-- The drop-shadow region contains the whole blurred shadow. -/
theorem drop_shadow_contains_shadow (src : Rect) (dx dy s : Rat) :
    (inflate (offset src dx dy) (s * 3)).subset (region src (.dropShadow dx dy s)) :=
  rect_union_contains_right _ _

/-- Blur inflation is exactly `3σ` on every side. -/
theorem blur_inflates_three_sigma (src : Rect) (s : Rat) :
    (region src (.blur s)).width = src.width + 6 * s := by
  simp only [region, inflate, Rect.width]; grind

/-- An unshifted, unblurred drop shadow does not grow the region. -/
theorem zero_shadow_is_identity (src : Rect) :
    region src (.dropShadow 0 0 0) = src := by
  obtain ⟨l, t, r, b⟩ := src
  simp only [region, inflate, offset, Rect.union, SvgSkiaLean.Core.Models.Rat.rmin,
    SvgSkiaLean.Core.Models.Rat.rmax, Rect.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [
    ⟨``region_contains_source, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L152-L172", ["filters.FilterEffectsRegion"],
      "CSS filter regions contain the source bounds."⟩,
    ⟨``drop_shadow_contains_shadow, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L165-L169", ["filters.FilterEffectsRegion"],
      "The drop-shadow region contains the blurred shadow."⟩,
    ⟨``blur_inflates_three_sigma, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L162-L164", ["filters.FilterEffectsRegion"],
      "blur(σ) inflates the region by 3σ per side."⟩,
    ⟨``zero_shadow_is_identity, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part02.cs", "L165-L169", ["filters.FilterEffectsRegion"],
      "A zero drop shadow leaves the region unchanged."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCssFilterRegion

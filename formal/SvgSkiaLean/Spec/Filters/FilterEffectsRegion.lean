import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.5 Filter effects region: cost and `filterRes`

  The intermediate images of a filter cover the filter region at `filterRes` pixels (or, by
  default, at device resolution). Memory and processing time are proportional to that pixel
  count, so they grow with the region size and with `filterRes`. Choosing `filterRes` is a
  trade-off: a smaller value coarsens each intermediate pixel (pixelation), a larger value
  costs more memory and time — hence the advice to take care with non-default values.
-/

namespace SvgSkiaLean.Spec.Filters.FilterEffectsRegion

/-- Intermediate image size: `filterRes` if given, else the region in device pixels. -/
def bufferSize (w h scale : Nat) (filterRes : Option (Nat × Nat)) : Nat × Nat :=
  filterRes.getD (w * scale, h * scale)

/-- Pixels to process / store (memory and time are proportional to it). -/
def cost (w h scale : Nat) (filterRes : Option (Nat × Nat)) : Nat :=
  (bufferSize w h scale filterRes).1 * (bufferSize w h scale filterRes).2

theorem cost_tracks_region_and_res (w h w' h' scale : Nat) (rx ry : Nat) (hw : w ≤ w')
    (hh : h ≤ h') :
    cost w h scale none ≤ cost w' h' scale none ∧ cost w h scale (some (rx, ry)) = rx * ry ∧
    cost w h scale (some (rx, ry)) = cost w' h' scale (some (rx, ry)) := by
  refine ⟨?_, rfl, rfl⟩
  simp only [cost, bufferSize, Option.getD_none]
  exact Nat.mul_le_mul (Nat.mul_le_mul_right _ hw) (Nat.mul_le_mul_right _ hh)

/-- User-space width covered by one intermediate pixel (coarseness / pixelation). -/
def pixelFootprint (regionW : Rat) (rx : Nat) : Rat := regionW / rx

theorem filter_res_tradeoff (rx rx' ry : Nat) (h : rx ≤ rx') :
    rx * ry ≤ rx' * ry ∧ pixelFootprint 100 10 = 10 ∧ pixelFootprint 100 1000 = 1 / 10 ∧
    cost 100 100 1 (some (10, 10)) < cost 100 100 1 (some (1000, 1000)) := by
  exact ⟨Nat.mul_le_mul_right _ h, by decide +kernel, by decide +kernel, by decide⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:filters.html#FilterEffectsRegion"
  [ ⟨``cost_tracks_region_and_res, .spec, "Spec/Filters", a, "-", ["filters.FilterEffectsRegion#1"],
      "Filter cost grows with the region size, or equals filterRes pixels when it is given."⟩,
    ⟨``filter_res_tradeoff, .spec, "Spec/Filters", a, "-",
      ["filters.FilterEffectsRegion#2", "attribute.filterRes"],
      "Small filterRes pixelates, large filterRes costs more: non-default values need care."⟩ ]

end SvgSkiaLean.Spec.Filters.FilterEffectsRegion

import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # src/Svg.Skia/SKSvg.HitTest.cs, SKSvg.Interaction.cs — canvas → picture coordinates and topmost hits.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgHitTest

open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

/-- `TryGetPicturePoint` fails exactly for singular canvas matrices and otherwise inverts the map. -/
theorem picture_point_correct (m : Mat) (p : Point) :
    (m.inv? = none ↔ m.det = 0) ∧ (∀ i, m.inv? = some i → m.map (i.map p) = p) := by
  refine ⟨inv_none_iff m, fun i h => ?_⟩
  rw [← map_concat, inv_concat_right h, map_id]

/-- Topmost hit = the last hit in painting order (SVG painter's model: later paints on top). -/
def topmost {α : Type} (hit : α → Bool) (paintOrder : List α) : Option α :=
  (paintOrder.reverse.find? hit)

theorem topmost_is_last_hit {α : Type} (hit : α → Bool) (xs : List α) (x : α) (hx : hit x = true) :
    topmost hit (xs ++ [x]) = some x := by
  simp [topmost, hx]

theorem topmost_none_iff {α : Type} (hit : α → Bool) (xs : List α) :
    topmost hit xs = none ↔ ∀ x ∈ xs, hit x = false := by
  simp [topmost, List.find?_eq_none]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvgHitTest"
  [
    ⟨``picture_point_correct, .impl, s, "src/Svg.Skia/SKSvg.HitTest.cs", "L90-L126", ["interact.PointerEventsProperty"],
      "Canvas->picture point conversion fails iff the matrix is singular, else inverts it."⟩,
    ⟨``topmost_is_last_hit, .impl, s, "src/Svg.Skia/SKSvg.Interaction.cs", "L31-L57", ["render.PaintersModel", "interact.PointerEventsProperty"],
      "Topmost hit is the last painted element under the point."⟩,
    ⟨``topmost_none_iff, .impl, s, "src/Svg.Skia/SKSvg.Interaction.cs", "L31-L57", [],
      "No topmost hit iff no element is hit."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgHitTest

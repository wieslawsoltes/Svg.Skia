import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgGeometryService.cs, PathingService.cs — basic-shape error cases

  * `CreateCirclePath`: `r ≤ 0` creates no path, so a negative radius (an error, SVG 1.1 §9.3)
    never renders and zero disables rendering.
  * `SvgPointCollection.ToPath`: points are taken pairwise; with an odd number of coordinates the
    trailing coordinate is dropped, i.e. the element renders like a path rendered up to the error
    (SVG 1.1 §9.6/§9.7), and fewer than two points render nothing.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgGeometryServiceShapeErrors

/-- `CreateCirclePath` (the radius it draws, or no path). -/
def circlePath (r : Rat) : Option Rat := if r ≤ 0 then none else some r

theorem negative_radius_not_rendered (r : Rat) (h : r < 0) : circlePath r = none := by
  simp [circlePath]; grind

theorem positive_radius_rendered (r : Rat) (h : 0 < r) : circlePath r = some r := by
  simp [circlePath]; grind

/-- Pairing of `ToSKPoint(collection, i)` for `i = 0, 2, 4, …` while `i + 1 < Count`. -/
def pairs : List Rat → List (Rat × Rat)
  | x :: y :: rest => (x, y) :: pairs rest
  | _ => []

/-- `ToPath`: `Count < 4` (fewer than two points) creates no path. -/
def polyPath (coords : List Rat) : Option (List (Rat × Rat)) :=
  if coords.length < 4 then none else some (pairs coords)

theorem pairs_length : ∀ coords : List Rat, (pairs coords).length = coords.length / 2
  | [] => rfl
  | [_] => by simp [pairs]
  | _ :: _ :: rest => by simp [pairs, pairs_length rest]; omega

/-- An odd trailing coordinate is ignored: the points are exactly those of the complete pairs
    before it (rendering stops at the error, as for path data). -/
theorem odd_trailing_coordinate_ignored :
    ∀ (coords : List Rat) (x : Rat), coords.length % 2 = 0 → pairs (coords ++ [x]) = pairs coords
  | [], _, _ => rfl
  | [_], _, h => by simp at h
  | a :: b :: rest, x, h => by
    simp only [List.cons_append, pairs]
    rw [odd_trailing_coordinate_ignored rest x (by simp at h; omega)]

theorem odd_count_polygon_same_as_prefix (coords : List Rat) (x : Rat) (h : coords.length % 2 = 0)
    (hl : 4 ≤ coords.length) : polyPath (coords ++ [x]) = polyPath coords := by
  have h1 : ¬ (coords ++ [x]).length < 4 := by simp; omega
  have h2 : ¬ coords.length < 4 := by omega
  simp only [polyPath, h1, h2, ite_false, odd_trailing_coordinate_ignored coords x h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``negative_radius_not_rendered, .impl, "Svg.Model/SvgGeometryService", "src/Svg.Model/Services/SvgGeometryService.cs",
      "L315-L320", ["shapes.CircleElement#1", "element.circle"],
      "CreateCirclePath: a negative radius (an error) creates no path; the circle is not rendered."⟩,
    ⟨``positive_radius_rendered, .impl, "Svg.Model/SvgGeometryService", "src/Svg.Model/Services/SvgGeometryService.cs",
      "L315-L330", ["shapes.CircleElement"],
      "CreateCirclePath renders every positive radius."⟩,
    ⟨``pairs_length, .impl, "Svg.Model/PathingService", "src/Svg.Model/Services/PathingService.cs",
      "L507-L555", ["shapes.PolygonElement", "shapes.PolylineElement"],
      "SvgPointCollection.ToPath takes floor(count / 2) points."⟩,
    ⟨``odd_trailing_coordinate_ignored, .impl, "Svg.Model/PathingService", "src/Svg.Model/Services/PathingService.cs",
      "L507-L555", ["shapes.PolygonElement#1", "shapes.PolylineElement#1"],
      "An odd trailing coordinate is ignored: the points before the error are rendered, as for path data."⟩,
    ⟨``odd_count_polygon_same_as_prefix, .impl, "Svg.Model/PathingService", "src/Svg.Model/Services/PathingService.cs",
      "L507-L555", ["shapes.PolygonElement#1", "shapes.PolylineElement#1"],
      "A polygon/polyline with an odd coordinate count renders exactly like its error-free prefix."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgGeometryServiceShapeErrors

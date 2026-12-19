import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # SVG 1.1 §11.6 Markers

  * placement: `marker-start` on the first vertex, `marker-end` on the last, `marker-mid` on
    every other vertex; the `marker` shorthand sets all three;
  * `orient="auto"`: the direction bisecting the incoming and outgoing tangents (with unit
    tangents `u`, `v` the direction `u + v` makes equal angles with both); undetermined slope
    ⇒ angle 0;
  * the marker transform `translate(vertex) · rotate(orient) · scale(stroke-width) ·
    translate(-ref)` maps the reference point (`refX`, `refY`) onto the vertex;
  * defaults: `markerUnits=strokeWidth`, `markerWidth=markerHeight=3`, `orient=0`.
-/

namespace SvgSkiaLean.Spec.Painting.Markers
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

inductive MarkerKind | start | mid | stop
  deriving Repr, DecidableEq

/-- Which marker kinds go on vertex `i` of `n` vertices. -/
def markersAt (n i : Nat) : List MarkerKind :=
  (if i = 0 then [MarkerKind.start] else []) ++
  (if 0 < i ∧ i + 1 < n then [MarkerKind.mid] else []) ++
  (if i + 1 = n then [MarkerKind.stop] else [])

/-- All marker instances of a path with `n` vertices. -/
def allMarkers (n : Nat) : List MarkerKind := (List.range n).flatMap (markersAt n)

/-- First vertex: start; last: end; interior: mid; a single-vertex path gets both
    `marker-start` and `marker-end`. -/
theorem placement_rules (n i : Nat) (hi : 0 < i) (hn : i + 1 < n) :
    markersAt n 0 = [MarkerKind.start] ∧ markersAt 1 0 = [.start, .stop] ∧
    markersAt n i = [.mid] ∧ markersAt (i + 1) i = [.stop] := by
  refine ⟨?_, by decide, ?_, ?_⟩
  · unfold markersAt; simp only [show ¬ (0 < 0 ∧ 0 + 1 < n) by omega, show 0 + 1 ≠ n by omega]
    simp
  · unfold markersAt; simp only [show i ≠ 0 by omega, hi, hn, show i + 1 ≠ n by omega]; simp
  · unfold markersAt; simp only [show i ≠ 0 by omega, hi]; simp

/-- Examples: a 5-vertex path carries 1 start, 3 mid and 1 end marker. -/
theorem marker_counts :
    allMarkers 5 = [.start, .mid, .mid, .mid, .stop] ∧ allMarkers 1 = [.start, .stop] ∧
    allMarkers 0 = [] := by decide

/-- `marker` shorthand: sets start, mid and end to the same reference. -/
structure MarkerProps where
  start : Option String
  mid : Option String
  stop : Option String
  deriving Repr, DecidableEq

def markerShorthand (r : Option String) : MarkerProps := ⟨r, r, r⟩

theorem marker_shorthand_sets_all (r : Option String) :
    (markerShorthand r).start = r ∧ (markerShorthand r).mid = r ∧ (markerShorthand r).stop = r :=
  ⟨rfl, rfl, rfl⟩

def dot (u v : Point) : Rat := u.x * v.x + u.y * v.y

/-- Bisecting direction for `orient="auto"` from unit tangents. -/
def autoDirection (u v : Point) : Point := ⟨u.x + v.x, u.y + v.y⟩

/-- The auto direction makes equal angles with both unit tangents. -/
theorem auto_direction_bisects (u v : Point) (hu : dot u u = 1) (hv : dot v v = 1) :
    dot (autoDirection u v) u = dot (autoDirection u v) v := by
  simp only [dot, autoDirection] at *; grind

/-- For a smooth vertex (`u = v`) the auto direction is the tangent itself. -/
theorem auto_direction_smooth (u : Point) : autoDirection u u = ⟨2 * u.x, 2 * u.y⟩ := by
  simp only [autoDirection, Point.mk.injEq]; constructor <;> grind

/-- Marker placement transform; `k` = stroke-width for `markerUnits="strokeWidth"`,
    `1` for `userSpaceOnUse`; `(c, s)` = cos/sin of the orientation angle. -/
def markerTransform (vertex : Point) (c s k : Rat) (ref : Point) : Mat :=
  ((Mat.translate vertex.x vertex.y).concat (Mat.rotCS c s)).concat
    ((Mat.scale k k).concat (Mat.translate (-ref.x) (-ref.y)))

/-- The reference point `(refX, refY)` lands exactly on the vertex. -/
theorem ref_point_on_vertex (vertex ref : Point) (c s k : Rat) :
    (markerTransform vertex c s k ref).map ref = vertex := by
  simp only [markerTransform, map_concat]
  simp only [Mat.map, Mat.translate, Mat.rotCS, Mat.scale]
  obtain ⟨vx, vy⟩ := vertex
  simp only [Point.mk.injEq]; constructor <;> grind

/-- `markerUnits="strokeWidth"` scales marker content by the stroke width
    (distances from the reference point scale by `k` under a rotation). -/
theorem marker_scale (vertex ref p : Point) (c s k : Rat) (hcs : c * c + s * s = 1) :
    let q := (markerTransform vertex c s k ref).map p
    (q.x - vertex.x) * (q.x - vertex.x) + (q.y - vertex.y) * (q.y - vertex.y) =
      k * k * ((p.x - ref.x) * (p.x - ref.x) + (p.y - ref.y) * (p.y - ref.y)) := by
  simp only [markerTransform, Mat.concat, Mat.map, Mat.translate, Mat.rotCS, Mat.scale]
  have e : ∀ a b : Rat, (k * (c * a) + k * (-s * b)) * (k * (c * a) + k * (-s * b)) +
      (k * (s * a) + k * (c * b)) * (k * (s * a) + k * (c * b)) =
      k * k * (c * c + s * s) * (a * a + b * b) := by intro a b; grind
  have := e (p.x - ref.x) (p.y - ref.y)
  rw [hcs] at this
  grind

/-- Marker element attribute defaults. -/
structure MarkerAttrs where
  markerUnitsStrokeWidth : Bool := true
  markerWidth : Rat := 3
  markerHeight : Rat := 3
  refX : Rat := 0
  refY : Rat := 0
  /-- `none` = `auto`, `some a` = fixed angle in degrees. -/
  orient : Option Rat := some 0

theorem marker_defaults :
    ({} : MarkerAttrs).markerUnitsStrokeWidth = true ∧ ({} : MarkerAttrs).markerWidth = 3 ∧
    ({} : MarkerAttrs).markerHeight = 3 ∧ ({} : MarkerAttrs).orient = some 0 ∧
    ({} : MarkerAttrs).refX = 0 := ⟨rfl, rfl, rfl, rfl, rfl⟩

/-- Elements that can carry markers. -/
def markable : List String := ["path", "line", "polyline", "polygon"]

theorem markable_elements : markable.length = 4 ∧ !markable.contains "rect" := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let m := "spec:painting.html#MarkerProperties"
  let e := "spec:painting.html#MarkerElement"
  let alg := "spec:painting.html#MarkerAlgorithm"
  [ ⟨``placement_rules, .spec, s, m, "-",
      ["painting.MarkerProperties#1", "painting.MarkersIntroduction#1", "painting.MarkerProperties", "property.marker-start", "property.marker-mid",
       "property.marker-end", "painting.Markers"],
      "marker-start at the first vertex, marker-end at the last, marker-mid in between."⟩,
    ⟨``marker_counts, .spec, s, m, "-", ["painting.MarkerProperties", "painting.Markers"],
      "Marker instance counts per vertex count."⟩,
    ⟨``marker_shorthand_sets_all, .spec, s, m, "-", ["painting.MarkerProperties#5", "painting.MarkerProperties", "property.marker"],
      "The marker shorthand sets start, mid and end markers."⟩,
    ⟨``auto_direction_bisects, .spec, s, e, "-",
      ["painting.MarkerElement#2", "painting.MarkerElement", "attribute.orient", "painting.MarkerAlgorithm"],
      "orient=auto bisects incoming and outgoing tangents."⟩,
    ⟨``auto_direction_smooth, .spec, s, e, "-", ["attribute.orient"],
      "At a smooth vertex orient=auto follows the tangent."⟩,
    ⟨``ref_point_on_vertex, .spec, s, alg, "-",
      ["painting.MarkerAlgorithm", "attribute.refX", "attribute.refY", "element.marker"],
      "The marker transform maps (refX, refY) onto the vertex."⟩,
    ⟨``marker_scale, .spec, s, alg, "-",
      ["painting.MarkerAlgorithm", "attribute.markerUnits", "painting.MarkersIntroduction"],
      "markerUnits=strokeWidth scales marker contents by stroke-width."⟩,
    ⟨``marker_defaults, .spec, s, e, "-",
      ["painting.MarkerElement", "attribute.markerWidth", "attribute.markerHeight",
       "attribute.markerUnits", "painting.InterfaceSVGMarkerElement"],
      "marker defaults: strokeWidth units, 3x3 viewport, orient 0, ref (0,0)."⟩,
    ⟨``markable_elements, .spec, s, m, "-", ["painting.MarkerProperties"],
      "Markers apply to path, line, polyline and polygon only."⟩ ]

end SvgSkiaLean.Spec.Painting.Markers

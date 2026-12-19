import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Paths.PathData

/-!
  # SVG 1.1 §9.3–9.7 `circle`, `ellipse`, `line`, `polyline`, `polygon`

  Equivalent paths (circle/ellipse as four arcs starting at "3 o'clock"), size validity
  (negative = error, zero = not rendered), the `points` coordinate-pair rule (an odd number of
  coordinates is an error; like a path in error, the complete pairs before the error are kept),
  `polygon = polyline + closepath`, and lines are never filled.
-/

namespace SvgSkiaLean.Spec.Shapes.BasicShapes
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Spec.Paths.PathData

/-- `circle` as four arcs: 3 → 6 → 9 → 12 → 3 o'clock (sweep-flag 1, y-down). -/
def circlePath (cx cy r : Rat) : List Seg :=
  [.moveTo ⟨cx + r, cy⟩, .arc r r 0 false true ⟨cx, cy + r⟩, .arc r r 0 false true ⟨cx - r, cy⟩,
   .arc r r 0 false true ⟨cx, cy - r⟩, .arc r r 0 false true ⟨cx + r, cy⟩, .close]

/-- `ellipse` analogously with radii `rx`, `ry`. -/
def ellipsePath (cx cy rx ry : Rat) : List Seg :=
  [.moveTo ⟨cx + rx, cy⟩, .arc rx ry 0 false true ⟨cx, cy + ry⟩,
   .arc rx ry 0 false true ⟨cx - rx, cy⟩, .arc rx ry 0 false true ⟨cx, cy - ry⟩,
   .arc rx ry 0 false true ⟨cx + rx, cy⟩, .close]

def segPoint : Seg → Option Point
  | .moveTo p | .lineTo p | .cubic _ _ p | .quad _ p | .arc _ _ _ _ _ p => some p
  | .close => none

/-- Every vertex of the ellipse path lies on the ellipse `ry²(x-cx)² + rx²(y-cy)² = rx²ry²`,
    the path starts at 3 o'clock and is closed. A circle is the case `rx = ry = r`. -/
theorem ellipse_path_on_curve (cx cy rx ry : Rat) :
    (∀ s ∈ ellipsePath cx cy rx ry, ∀ p, segPoint s = some p →
      ry * ry * ((p.x - cx) * (p.x - cx)) + rx * rx * ((p.y - cy) * (p.y - cy)) =
        rx * rx * (ry * ry)) ∧
    (ellipsePath cx cy rx ry).head? = some (.moveTo ⟨cx + rx, cy⟩) ∧
    circlePath cx cy rx = ellipsePath cx cy rx rx := by
  refine ⟨?_, rfl, rfl⟩
  intro s hs p hp
  simp only [ellipsePath, List.mem_cons, List.not_mem_nil, or_false] at hs
  rcases hs with rfl | rfl | rfl | rfl | rfl | rfl <;>
    simp only [segPoint, Option.some.injEq, reduceCtorEq] at hp <;> subst hp <;> grind

/-- Rendering status shared by `circle` (`r`) and `ellipse` (`rx`, `ry`). -/
def radiusRenders (rs : List Rat) : Option Bool :=
  if rs.any (· < 0) then none else some (rs.all (0 < ·))

theorem radius_renders_spec (r rx ry : Rat) :
    (radiusRenders [r] = none ↔ r < 0) ∧ (radiusRenders [r] = some true ↔ 0 < r) ∧
    (radiusRenders [rx, ry] = some false ↔ (0 ≤ rx ∧ 0 ≤ ry ∧ (rx = 0 ∨ ry = 0))) := by
  simp only [radiusRenders, List.any_cons, List.any_nil, List.all_cons, List.all_nil,
    Bool.or_false, Bool.and_true]
  refine ⟨?_, ?_, ?_⟩ <;> (repeat' split) <;> simp_all <;> grind

/-- `line` as a path; lines are one-dimensional and never filled. -/
def linePath (x1 y1 x2 y2 : Rat) : List Seg := [.moveTo ⟨x1, y1⟩, .lineTo ⟨x2, y2⟩]

def isFillable (element : String) : Bool := element != "line"

/-- `points`: pair up coordinates; `(pairs, ok)` where `ok = false` for an odd count. -/
def pairUp : List Rat → List Point × Bool
  | [] => ([], true)
  | [_] => ([], false)
  | x :: y :: rest => let r := pairUp rest; (⟨x, y⟩ :: r.1, r.2)

theorem pair_up_spec (cs : List Rat) :
    (pairUp cs).2 = (cs.length % 2 == 0) ∧ (pairUp cs).1.length = cs.length / 2 := by
  induction cs using pairUp.induct with
  | case1 => simp [pairUp]
  | case2 => simp [pairUp]
  | case3 x y rest ih =>
    simp only [pairUp, List.length_cons]
    refine ⟨?_, ?_⟩
    · rw [ih.1]; congr 1; omega
    · simp only [ih.2]; omega

/-- `polyline`: moveto first pair, lineto each later pair. -/
def polylinePath : List Point → List Seg
  | [] => []
  | p :: ps => .moveTo p :: ps.map Seg.lineTo

/-- `polygon` = `polyline` + closepath. -/
def polygonPath (ps : List Point) : List Seg :=
  if ps.isEmpty then [] else polylinePath ps ++ [.close]

theorem poly_paths_spec (p : Point) (ps : List Point) :
    (polylinePath (p :: ps)).length = ps.length + 1 ∧
    polygonPath (p :: ps) = polylinePath (p :: ps) ++ [.close] ∧
    polylinePath [] = [] ∧ linePath p.x p.y p.x p.y = polylinePath [p, p] ∧
    isFillable "line" = false ∧ isFillable "polyline" = true := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide⟩ <;> simp [polylinePath, polygonPath, linePath]

/-- The polygon01 star of the specification has 6 coordinate pairs, an even count. -/
theorem points_example :
    (pairUp [350, 75, 379, 161, 469, 161, 397, 215, 423, 301, 350]).2 = false ∧
    (pairUp [350, 75, 379, 161]).1 = [⟨350, 75⟩, ⟨379, 161⟩] := by
  refine ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Shapes"
  [ ⟨``ellipse_path_on_curve, .spec, s, "spec:shapes.html#EllipseElement", "-",
      ["shapes.EllipseElement", "shapes.CircleElement", "element.ellipse", "element.circle",
       "attribute.cx", "attribute.cy", "attribute.r", "attribute.rx", "attribute.ry",
       "shapes.InterfaceSVGCircleElement", "shapes.InterfaceSVGEllipseElement"],
      "Circle/ellipse equivalent paths start at 3 o'clock and stay on the curve."⟩,
    ⟨``radius_renders_spec, .spec, s, "spec:shapes.html#CircleElement", "-",
      ["shapes.CircleElement#1", "shapes.EllipseElement#1", "shapes.CircleElement", "shapes.EllipseElement", "attribute.r"],
      "Negative radius is an error; a zero radius disables rendering."⟩,
    ⟨``pair_up_spec, .spec, s, "spec:shapes.html#PointsBNF", "-",
      ["shapes.PolylineElement#1", "shapes.PolygonElement#1", "shapes.PointsBNF", "attribute.points", "shapes.InterfaceSVGAnimatedPoints"],
      "points pairs coordinates; an odd count is an error (complete pairs kept)."⟩,
    ⟨``poly_paths_spec, .spec, s, "spec:shapes.html#PolygonElement", "-",
      ["shapes.PolylineElement", "shapes.PolygonElement", "shapes.LineElement", "element.line",
       "element.polyline", "element.polygon", "attribute.x1", "attribute.y1", "attribute.x2",
       "attribute.y2", "shapes.InterfaceSVGLineElement", "shapes.InterfaceSVGPolylineElement",
       "shapes.InterfaceSVGPolygonElement", "shapes.DOMInterfaces", "shapes.Chapter"],
      "polyline = M + L*, polygon = polyline + z, line = M L and is never filled."⟩,
    ⟨``points_example, .spec, s, "spec:shapes.html#PointsBNF", "-", ["shapes.PointsBNF"],
      "A trailing lone coordinate makes the points list erroneous."⟩ ]

end SvgSkiaLean.Spec.Shapes.BasicShapes

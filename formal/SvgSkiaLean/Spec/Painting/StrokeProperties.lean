import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Painting.Dashes
import SvgSkiaLean.Spec.Painting.Stroke
import SvgSkiaLean.Spec.Paths.PathLength
import SvgSkiaLean.Spec.Shapes.Rect
import SvgSkiaLean.Spec.Shapes.BasicShapes

/-!
  # SVG 1.1 §11.4 Stroke properties: direction, distances, paint servers, degenerate subpaths

  * dashing starts where the element's geometry starts (the first point of its equivalent
    path: `(x + rx, y)` for `rect`, 3 o'clock for `circle`) with the first dash;
  * dash positions are distances along the path (`PathLength.totalLength`, additive over
    segments);
  * stroking with a paint server paints, at every point of the stroke outline, exactly what
    filling the outline region with that server paints;
  * a subpath consisting of a single moveto is not stroked; a zero-length subpath is stroked
    (as a dot/square) only with `round`/`square` caps.
-/

namespace SvgSkiaLean.Spec.Painting.StrokeProperties
open SvgSkiaLean.Spec.Painting.Dashes
open SvgSkiaLean.Spec.Painting.Stroke
open SvgSkiaLean.Spec.Paths.PathData
open SvgSkiaLean.Spec.Paths.PathLength

theorem dash_starts_at_element_start (x y w h rx ry cx cy r l : Rat) (ls : List Rat) (hl : 0 < l) :
    (SvgSkiaLean.Spec.Shapes.Rect.rectPath x y w h rx ry).head? = some (.moveTo ⟨x + rx, y⟩) ∧
    (SvgSkiaLean.Spec.Shapes.BasicShapes.circlePath cx cy r).head? = some (.moveTo ⟨cx + r, cy⟩) ∧
    dashOn (l :: ls) 0 0 = true :=
  ⟨rfl, rfl, starts_with_dash l ls hl⟩

/-- Dash state at the start of segment list `b` that follows `a`. -/
def dashAtJoin (o : LengthOracle) (ds : List Rat) (off : Rat) (a : List Seg) : Bool :=
  dashOn ds off (totalLength o a)

theorem dash_uses_distance_along_path (o : LengthOracle) (ds : List Rat) (off d : Rat)
    (a b : List Seg) :
    dashOn ds off (totalLength o (a ++ b) + d) = dashOn ds off (totalLength o a + (totalLength o b + d)) ∧
    dashAtJoin o ds off [] = dashOn ds off 0 := by
  refine ⟨?_, ?_⟩
  · rw [total_length_append]; congr 1; grind
  · simp [dashAtJoin, totalLength]

/-- Paint at point `p` of a region painted by `src` over background `bg`. -/
def paintRegion {P C : Type} (inside : P → Bool) (src : P → C) (bg : C) (p : P) : C :=
  if inside p then src p else bg

/-- Stroking geometry `g` with a paint server resolved for `g`. -/
def strokeWithServer {G P C : Type} (outline : G → P → Bool) (server : G → P → C) (bg : C)
    (g : G) : P → C :=
  paintRegion (outline g) (server g) bg

theorem stroke_paint_server_equals_fill {G P C : Type} (outline : G → P → Bool)
    (server : G → P → C) (bg : C) (g : G) (p : P) :
    strokeWithServer outline server bg g p = paintRegion (outline g) (server g) bg p ∧
    (outline g p = false → strokeWithServer outline server bg g p = bg) := by
  refine ⟨rfl, fun h => ?_⟩
  simp [strokeWithServer, paintRegion, h]

/-- Whether a subpath starting at `start` and continuing through `pts` (linetos/closepath
    endpoints) is stroked. -/
def subpathStroked (cap : LineCap) (start : Rat × Rat) (pts : List (Rat × Rat)) : Bool :=
  if pts.isEmpty then false
  else if pts.all (· == start) then zeroLengthPainted cap else true

theorem degenerate_subpaths (cap : LineCap) (p q : Rat × Rat) (hpq : q ≠ p) :
    subpathStroked cap p [] = false ∧
    subpathStroked .butt p [p] = false ∧ subpathStroked .round p [p, p] = true ∧
    subpathStroked .square p [p] = true ∧ subpathStroked cap p [q] = true := by
  refine ⟨rfl, ?_, ?_, ?_, ?_⟩ <;> simp [subpathStroked, zeroLengthPainted, hpq]

/-- `stroke-miterlimit`: a number ≥ 1 is valid; any other value is an error. -/
def miterlimitStatus (v : Rat) : Option Rat := if 1 ≤ v then some v else none

theorem miterlimit_at_least_one (v : Rat) :
    (miterlimitStatus v = some v ↔ 1 ≤ v) ∧ (v < 1 → miterlimitStatus v = none) := by
  unfold miterlimitStatus
  constructor
  · split <;> simp_all
  · intro h; have : ¬(1 ≤ v) := by grind
    simp [this]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let a := "spec:painting.html#StrokeProperties"
  [ ⟨``dash_starts_at_element_start, .spec, s, a, "-", ["painting.StrokeProperties#1"],
      "Dashing starts at the element's start point (rect (x+rx,y), circle 3 o'clock) with a dash."⟩,
    ⟨``dash_uses_distance_along_path, .spec, s, a, "-", ["painting.StrokeProperties#2"],
      "Dash positions use the additive distance-along-a-path measure."⟩,
    ⟨``stroke_paint_server_equals_fill, .spec, s, a, "-", ["painting.StrokeProperties#3"],
      "Stroking with a paint server equals filling the stroke outline with it."⟩,
    ⟨``degenerate_subpaths, .spec, s, a, "-",
      ["painting.StrokeProperties#4", "painting.StrokeProperties#5",
       "implnote.PathElementImplementationNotes#5"],
      "A lone moveto is never stroked; zero-length subpaths only with round/square caps."⟩,
    ⟨``miterlimit_at_least_one, .spec, "Spec/Painting", "spec:painting.html#StrokeProperties", "-",
      ["painting.StrokeProperties#7", "painting.StrokeProperties#8", "property.stroke-miterlimit"],
      "stroke-miterlimit must be a number >= 1; any other value is an error."⟩ ]

end SvgSkiaLean.Spec.Painting.StrokeProperties

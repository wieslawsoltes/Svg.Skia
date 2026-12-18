import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/PathingService.cs — path data to paths, path point types

  `ToPath(segments)` converts SVG path data (SVG 1.1 §8.3): path data must start with a moveto
  (otherwise no path), a trailing moveto is dropped, arcs with a zero radius become lines and
  arcs with coincident end points are omitted (§F.6.2), smooth curves reflect the previous
  control point or use the current point, `closepath` returns to the subpath start, and a path
  without any drawing command is no path. `M L… Z` paths with at least three points become a
  closed polygon. `GetPathTypes` lists points with GDI+-style types (start 0, line 1, Bézier 3,
  close flag 0x80) for marker placement.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PathingSegments

abbrev Pt := Int × Int

/-! ## GetPathTypes (L25-L161), AppendRoundRectPathTypes (L163-L188), AppendOvalPathTypes (L190-L210) -/

inductive Cmd where
  | moveTo (p : Pt)
  | lineTo (p : Pt)
  | cubicTo (a b c : Pt)
  | quadTo (a b : Pt)
  | arcTo (p : Pt)
  | close
  | rect (tl tr br bl : Pt)
  | poly (pts : List Pt) (closed : Bool)

def closeFlag : Nat := 0x80

/-- Mark the last entry as closing its subpath; `none` models the out-of-range index. -/
def markClosed : List (Pt × Nat) → Option (List (Pt × Nat))
  | [] => none
  | xs => some (xs.dropLast ++ xs.getLast?.toList.map fun (p, t) => (p, t ||| closeFlag))

def typesOf (acc : List (Pt × Nat)) : Cmd → Option (List (Pt × Nat))
  | .moveTo p => some (acc ++ [(p, 0)])
  | .lineTo p => some (acc ++ [(p, 1)])
  | .cubicTo a b c => some (acc ++ [(a, 3), (b, 3), (c, 3)])
  | .quadTo a b => some (acc ++ [(a, 3), (b, 3)])
  | .arcTo p => some (acc ++ [(p, 3)])
  | .close => markClosed acc
  | .rect tl tr br bl => some (acc ++ [(tl, 0), (tr, 1), (br, 1), (bl, 1 ||| closeFlag)])
  | .poly [] _ => some acc
  | .poly (p :: ps) c =>
    let xs := acc ++ (p, 0) :: ps.map (·, 1)
    if c then markClosed xs else some xs

def pathTypes (cmds : List Cmd) : Option (List (Pt × Nat)) :=
  cmds.foldlM typesOf []

theorem path_types_triangle :
    pathTypes [.moveTo (0, 0), .lineTo (1, 0), .lineTo (1, 1), .close] =
      some [((0, 0), 0), ((1, 0), 1), ((1, 1), 129)] := by decide

theorem path_types_rect_four (a b c d : Pt) : (pathTypes [.rect a b c d]).map List.length = some 4 := by
  simp [pathTypes, typesOf]

theorem path_types_poly_closed :
    pathTypes [.poly [(0, 0), (2, 0), (2, 2)] true] = some [((0, 0), 0), ((2, 0), 1), ((2, 2), 129)] := by decide

/-- A leading close has no point to mark (the C# indexer would throw). -/
theorem path_types_leading_close : pathTypes [.close] = none := rfl

/-- Point counts of a round rectangle (4 when a radius is 0, else 4 corners × 3 + 5) and of an
    oval (0 when degenerate, else 1 + 4 × 3). -/
def roundRectTypeCount (rx ry : Rat) : Nat := if rx ≤ 0 || ry ≤ 0 then 4 else 1 + 1 + 3 + 1 + 3 + 1 + 3 + 1 + 3

def ovalTypeCount (w h : Rat) : Nat := if w ≤ 0 || h ≤ 0 then 0 else 1 + 4 * 3

theorem round_rect_type_counts (ry : Rat) : roundRectTypeCount 0 ry = 4 ∧ roundRectTypeCount 1 1 = 17 := by
  constructor
  · simp [roundRectTypeCount]
  · decide +kernel

theorem oval_type_counts (h : Rat) : ovalTypeCount 0 h = 0 ∧ ovalTypeCount 2 1 = 13 := by
  constructor
  · simp [ovalTypeCount]
  · decide +kernel

/-! ## ToPath(segments) (L253-L434) -/

/-- Path data segments in absolute coordinates; `smoothCubic`/`smoothQuad` omit the first
    control point; `arc` carries its radii. -/
inductive Seg where
  | move (p : Pt)
  | line (p : Pt)
  | cubic (c1 c2 e : Pt)
  | smoothCubic (c2 e : Pt)
  | quad (c e : Pt)
  | arc (rx ry : Int) (e : Pt)
  | close

inductive Out where
  | moveTo (p : Pt)
  | lineTo (p : Pt)
  | cubicTo (c1 c2 e : Pt)
  | quadTo (c e : Pt)
  | arcTo (e : Pt)
  | close
  deriving DecidableEq

structure St where
  out : List Out
  cur : Pt
  start : Pt
  hasCur : Bool
  drawn : Bool
  lastC2 : Option Pt

def reflect (p m : Pt) : Pt := (2 * m.1 - p.1, 2 * m.2 - p.2)

/-- One segment; `none` aborts (drawing before any moveto). -/
def step (st : St) : Seg → Option St
  | .move p => some ⟨st.out ++ [.moveTo p], p, p, true, st.drawn, none⟩
  | .line p => if !st.hasCur then none else some ⟨st.out ++ [.lineTo p], p, st.start, true, true, none⟩
  | .cubic c1 c2 e => if !st.hasCur then none else some ⟨st.out ++ [.cubicTo c1 c2 e], e, st.start, true, true, some c2⟩
  | .smoothCubic c2 e =>
    if !st.hasCur then none
    else
      let c1 := match st.lastC2 with
        | some l => reflect l st.cur
        | none => st.cur
      some ⟨st.out ++ [.cubicTo c1 c2 e], e, st.start, true, true, some c2⟩
  | .quad c e => if !st.hasCur then none else some ⟨st.out ++ [.quadTo c e], e, st.start, true, true, none⟩
  | .arc rx ry e =>
    if !st.hasCur then none
    else
      let o := if rx ≤ 0 || ry ≤ 0 then [.lineTo e] else if e = st.cur then [] else [.arcTo e]
      some ⟨st.out ++ o, e, st.start, true, true, none⟩
  | .close => if !st.hasCur then some st else some ⟨st.out ++ [.close], st.start, st.start, true, true, none⟩

def run (st : St) (segs : List Seg) : Option St := segs.foldlM step st

def init : St := ⟨[], (0, 0), (0, 0), false, false, none⟩

/-- A trailing moveto returns the path built so far at once (skipping the final check that a
    path with a current point but no drawing command is no path). -/
def toPath (segs : List Seg) : Option (List Out) :=
  if segs = [] then none
  else match segs.getLast? with
    | some (.move _) => (run init segs.dropLast).map (·.out)
    | _ =>
      match run init segs with
      | none => none
      | some st => if st.hasCur && !st.drawn then none else some st.out

theorem to_path_empty : toPath [] = none := rfl

theorem to_path_line_first (p : Pt) : toPath [.line p] = none := rfl

/-- Only movetos: the early return keeps every moveto but the last, without any drawing. -/
theorem to_path_moves_only : toPath [.move (0, 0), .move (1, 1), .move (2, 2)] = some [.moveTo (0, 0), .moveTo (1, 1)] := by
  decide

theorem to_path_trailing_move_dropped :
    toPath [.move (0, 0), .line (1, 0), .move (5, 5)] = some [.moveTo (0, 0), .lineTo (1, 0)] := by decide

theorem to_path_zero_radius_arc :
    toPath [.move (0, 0), .arc 0 5 (4, 0)] = some [.moveTo (0, 0), .lineTo (4, 0)] ∧
    toPath [.move (0, 0), .line (4, 0), .arc 3 3 (4, 0)] = some [.moveTo (0, 0), .lineTo (4, 0)] := by decide

theorem to_path_smooth_cubic :
    toPath [.move (0, 0), .cubic (1, 1) (2, 1) (3, 0), .smoothCubic (5, 1) (6, 0)] =
      some [.moveTo (0, 0), .cubicTo (1, 1) (2, 1) (3, 0), .cubicTo (4, -1) (5, 1) (6, 0)] ∧
    toPath [.move (0, 0), .smoothCubic (5, 1) (6, 0)] = some [.moveTo (0, 0), .cubicTo (0, 0) (5, 1) (6, 0)] := by
  decide

theorem to_path_close_returns :
    toPath [.move (1, 1), .line (3, 1), .close, .line (1, 5)] =
      some [.moveTo (1, 1), .lineTo (3, 1), .close, .lineTo (1, 5)] := by decide

/-! ## TryCreateClosedLinePath (L436-L497) -/

/-- `M L… Z` with at least three points becomes a closed polygon of those points. -/
def closedLinePolygon : List Seg → Option (List Pt)
  | .move p :: rest =>
    match rest.reverse with
    | .close :: middle =>
      let lines := middle.reverse.filterMap fun
        | .line q => some q
        | _ => none
      if lines.length = middle.length && 2 ≤ lines.length then some (p :: lines) else none
    | _ => none
  | _ => none

theorem closed_line_triangle :
    closedLinePolygon [.move (0, 0), .line (4, 0), .line (4, 4), .close] = some [(0, 0), (4, 0), (4, 4)] := by decide

theorem closed_line_rejects :
    closedLinePolygon [.move (0, 0), .line (4, 0), .close] = none ∧
    closedLinePolygon [.move (0, 0), .line (4, 0), .quad (5, 5) (4, 4), .close] = none ∧
    closedLinePolygon [.move (0, 0), .line (4, 0), .line (4, 4)] = none := by decide

/-! ## Shapes (L636-L688) -/

def circlePath (r : Rat) (c : Rat × Rat) : Option (Rat × Rat × Rat) := if r ≤ 0 then none else some (c.1, c.2, r)

theorem circle_path_nonpositive (c : Rat × Rat) : circlePath 0 c = none ∧ circlePath (-1) c = none := by
  constructor
  · simp [circlePath]
  · have : (-1 : Rat) ≤ 0 := by decide +kernel
    simp [circlePath, this]

/-- `ToPath(SvgEllipse)` is the equivalent path of `SvgGeometryService`. -/
def ellipsePath {α : Type} (equivalent : Bool × Option α) : Option α := if equivalent.1 then equivalent.2 else none

theorem ellipse_path_delegates {α : Type} (p : Option α) : ellipsePath (true, p) = p ∧ ellipsePath (false, p) = none :=
  ⟨rfl, rfl⟩

/-- `ToPath(SvgLine)`: always a two-command path, even for a zero-length line. -/
def linePath (a b : Pt) : List Out := [.moveTo a, .lineTo b]

theorem line_path_zero_length (a : Pt) : linePath a a = [.moveTo a, .lineTo a] := rfl

/-- `NearlyEqual` with `float.Epsilon` modelled as exact equality. -/
def nearlyEqual (a b : Pt) : Bool := a == b

theorem nearly_equal_refl (a : Pt) : nearlyEqual a a = true := by simp [nearlyEqual]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PathingService"
  let f := "src/Svg.Model/Services/PathingService.cs"
  [ ⟨``path_types_triangle, .impl, s, f, "L25-L161", ["painting.Markers"], "Close flags the last point."⟩,
    ⟨``path_types_rect_four, .impl, s, f, "L25-L161", ["painting.Markers"], "Rectangles add four points."⟩,
    ⟨``path_types_poly_closed, .impl, s, f, "L25-L161", ["painting.Markers"], "Closed polygons flag the last point."⟩,
    ⟨``path_types_leading_close, .impl, s, f, "L25-L161", ["painting.Markers"], "A leading close has nothing to mark."⟩,
    ⟨``round_rect_type_counts, .impl, s, f, "L163-L188", ["painting.Markers"], "Round rectangles add 4 or 17 points."⟩,
    ⟨``oval_type_counts, .impl, s, f, "L190-L210", ["painting.Markers"], "Ovals add 0 or 13 points."⟩,
    ⟨``to_path_empty, .impl, s, f, "L253-L434", ["paths.PathData"], "Empty path data gives no path."⟩,
    ⟨``to_path_line_first, .impl, s, f, "L253-L434", ["paths.PathDataMovetoCommands"], "Path data must start with moveto."⟩,
    ⟨``to_path_moves_only, .impl, s, f, "L253-L434", ["paths.PathDataMovetoCommands"], "Only movetos give a moveto-only path."⟩,
    ⟨``to_path_trailing_move_dropped, .impl, s, f, "L253-L434", ["paths.PathDataMovetoCommands"], "A trailing moveto is dropped."⟩,
    ⟨``to_path_zero_radius_arc, .impl, s, f, "L253-L434", ["implnote.ArcOutOfRangeParameters"], "Degenerate arcs are lines or omitted."⟩,
    ⟨``to_path_smooth_cubic, .impl, s, f, "L253-L434", ["paths.PathDataCubicBezierCommands"], "Smooth cubics reflect the control."⟩,
    ⟨``to_path_close_returns, .impl, s, f, "L253-L434", ["paths.PathDataClosePathCommand"], "closepath returns to the start."⟩,
    ⟨``closed_line_triangle, .impl, s, f, "L436-L497", ["paths.PathDataLinetoCommands"], "M L L Z becomes a polygon."⟩,
    ⟨``closed_line_rejects, .impl, s, f, "L436-L497", ["paths.PathDataLinetoCommands"], "Other shapes keep the general path."⟩,
    ⟨``circle_path_nonpositive, .impl, s, f, "L568-L588", ["shapes.CircleElement"], "r ≤ 0 gives no path."⟩,
    ⟨``ellipse_path_delegates, .impl, s, f, "L590-L595", ["shapes.EllipseElement"], "Ellipses use the equivalent path."⟩,
    ⟨``line_path_zero_length, .impl, s, f, "L597-L614", ["shapes.LineElement"], "Lines always have a path."⟩,
    ⟨``nearly_equal_refl, .impl, s, f, "L616-L620", ["implnote.ArcOutOfRangeParameters"], "A point equals itself."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PathingSegments

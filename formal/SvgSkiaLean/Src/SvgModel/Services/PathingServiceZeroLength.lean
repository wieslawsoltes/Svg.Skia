import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/PathingService.cs — `ToPath(SvgPathSegmentList, …)`: degenerate
  subpaths

  SVG 1.1 §11.4 / Appendix F.5: a subpath consisting of a single moveto is not stroked; a
  zero-length subpath is stroked with round/square caps (a dot/square at the point) and not with
  butt caps.

  * `ToPath` drops a trailing moveto (`if (isLast) return skPath;`) and returns no path at all
    when the segments contain a moveto but no line/curve/closepath (`hasCurrentPoint &&
    hasRenderableCommand == false`). Lines and curves are emitted unconditionally — a zero-length
    `L`/`c` is kept as a degenerate `LineTo`/`CubicTo`, never merged away.
  * `GetStrokePaint` maps `stroke-linecap` round/square/butt to `SKStrokeCap` and
    `SkiaModel.ToSKStrokeCap` (src/Svg.Skia/SkiaModel.cs) maps them one-to-one to SkiaSharp, so the
    degenerate segment reaches Skia's stroker with the author's cap (which draws caps for
    zero-length segments and nothing for butt caps).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.PathingServiceZeroLength

/-- Absolute path segments (moveto, lineto, closepath). -/
inductive Seg | move (x y : Int) | line (x y : Int) | close
  deriving DecidableEq, Repr

/-- Emitted `SKPath` commands. -/
inductive Cmd | moveTo (x y : Int) | lineTo (x y : Int) | close
  deriving DecidableEq, Repr

/-- The loop of `ToPath`; state = (emitted, hasCurrentPoint, hasRenderableCommand). A trailing
    moveto returns immediately with the commands emitted so far. -/
def loop : List Seg → List Cmd → Bool → Bool → Option (List Cmd × Bool × Bool)
  | [], acc, hc, hr => some (acc, hc, hr)
  | [.move _ _], acc, hc, hr => some (acc, hc, hr)
  | .move x y :: rest, acc, _, hr => loop rest (acc ++ [.moveTo x y]) true hr
  | .line x y :: rest, acc, hc, _ => if hc then loop rest (acc ++ [.lineTo x y]) hc true else none
  | .close :: rest, acc, hc, hr =>
    if hc then loop rest (acc ++ [.close]) hc true else loop rest acc hc hr

/-- `ToPath`: no geometry when only movetos were seen. -/
def toPath (segs : List Seg) : Option (List Cmd) :=
  match loop segs [] false false with
  | some (acc, hc, hr) => if hc && !hr then none else some acc
  | none => none

/-- A path made of a single moveto has no geometry, so nothing is stroked. -/
theorem single_moveto_not_stroked (x y : Int) : toPath [.move x y] = some [] := rfl

/-- Movetos alone (several single-moveto subpaths) produce no path. -/
theorem movetos_only_no_path (x y u v : Int) : toPath [.move x y, .move u v, .move x y] = none := rfl

/-- A zero-length line subpath is kept as a degenerate segment for the stroker. -/
theorem zero_length_line_kept (x y : Int) :
    toPath [.move x y, .line x y] = some [.moveTo x y, .lineTo x y] := rfl

/-- `M x y Z` is kept as a closed zero-length contour. -/
theorem zero_length_close_kept (x y : Int) :
    toPath [.move x y, .close] = some [.moveTo x y, .close] := rfl

/-- The loop never drops a line segment once a current point exists. -/
theorem loop_lines (ps : List (Int × Int)) : ∀ (acc : List Cmd) (hr : Bool),
    loop (ps.map (fun p => Seg.line p.1 p.2)) acc true hr =
      some (acc ++ ps.map (fun p => Cmd.lineTo p.1 p.2), true, hr || !ps.isEmpty) := by
  induction ps with
  | nil => intro acc hr; simp [loop]
  | cons p ps ih => intro acc hr; simp [loop, ih]

/-- Every line segment after a moveto is emitted, whatever its length. -/
theorem lines_never_dropped (x y : Int) (p : Int × Int) (ps : List (Int × Int)) :
    toPath (.move x y :: (p :: ps).map (fun p => .line p.1 p.2)) =
      some (.moveTo x y :: (p :: ps).map (fun p => .lineTo p.1 p.2)) := by
  simp [toPath, loop, loop_lines]

/-! ## Line caps -/

inductive LineCap | butt | round | square | other
  deriving DecidableEq, Repr

inductive SkCap | butt | round | square
  deriving DecidableEq, Repr

/-- `GetStrokePaint`: `Round → Round`, `Square → Square`, `_ → Butt`. -/
def sceneCap : LineCap → SkCap
  | .round => .round
  | .square => .square
  | _ => .butt

/-- `SkiaModel.ToSKStrokeCap` (shim → SkiaSharp), the identity on the three caps. -/
def skiaCap : SkCap → SkCap
  | .butt => .butt
  | .round => .round
  | .square => .square

/-- The author's round/square/butt cap reaches the Skia stroker unchanged. -/
theorem cap_reaches_stroker :
    skiaCap (sceneCap .round) = .round ∧ skiaCap (sceneCap .square) = .square ∧
    skiaCap (sceneCap .butt) = .butt := ⟨rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/PathingService"
  let file := "src/Svg.Model/Services/PathingService.cs"
  [ ⟨``single_moveto_not_stroked, .impl, s, file, "L280-L301", ["painting.StrokeProperties#4"],
      "A subpath that is a single moveto yields no geometry and is not stroked."⟩,
    ⟨``movetos_only_no_path, .impl, s, file, "L428-L431", ["painting.StrokeProperties#4"],
      "Movetos alone produce no path."⟩,
    ⟨``zero_length_line_kept, .impl, s, file, "L303-L315",
      ["painting.StrokeProperties#5", "implnote.PathElementImplementationNotes#5"],
      "A zero-length line subpath is kept for the stroker (caps for round/square)."⟩,
    ⟨``zero_length_close_kept, .impl, s, file, "L412-L424", ["painting.StrokeProperties#5"],
      "M x y Z is kept as a zero-length closed contour."⟩,
    ⟨``lines_never_dropped, .impl, s, file, "L303-L315", ["paths.PathDataGeneralInformation"],
      "Line segments are never dropped, whatever their length."⟩,
    ⟨``cap_reaches_stroker, .impl, "Svg.Skia/SkiaModel", "src/Svg.Skia/SkiaModel.cs", "L168-L177",
      ["painting.StrokeProperties#5", "implnote.PathElementImplementationNotes#5",
       "property.stroke-linecap"],
      "stroke-linecap round/square/butt reaches the Skia stroker unchanged."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.PathingServiceZeroLength

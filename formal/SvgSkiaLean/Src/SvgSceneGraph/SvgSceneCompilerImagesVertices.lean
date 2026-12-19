import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs — image sizing and marker vertices

  * `ResolveImageAutoSize`: a missing `width`/`height` on `<image>` takes the intrinsic size, or the
    intrinsic aspect ratio when the other dimension is given (SVG 2 auto-sizing, as in browsers).
  * Direct image models and the opt-in broken-image placeholder need a non-empty destination.
  * `CreateMarkerVertices`: one marker vertex per path vertex (SVG 1.1 §11.6.2 — markers sit at
    every vertex, `closepath` adds the start vertex again when the path did not return to it),
    with drawing commands ignored before the first `moveto`; rectangles, rounded rectangles and
    ellipses contribute the vertices of their equivalent paths (§9 shape equivalents).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerImagesVertices

/-! ## Images -/

/-- `ResolveImageAutoSize` (rational sizes as `Nat` numerators with a common scale). -/
def autoSize (srcW srcH : Nat) (hasW hasH : Bool) (w h : Nat) : Nat × Nat :=
  if srcW = 0 ∨ srcH = 0 then (w, h)
  else if !hasW && !hasH then (srcW, srcH)
  else if !hasW && h > 0 then (h * srcW / srcH, h)
  else if !hasH && w > 0 then (w, w * srcH / srcW)
  else (w, h)

theorem intrinsic_size_without_dimensions (sw sh w h : Nat) (hw : 0 < sw) (hh : 0 < sh) :
    autoSize sw sh false false w h = (sw, sh) := by
  simp [autoSize]; omega

theorem explicit_dimensions_kept (sw sh w h : Nat) : autoSize sw sh true true w h = (w, h) := by
  unfold autoSize; split <;> simp

theorem width_from_aspect_ratio : autoSize 200 100 false true 0 50 = (100, 50) := by decide

theorem unknown_intrinsic_size_kept (sh w h : Nat) (a b : Bool) : autoSize 0 sh a b w h = (w, h) := by
  simp [autoSize]

/-- `CreateDirectImageModel` / `CreateBrokenImagePlaceholderModel`: an empty destination records nothing. -/
def imageModel (emptyCull : Bool) (commands : Nat) : Option Nat := if emptyCull || commands = 0 then none else some commands

theorem empty_destination_no_model (c : Nat) : imageModel true c = none := rfl

/-- The placeholder is a filled background, a border and two diagonals: three drawing commands. -/
def placeholderCommands : Nat := 3

theorem placeholder_model_nonempty : imageModel false placeholderCommands = some 3 := rfl

/-- `TryUseBrokenImagePlaceholder`: opt-in and a positive destination. -/
def usesPlaceholder (enabled : Bool) (w h : Int) : Bool := enabled && decide (w > 0) && decide (h > 0)

theorem placeholder_opt_in (w h : Int) : usesPlaceholder false w h = false := rfl

theorem zero_size_no_placeholder (e : Bool) (h : Int) : usesPlaceholder e 0 h = false := by simp [usesPlaceholder]

/-- `CreateSourceRect`: the referenced document's size, or empty when unknown. -/
def sourceRect (w h : Int) : Option (Int × Int) := if w > 0 ∧ h > 0 then some (w, h) else none

theorem unsized_document_empty_source (h : Int) : sourceRect 0 h = none := by simp [sourceRect]

/-! ## Marker vertices -/

inductive Cmd | moveTo | lineTo | quadTo | cubicTo | arcTo | close (returnsToStart : Bool)
  | poly (points : Nat) (closed : Bool) (returnsToStart : Bool) | rect (positive : Bool)
  | roundRect (positive : Bool) (rounded : Bool) | oval (positive : Bool)

/-- Vertices contributed by one command given whether a current point exists. -/
def vertexCount (haveCurrent : Bool) : Cmd → Nat
  | .moveTo => 1
  | .lineTo | .quadTo | .cubicTo | .arcTo => if haveCurrent then 1 else 0
  | .close r => if haveCurrent && !r then 1 else 0
  | .poly n c r => if n = 0 then 0 else n + (if c && !r then 1 else 0)
  | .rect p => if p then 5 else 0
  | .roundRect p r => if !p then 0 else if r then 9 else 5
  | .oval p => if p then 5 else 0

def establishesCurrent (haveCurrent : Bool) : Cmd → Bool
  | .moveTo => true
  | .poly n _ _ => haveCurrent || n > 0
  | .rect p | .oval p | .roundRect p _ => haveCurrent || p
  | _ => haveCurrent

def vertices : Bool → List Cmd → Nat
  | _, [] => 0
  | h, c :: cs => vertexCount h c + vertices (establishesCurrent h c) cs

/-- Drawing commands before the first `moveto` produce no vertices. -/
theorem no_vertices_before_moveto : vertices false [.lineTo, .cubicTo, .arcTo] = 0 := rfl

/-- `M L L` has three vertices (start, middle, end). -/
theorem polyline_vertices : vertices false [.moveTo, .lineTo, .lineTo] = 3 := rfl

/-- `M L L Z` (triangle) has four: closing adds the start vertex again. -/
theorem closed_triangle_vertices : vertices false [.moveTo, .lineTo, .lineTo, .close false] = 4 := rfl

/-- A `closepath` already at the start adds no vertex. -/
theorem close_at_start_no_vertex : vertexCount true (.close true) = 0 := rfl

/-- `AppendRectMarkerVertices`: four corners plus the closing vertex; empty rects contribute nothing. -/
theorem rect_vertices : vertexCount false (.rect true) = 5 ∧ vertexCount false (.rect false) = 0 := ⟨rfl, rfl⟩

/-- `AppendRoundRectMarkerVertices`: four lines and four corner curves (9 vertices); zero radii
    fall back to the rectangle. -/
theorem round_rect_vertices : vertexCount false (.roundRect true true) = 9 ∧ vertexCount false (.roundRect true false) = 5 := ⟨rfl, rfl⟩

/-- `AppendOvalMarkerVertices`: four quarter curves from (cx + rx, cy) back to the start. -/
theorem oval_vertices : vertexCount false (.oval true) = 5 := rfl

/-- `AppendPolyMarkerVertices`: one vertex per point, plus the closing vertex. -/
theorem poly_vertices (n : Nat) (h : 0 < n) : vertexCount false (.poly n true false) = n + 1 := by
  simp [vertexCount]; omega

theorem empty_poly_no_vertices (c r : Bool) (h : Bool) : vertexCount h (.poly 0 c r) = 0 := by simp [vertexCount]

/-- `AddCloseMarkerSegment`: nothing to close without vertices. -/
def closeAdds (vertexCount : Nat) (returnsToStart : Bool) : Nat := if vertexCount = 0 || returnsToStart then 0 else 1

theorem close_without_vertices (r : Bool) : closeAdds 0 r = 0 := by simp [closeAdds]

/-- `AddLineMarkerSegment` / `AddCubicMarkerSegment`: continuing segments add exactly one vertex. -/
theorem continuing_segment_one_vertex : vertexCount true .lineTo = 1 ∧ vertexCount true .cubicTo = 1 := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs"
  [ ⟨``intrinsic_size_without_dimensions, .impl, s, f, "L17-L41", ["struct.ImageElement"],
      "An image without width and height uses its intrinsic size."⟩,
    ⟨``explicit_dimensions_kept, .impl, s, f, "L17-L41", ["struct.ImageElement"],
      "Explicit image dimensions are kept."⟩,
    ⟨``width_from_aspect_ratio, .impl, s, f, "L17-L41", ["struct.ImageElement"],
      "A missing width follows the intrinsic aspect ratio."⟩,
    ⟨``unknown_intrinsic_size_kept, .impl, s, f, "L17-L41", [],
      "Images without intrinsic size keep the given dimensions."⟩,
    ⟨``empty_destination_no_model, .impl, s, f, "L43-L82", [],
      "An empty image destination records nothing."⟩,
    ⟨``placeholder_opt_in, .impl, s, f, "L84-L108", [],
      "Broken-image placeholders are opt-in."⟩,
    ⟨``zero_size_no_placeholder, .impl, s, f, "L84-L108", [],
      "Zero-size images get no placeholder."⟩,
    ⟨``placeholder_model_nonempty, .impl, s, f, "L110-L159", [],
      "The placeholder draws background, border and diagonals."⟩,
    ⟨``unsized_document_empty_source, .impl, s, f, "L161-L172", ["struct.ImageElement"],
      "An SVG image without a size has an empty source rect."⟩,
    ⟨``no_vertices_before_moveto, .impl, s, f, "L339-L450", ["painting.MarkerAlgorithm"],
      "Drawing commands before a moveto produce no marker vertices."⟩,
    ⟨``polyline_vertices, .impl, s, f, "L339-L450", ["painting.MarkerAlgorithm"],
      "Markers sit at every path vertex."⟩,
    ⟨``closed_triangle_vertices, .impl, s, f, "L339-L450", ["painting.MarkerAlgorithm"],
      "closepath adds the start vertex as the final vertex."⟩,
    ⟨``poly_vertices, .impl, s, f, "L452-L483", ["shapes.PolygonElement"],
      "A polygon has one vertex per point plus the closing vertex."⟩,
    ⟨``empty_poly_no_vertices, .impl, s, f, "L452-L483", [],
      "An empty point list has no vertices."⟩,
    ⟨``rect_vertices, .impl, s, f, "L485-L505", ["shapes.RectElement"],
      "A rectangle has five marker vertices; an empty one none."⟩,
    ⟨``round_rect_vertices, .impl, s, f, "L507-L544", ["shapes.RectElement"],
      "A rounded rectangle has nine marker vertices."⟩,
    ⟨``oval_vertices, .impl, s, f, "L546-L574", ["shapes.EllipseElement"],
      "An ellipse has five marker vertices."⟩,
    ⟨``continuing_segment_one_vertex, .impl, s, f, "L576-L595", [],
      "Line and cubic segments add one vertex each."⟩,
    ⟨``close_at_start_no_vertex, .impl, s, f, "L597-L611", ["painting.MarkerAlgorithm"],
      "closepath at the start point adds no vertex."⟩,
    ⟨``close_without_vertices, .impl, s, f, "L597-L611", [],
      "closepath without vertices does nothing."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerImagesVertices

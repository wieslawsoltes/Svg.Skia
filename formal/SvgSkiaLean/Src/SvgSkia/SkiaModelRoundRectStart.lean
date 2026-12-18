import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaModel.Part03.cs, src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part03.cs — rounded-rect start point

  SVG 1.1 §9.2 defines a rounded `rect` as the path `M x+rx,y H x+w-rx A … V … A … H … A … V … A … z`:
  the outline starts at `(x + rx, y)` and runs clockwise, and §11.4 requires directional stroke
  properties (dashes) to start where the element starts. The shim's `AddRoundRectPathCommand`
  already starts there (its path length code begins at `(Left + Rx, Top)`); Skia numbers the eight
  points of a rounded rectangle, and its default start for `addRRect` is index 6, on the left edge.
  Both the runtime replay and the generated code now pass start index 0, clockwise (#650).
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelRoundRectStart

/-- Skia's eight rounded-rect points in clockwise order (verified against SkiaSharp: index i is the
    first point of the contour started at i). -/
def rrectPoint (l t r b rx ry : Rat) : Fin 8 → Rat × Rat
  | 0 => (l + rx, t)
  | 1 => (r - rx, t)
  | 2 => (r, t + ry)
  | 3 => (r, b - ry)
  | 4 => (r - rx, b)
  | 5 => (l + rx, b)
  | 6 => (l, b - ry)
  | 7 => (l, t + ry)

/-- The start index the replay and the code generator use. -/
def svgStartIndex : Fin 8 := 0

/-- Skia's default start index for a clockwise `addRRect` (the previous behaviour). -/
def skiaDefaultStartIndex : Fin 8 := 6

/-- The SVG rect outline's first point (SVG 1.1 §9.2): `M x+rx, y`. -/
def svgRectStart (x y rx : Rat) : Rat × Rat := (x + rx, y)

/-- For every rounded rect, the replayed contour starts at the SVG start point. -/
theorem replay_starts_at_svg_start (l t r b rx ry : Rat) :
    rrectPoint l t r b rx ry svgStartIndex = svgRectStart l t rx := rfl

/-- ... and its first segment runs right along the top edge (clockwise), as `H x+w-rx` does. -/
theorem first_segment_runs_right (l t r b rx ry : Rat) (h : l + rx < r - rx) :
    (rrectPoint l t r b rx ry (svgStartIndex + 1)).2 = t ∧
    (rrectPoint l t r b rx ry svgStartIndex).1 < (rrectPoint l t r b rx ry (svgStartIndex + 1)).1 := by
  exact ⟨rfl, h⟩

/-- A first dash of length `d` that fits on the straight top edge lies entirely on it. -/
theorem first_dash_on_top_edge (l r rx d : Rat) (hd : 0 ≤ d) (hfit : l + rx + d ≤ r - rx) :
    l + rx ≤ l + rx + d ∧ l + rx + d ≤ r - rx := ⟨by grind, hfit⟩

/-- Counterexample for the old default: its start is on the left edge, not at `(x + rx, y)`. -/
theorem default_start_is_left_edge (l t r b rx ry : Rat) :
    (rrectPoint l t r b rx ry skiaDefaultStartIndex).1 = l := rfl

theorem default_start_differs : rrectPoint 20 20 180 100 30 30 skiaDefaultStartIndex ≠ svgRectStart 20 20 30 := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let r := ["painting.StrokeProperties#1", "shapes.RectElement"]
  [ ⟨``replay_starts_at_svg_start, .impl, s, "src/Svg.Skia/SkiaModel.Part03.cs", "L348-L444", r,
      "Rounded rects are replayed from (x + rx, y), clockwise (#650)."⟩,
    ⟨``first_segment_runs_right, .impl, s, "src/Svg.Skia/SkiaModel.Part03.cs", "L348-L444", r,
      "The replayed contour runs right along the top edge first."⟩,
    ⟨``first_dash_on_top_edge, .impl, s, "src/Svg.Skia/SkiaModel.Part03.cs", "L348-L444", r,
      "A short first dash lies on the top edge after the corner."⟩,
    ⟨``default_start_is_left_edge, .impl, s, "src/Svg.Skia/SkiaModel.Part03.cs", "L348-L444", [],
      "Skia's default rrect start (index 6) is on the left edge."⟩,
    ⟨``default_start_differs, .impl, "Svg.CodeGen.Skia/SkiaCSharpModelExtensions", "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.Part03.cs", "L364-L477", r,
      "Generated code also passes the SVG start index (default would differ)."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelRoundRectStart

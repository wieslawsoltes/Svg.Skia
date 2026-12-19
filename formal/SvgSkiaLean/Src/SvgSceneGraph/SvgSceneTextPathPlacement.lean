import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — `TryCreateTextPathCodepointPlacements`,
  method dispatch, `TransformPathSamples`

  SVG 1.1 §10.13:
  * `method` selects how glyphs follow the path: `align` renders each glyph with a 2×3 rigid
    transform (no warping), `stretch` warps the glyph outlines. `RenderTextPath` branches on
    `svgTextPath.Method == SvgTextPathMethod.Stretch` (`TryCreateStretchedTextPathRunPaths`, warped
    outlines) and otherwise builds `PositionedCodepointPlacement`s (a point, an angle, scale 1).
  * `spacing="exact"`: each glyph's midpoint is placed at `placementOffset + glyphAdvance * 0.5`
    on the path (`TryGetPointAndTangent`), the glyph start is moved back by half its advance along
    the tangent, rotated by the tangent angle, and the offset advances by the glyph advance plus
    spacing.
  * A `textPath` referencing an element with a `transform` lays out along the transformed path:
    `TransformPathSamples` maps every sample point and recomputes the cumulative distances on the
    mapped points.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextPathPlacement

inductive Method | align | stretch
  deriving DecidableEq, Repr

inductive Rendering | rigidPlacements | warpedOutlines
  deriving DecidableEq, Repr

def render : Method → Rendering
  | .stretch => .warpedOutlines
  | .align => .rigidPlacements

/-- `method` decides how the glyphs follow the path. -/
theorem method_dispatch : render .align = .rigidPlacements ∧ render .stretch = .warpedOutlines :=
  ⟨rfl, rfl⟩

/-- A placement: glyph start point, rotation and horizontal scale. -/
structure Placement where
  x : Rat
  y : Rat
  scaleX : Rat

/-- One glyph placement for path point `(px, py)` and unit tangent `(dx, dy)` at the glyph
    midpoint (no baseline shift), glyph advance `adv`, and the run's glyph scale. -/
def placeGlyph (px py dx dy adv scale : Rat) : Placement :=
  { x := px - dx * adv * (1 / 2), y := py - dy * adv * (1 / 2), scaleX := scale }

/-- The glyph's midpoint (start + half the advance along the tangent) is the path point at
    distance `offset + adv/2`. -/
theorem midpoint_on_path (px py dx dy adv : Rat) :
    (placeGlyph px py dx dy adv 1).x + dx * adv * (1 / 2) = px ∧
    (placeGlyph px py dx dy adv 1).y + dy * adv * (1 / 2) = py := by
  simp only [placeGlyph]; constructor <;> grind

/-- `align` (no `textLength` scaling): the glyph is not stretched — the transform is the
    rotation by the tangent angle plus a translation. -/
theorem align_is_rigid (px py dx dy adv : Rat) : (placeGlyph px py dx dy adv 1).scaleX = 1 := rfl

/-- Exact spacing: the next glyph's midpoint distance is the current one advanced by exactly the
    glyph advance plus letter/word spacing. -/
def nextOffset (offset adv spacing : Rat) : Rat := offset + (adv + spacing)

theorem exact_spacing_offsets (offset adv spacing nextAdv : Rat) :
    (nextOffset offset adv spacing + nextAdv * (1 / 2)) - (offset + adv * (1 / 2)) =
      adv * (1 / 2) + spacing + nextAdv * (1 / 2) := by
  simp only [nextOffset]; grind

/-! ## Transformed reference path -/

/-- `TransformPathSamples` (the loop): map the point, accumulate distance on mapped points. -/
def transformLoop {P : Type} (m : P → P) (dist : P → P → Rat) :
    Option P → Rat → List (P × Bool) → List (P × Rat × Bool)
  | _, _, [] => []
  | prev, total, (p, starts) :: rest =>
    let q := m p
    let total' := match prev with
      | some r => if starts then total else total + dist r q
      | none => total
    (q, total', starts) :: transformLoop m dist (some q) total' rest

/-- Sampling a path that is itself given by points (the reference `samples`) with cumulative
    distances. -/
def sample {P : Type} (dist : P → P → Rat) (pts : List (P × Bool)) : List (P × Rat × Bool) :=
  transformLoop id dist none 0 pts

/-- Laying text out on the transformed samples is the same as laying it out on the samples of
    the transformed path: every point is mapped and all distances are those of the mapped path. -/
theorem transformed_samples_are_samples_of_transformed {P : Type} (m : P → P)
    (dist : P → P → Rat) (pts : List (P × Bool)) :
    transformLoop m dist none 0 pts = sample dist (pts.map (fun s => (m s.1, s.2))) := by
  unfold sample
  suffices h : ∀ (prev : Option P) (total : Rat),
      transformLoop m dist prev total pts =
        transformLoop id dist prev total (pts.map (fun s => (m s.1, s.2))) from h none 0
  induction pts with
  | nil => intro _ _; rfl
  | cons s rest ih => intro prev total; obtain ⟨p, b⟩ := s; simp [transformLoop, ih]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``method_dispatch, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part12.cs", "L123-L142", ["text.TextPathElement#1", "attribute.method"],
      "textPath method selects rigid placements (align) or warped outlines (stretch)."⟩,
    ⟨``align_is_rigid, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part31.cs", "L548-L554", ["text.TextPathElement#2"],
      "method=align places glyphs with a rotation and translation only (no stretching)."⟩,
    ⟨``midpoint_on_path, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part31.cs", "L501-L547",
      ["text.TextPathElement#4", "text.TextpathLayoutRules", "text.TextPathElement#2"],
      "Each glyph's midpoint lies on the path at its advance distance."⟩,
    ⟨``exact_spacing_offsets, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part31.cs", "L572-L575", ["text.TextPathElement#4"],
      "spacing=exact advances along the path by exactly the glyph advance plus spacing."⟩,
    ⟨``transformed_samples_are_samples_of_transformed, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part34.cs", "L524-L540",
      ["text.TextPathElement#7"],
      "A transformed reference path is laid out exactly as the transformed geometry."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextPathPlacement

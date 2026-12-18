import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — `TryCreateVerticalTextRunPlacements`

  SVG 1.1 §10.4: when a glyph has no explicit advance or origin for the current (vertical)
  orientation, an approximation is used — e.g. the intersection of the glyph's top edge with the
  vertical baseline as its origin.

  For each segment `TryCreateVerticalTextRunPlacements` measures the horizontal advance
  (`MeasureNaturalTextAdvanceHorizontal`) and uses it as the vertical advance, measures the
  segment's bounds, and places it at `placementX = -((Left + Right) * 0.5)` (centred on the
  vertical baseline) and `placementY = currentY - Top` (its top edge at the pen; `- Bottom` for
  upward progression), then `currentY += segmentAdvance * inlineDirection`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextVerticalPlacement

structure Bounds where
  left : Rat
  top : Rat
  right : Rat
  bottom : Rat

/-- Placement of one segment for downward progression (`inlineDirection = 1`). -/
def place (b : Bounds) (currentY : Rat) : Rat × Rat :=
  (-((b.left + b.right) * (1 / 2)), currentY - b.top)

/-- Pen positions: each segment advances the pen by its (horizontal) advance. -/
def pens (y : Rat) : List Rat → List Rat
  | [] => [y]
  | a :: as => y :: pens (y + a) as

/-- The glyph origin approximation: the glyph's top edge lies on the pen position and the glyph
    is centred on the vertical baseline (`x = 0`). -/
theorem top_edge_on_baseline (b : Bounds) (y : Rat) :
    b.top + (place b y).2 = y ∧ (b.left + (place b y).1) + (b.right + (place b y).1) = 0 := by
  simp only [place]; constructor <;> grind

/-- The vertical advance approximation: the pen moves by each segment's horizontal advance. -/
theorem pen_moves_by_horizontal_advance (y a : Rat) (as : List Rat) :
    pens y (a :: as) = y :: pens (y + a) as := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``top_edge_on_baseline, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part10.cs", "L176-L191", ["text.TextLayoutIntroduction#3"],
      "Vertical glyph origin: top edge on the pen, centred on the vertical baseline."⟩,
    ⟨``pen_moves_by_horizontal_advance, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part10.cs", "L169-L190", ["text.TextLayoutIntroduction#2"],
      "Vertical advance approximated by the glyph run's horizontal advance."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextVerticalPlacement

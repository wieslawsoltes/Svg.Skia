import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — `DrawTextPaintOrder`: text decoration order

  SVG 1.1 §10.12: "All text decorations except line-through should be drawn before the text is
  filled and stroked; thus, the text is rendered on top of these decorations" — the order is
  underline/overline, then the text fill and stroke, then line-through. `DrawTextPaintOrder`
  emits the decoration phase twice, filtered to `Underline | Overline` before and `LineThrough`
  after the glyph phases, and orders only fill and stroke by `paint-order`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextDecorationOrder

inductive Deco | underline | overline | lineThrough
  deriving DecidableEq, Repr

inductive Step | deco (d : Deco) | fill | stroke
  deriving DecidableEq, Repr

/-- `GetTextPaintPhase` order of the glyph phases for `paint-order` (markers dropped). -/
inductive PaintOrder | normal | fillMarkersStroke | strokeFillMarkers | strokeMarkersFill
  | markersFillStroke | markersStrokeFill
  deriving DecidableEq, Repr

def glyphPhases : PaintOrder → List Step
  | .normal | .fillMarkersStroke | .markersFillStroke => [.fill, .stroke]
  | .strokeFillMarkers | .strokeMarkersFill | .markersStrokeFill => [.stroke, .fill]

/-- `ShouldDrawDecorationKind` under the filter of each decoration pass. -/
def underPass (ds : List Deco) : List Step :=
  (ds.filter (fun d => d == .underline || d == .overline)).map .deco
def overPass (ds : List Deco) : List Step :=
  (ds.filter (fun d => d == .lineThrough)).map .deco

/-- The steps `DrawTextPaintOrder` performs for a text with decorations `ds`. -/
def steps (po : PaintOrder) (ds : List Deco) : List Step :=
  underPass ds ++ glyphPhases po ++ overPass ds

/-- Underline and overline are drawn before the text is filled or stroked, whatever the
    paint-order. -/
theorem under_decorations_before_glyphs (po : PaintOrder) (ds : List Deco) :
    ∃ pre post, steps po ds = pre ++ glyphPhases po ++ post ∧
      (∀ s ∈ pre, s = .deco .underline ∨ s = .deco .overline) ∧
      (∀ s ∈ post, s = .deco .lineThrough) := by
  refine ⟨underPass ds, overPass ds, by simp [steps], ?_, ?_⟩
  · intro s hs
    simp only [underPass, List.mem_map, List.mem_filter] at hs
    obtain ⟨d, ⟨_, hd⟩, rfl⟩ := hs
    cases d <;> simp_all
  · intro s hs
    simp only [overPass, List.mem_map, List.mem_filter] at hs
    obtain ⟨d, ⟨_, hd⟩, rfl⟩ := hs
    cases d <;> simp_all

/-- Each decoration line is drawn exactly as often as it is specified (the two filtered passes
    partition the decorations). -/
theorem each_decoration_drawn_once (po : PaintOrder) (ds : List Deco) (d : Deco) :
    (steps po ds).count (.deco d) = ds.count d := by
  cases po <;> cases d <;>
    simp [steps, underPass, overPass, glyphPhases, List.count_append] <;>
    induction ds with
    | nil => rfl
    | cons x xs ih => cases x <;> simp_all <;> omega

/-- The glyphs are filled and stroked exactly once each, in paint-order. -/
theorem glyphs_filled_and_stroked_once (po : PaintOrder) (ds : List Deco) :
    (steps po ds).count .fill = 1 ∧ (steps po ds).count .stroke = 1 := by
  have hu : ∀ l : List Deco, (underPass l).count .fill = 0 ∧ (underPass l).count .stroke = 0 := by
    intro l; simp [underPass, List.count_eq_zero]
  have ho : ∀ l : List Deco, (overPass l).count .fill = 0 ∧ (overPass l).count .stroke = 0 := by
    intro l; simp [overPass, List.count_eq_zero]
  cases po <;> simp [steps, glyphPhases, List.count_append, (hu ds).1, (hu ds).2, (ho ds).1, (ho ds).2]

/-- The configuration of `SvgTextPaintOrderTests`: `paint-order="stroke markers fill"` with an
    underline draws the underline, then the glyph stroke, then the glyph fill (the underline used
    to be drawn between them, in the markers slot). -/
theorem paint_order_vectors :
    steps .strokeMarkersFill [.underline] = [.deco .underline, .stroke, .fill] ∧
    steps .normal [.lineThrough, .underline] = [.deco .underline, .fill, .stroke, .deco .lineThrough] := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``under_decorations_before_glyphs, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part06.cs", "L361-L414",
      ["text.TextDecorationProperties#2", "text.TextDecorationProperties#3", "text.TextDecorationProperties#4", "property.text-decoration"],
      "Underline/overline are drawn before the text fill and stroke; line-through after, for every paint-order."⟩,
    ⟨``each_decoration_drawn_once, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part06.cs", "L361-L414", ["text.TextDecorationProperties#2"],
      "The filtered decoration passes draw every specified decoration exactly once."⟩,
    ⟨``glyphs_filled_and_stroked_once, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part06.cs", "L361-L414", ["text.TextDecorationProperties"],
      "Glyphs are filled and stroked exactly once, in paint-order."⟩,
    ⟨``paint_order_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part06.cs", "L361-L414", ["text.TextDecorationProperties#3"],
      "Decoration/paint-order vectors shared with SvgTextPaintOrderTests."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextDecorationOrder

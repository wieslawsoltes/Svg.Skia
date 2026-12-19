import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part15.cs — path translation and decoration drawing

  `TranslatePath` (with `TranslatePoints`), `DrawResolvedTextDecorations`, the positioned
  `DrawTextDecorations`, `TryParseTextDecorationEnumValue`, `HasRenderableDecorations`,
  `DrawTextDecorationLayer` and `DrawPositionedTextDecorationLayer`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerDecorationDrawing

/-- Path commands as seen by `TranslatePath` (arc radii and circle radii are not moved). -/
inductive Cmd where
  | point (x y : Rat)
  | rect (l t r b : Rat)
  | circle (x y radius : Rat)
  | arc (rx ry x y : Rat)
  | poly (points : Option (List (Rat × Rat)))

/-- `TranslatePoints`. -/
def translatePoints (ps : Option (List (Rat × Rat))) (dx dy : Rat) : Option (List (Rat × Rat)) :=
  ps.map fun l => l.map fun (x, y) => (x + dx, y + dy)

def translate (dx dy : Rat) : Cmd → Cmd
  | .point x y => .point (x + dx) (y + dy)
  | .rect l t r b => .rect (l + dx) (t + dy) (r + dx) (b + dy)
  | .circle x y r => .circle (x + dx) (y + dy) r
  | .arc rx ry x y => .arc rx ry (x + dx) (y + dy)
  | .poly ps => .poly (translatePoints ps dx dy)

/-- `TranslatePath`: offsets within 0.001 leave the path alone. -/
def translatePath (dx dy : Rat) (cmds : List Cmd) : List Cmd :=
  if max dx (-dx) ≤ 1/1000 ∧ max dy (-dy) ≤ 1/1000 then cmds else cmds.map (translate dx dy)

theorem translate_path_tiny (cmds : List Cmd) : translatePath 0 0 cmds = cmds := by
  unfold translatePath; split
  · rfl
  · next h => exact absurd (by decide +kernel) h

theorem translate_points_none (dx dy : Rat) : translatePoints none dx dy = none := rfl

theorem translate_points_length (l : List (Rat × Rat)) (dx dy : Rat) :
    (translatePoints (some l) dx dy).map List.length = some l.length := by simp [translatePoints]

theorem add_neg_back (x d : Rat) : x + d + -d = x := by grind

theorem translate_round_trip (c : Cmd) (dx dy : Rat) : translate (-dx) (-dy) (translate dx dy c) = c := by
  cases c with
  | point x y => simp [translate, add_neg_back]
  | rect l t r b => simp [translate, add_neg_back]
  | circle x y r => simp [translate, add_neg_back]
  | arc rx ry x y => simp [translate, add_neg_back]
  | poly ps =>
    cases ps with
    | none => rfl
    | some l => simp [translate, translatePoints, Function.comp_def, add_neg_back]

theorem translate_rect_width (l t r b dx dy : Rat) :
    translate dx dy (.rect l t r b) = .rect (l + dx) (t + dy) (r + dx) (b + dy) := rfl

/-- `DrawResolvedTextDecorations`: decorations start at the anchor when left alignment is forced. -/
def decorationStart (forceLeft : Bool) (anchor aligned : Rat) : Rat := if forceLeft then anchor else aligned

theorem decoration_start_forced (a b : Rat) : decorationStart true a b = a := rfl

def resolvedDraws (layers : Nat) (advance : Rat) : Nat := if layers = 0 ∨ advance ≤ 0 then 0 else layers

theorem resolved_draws_zero_advance (n : Nat) : resolvedDraws n 0 = 0 := by simp [resolvedDraws]

/-- Positioned `DrawTextDecorations`: layers drawn. -/
def positionedDraws (layers placements codepoints : Nat) (linear : Bool) (width : Rat) : Nat :=
  if placements = 0 ∨ layers = 0 then 0
  else if linear then (if 0 < width then layers else 0)
  else if codepoints = 0 ∨ codepoints ≠ placements then 0 else layers

theorem positioned_mismatch (l p c : Nat) (w : Rat) (h : c ≠ p) : positionedDraws l p c false w = 0 := by
  simp [positionedDraws, h]

theorem positioned_le_layers (l p c : Nat) (lin : Bool) (w : Rat) : positionedDraws l p c lin w ≤ l := by
  unfold positionedDraws; split
  · omega
  · split
    · split <;> omega
    · split <;> omega

/-- `TryParseTextDecorationEnumValue`: numeric-looking values are rejected before the enum parse. -/
def enumCandidate (trimmed : List Char) : Bool :=
  match trimmed with
  | [] => false
  | c :: _ => !c.isDigit && c != '+' && c != '-'

theorem enum_rejects_numeric (c : Char) (cs : List Char) (h : c.isDigit = true) : enumCandidate (c :: cs) = false := by
  simp [enumCandidate, h]

theorem enum_rejects_sign : enumCandidate "-1".toList = false ∧ enumCandidate "+underline".toList = false := by decide

/-- `HasRenderableDecorations` over (underline, overline, line-through, blink). -/
def renderable (u o l _blink : Bool) : Bool := u || o || l

theorem renderable_blink_only : renderable false false false true = false := rfl

theorem renderable_underline (o l b : Bool) : renderable true o l b = true := rfl

/-- `DrawTextDecorationLayer`: needs a positive advance and a paint. -/
def layerDraws (advance : Rat) (fill stroke : Bool) : Bool := decide (0 < advance) && (fill || stroke)

theorem layer_no_paint (a : Rat) : layerDraws a false false = false := by simp [layerDraws]

/-- `DrawPositionedTextDecorationLayer`: one segment per placement with a positive extent. -/
def positionedSegments (extents : List (Rat × Rat)) : Nat := (extents.filter fun (l, r) => decide (l < r)).length

theorem positioned_segments_le (es : List (Rat × Rat)) : positionedSegments es ≤ es.length := by
  simp [positionedSegments, List.length_filter_le]

theorem positioned_segments_empty_extent (l : Rat) : positionedSegments [(l, l)] = 0 := by
  simp [positionedSegments]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part15.cs"
  let td := ["property.text-decoration"]
  [ ⟨``translate_path_tiny, .impl, s, f, "L21-L90", [], "Negligible offsets leave the path unchanged."⟩,
    ⟨``translate_round_trip, .impl, s, f, "L21-L90", [], "Translating back restores every command."⟩,
    ⟨``translate_rect_width, .impl, s, f, "L21-L90", [], "Rectangles are translated with the path."⟩,
    ⟨``translate_points_none, .impl, s, f, "L35-L49", [], "Missing polygon points stay missing."⟩,
    ⟨``translate_points_length, .impl, s, f, "L35-L49", [], "Translated polygons keep their points."⟩,
    ⟨``decoration_start_forced, .impl, s, f, "L139-L178", td, "Forced left alignment starts decorations at the anchor."⟩,
    ⟨``resolved_draws_zero_advance, .impl, s, f, "L139-L178", td, "Zero advance text draws no decorations."⟩,
    ⟨``positioned_mismatch, .impl, s, f, "L202-L240", td, "Mismatched placements draw no positioned decorations."⟩,
    ⟨``positioned_le_layers, .impl, s, f, "L202-L240", td, "At most one draw per decoration layer."⟩,
    ⟨``enum_rejects_numeric, .impl, s, f, "L410-L424", td, "Numeric decoration values are not enum names."⟩,
    ⟨``enum_rejects_sign, .impl, s, f, "L410-L424", td, "Signed decoration values are not enum names."⟩,
    ⟨``renderable_blink_only, .impl, s, f, "L426-L431", td, "Blink alone draws nothing."⟩,
    ⟨``renderable_underline, .impl, s, f, "L426-L431", td, "Underline is renderable."⟩,
    ⟨``layer_no_paint, .impl, s, f, "L433-L464", td, "Layers without paint draw nothing."⟩,
    ⟨``positioned_segments_le, .impl, s, f, "L466-L518", td, "At most one decoration segment per placement."⟩,
    ⟨``positioned_segments_empty_extent, .impl, s, f, "L466-L518", td, "Empty extents are skipped."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerDecorationDrawing

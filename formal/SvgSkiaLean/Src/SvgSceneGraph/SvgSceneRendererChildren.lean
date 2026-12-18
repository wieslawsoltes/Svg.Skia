import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneRenderer.Part01.cs — paint phases, children and simple fills

  `RenderNodePaintPhase` / `RenderBackgroundNodePaintPhase`, `DrawNodeLocalFill`,
  `DrawNodeLocalStroke`, both `ApplySourceMetadata` overloads, the six children renderers (all,
  markers only, non-markers only; normal and background), `ShouldApplyPaintOrder`,
  `GetEffectivePaintOrder`, `HasMarkerChildren`, `IsStateFreeNode`, the transform-only fast path
  (`TryRenderTransformOnlySimpleChildrenToCanvas`, `CanRenderTransformedSimpleChild`,
  `IsSimpleSolidFill`, `CanInlineSimpleLeafOpacity`, `RenderTransformedSimpleChild`,
  `GetSimpleLeafFill`) and the transformed path builders (`CanCreateTransformedSimpleFillPath`,
  `CreateTransformedSimpleFillPath`, `TryCreateTransformedSimpleFillPath`, `IsClosedPolyline`,
  `CreateTransformedClosedPolylinePath`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererChildren

inductive Phase where
  | fill
  | stroke
  | markers
  deriving DecidableEq

/-- `RenderNodePaintPhase`: fill and stroke always continue; markers report their children. -/
def phaseResult (p : Phase) (markersOk : Bool) : Bool :=
  match p with
  | .markers => markersOk
  | _ => true

theorem fill_phase_continues (m : Bool) : phaseResult .fill m = true := rfl

theorem background_markers_phase (m : Bool) : phaseResult .markers m = m := rfl

/-- `DrawNodeLocalFill` / `DrawNodeLocalStroke`. -/
def drawsLocal (renderable hasPath hasPaint : Bool) : Bool := renderable && hasPath && hasPaint

theorem local_fill_needs_path (r f : Bool) : drawsLocal r false f = false := by simp [drawsLocal]

theorem local_stroke_hidden (p s : Bool) : drawsLocal false p s = false := rfl

/-- Canvas commands with optional source metadata; pictures nest commands. -/
inductive Cmd where
  | plain (srcMeta : Option Nat)
  | picture (srcMeta : Option Nat) (cmds : List Cmd)

def srcMeta : Cmd → Option Nat
  | .plain m => m
  | .picture m _ => m

def stamp (overwrite : Bool) (src : Nat) (m : Option Nat) : Option Nat := if overwrite || m.isNone then some src else m

def applyCmd (overwrite : Bool) (src : Nat) : Cmd → Cmd
  | .plain m => .plain (stamp overwrite src m)
  | .picture m cs => .picture (stamp overwrite src m) (cs.attach.map fun ⟨c, _⟩ => applyCmd overwrite src c)

def applyPicture (overwrite : Bool) (src : Nat) (cs : List Cmd) : List Cmd := cs.map (applyCmd overwrite src)

theorem apply_cmd_stamped (o : Bool) (src : Nat) (c : Cmd) : (srcMeta (applyCmd o src c)).isSome = true := by
  cases c <;> simp [applyCmd, srcMeta, stamp] <;> split <;> simp_all [Option.isSome_iff_ne_none]

theorem apply_keeps_existing (src m : Nat) : srcMeta (applyCmd false src (.plain (some m))) = some m := by
  simp [applyCmd, srcMeta, stamp]

theorem apply_picture_length (o : Bool) (src : Nat) (cs : List Cmd) : (applyPicture o src cs).length = cs.length := by
  simp [applyPicture]

/-- Children renderers stop at the first failing child. -/
def renderAll (ok : Nat → Bool) (children : List Nat) : Bool := children.all ok

theorem render_children_stop (ok : Nat → Bool) (pre post : List Nat) (c : Nat) (h : ok c = false) :
    renderAll ok (pre ++ c :: post) = false := by simp [renderAll, h]

/-- Marker and non-marker children partition the children. -/
def markerChildren (cs : List (Nat × Bool)) : List (Nat × Bool) := cs.filter (·.2)

def nonMarkerChildren (cs : List (Nat × Bool)) : List (Nat × Bool) := cs.filter (!·.2)

theorem marker_partition (cs : List (Nat × Bool)) :
    (markerChildren cs).length + (nonMarkerChildren cs).length = cs.length := by
  induction cs with
  | nil => rfl
  | cons c cs ih => cases h : c.2 <;> simp_all [markerChildren, nonMarkerChildren] <;> omega

theorem non_marker_excludes (cs : List (Nat × Bool)) (c : Nat × Bool) (h : c ∈ nonMarkerChildren cs) : c.2 = false := by
  simp [nonMarkerChildren] at h; exact h.2

theorem background_children_stop (ok : Nat → Bool) (c : Nat) (h : ok c = false) : renderAll ok [c] = false := by
  simp [renderAll, h]

theorem background_marker_only (cs : List (Nat × Bool)) (c : Nat × Bool) (h : c ∈ markerChildren cs) : c.2 = true := by
  simp [markerChildren] at h; exact h.2

theorem background_non_marker_count (cs : List (Nat × Bool)) : (nonMarkerChildren cs).length ≤ cs.length := by
  simp [nonMarkerChildren, List.length_filter_le]

/-- `ShouldApplyPaintOrder` / `GetEffectivePaintOrder` / `HasMarkerChildren`. -/
def shouldApplyPaintOrder (localModel visual defaultOrder hasPath : Bool) (children : List (Nat × Bool)) : Bool :=
  !localModel && visual && !defaultOrder && (hasPath || children.any (·.2))

theorem paint_order_default (l v p : Bool) (cs : List (Nat × Bool)) : shouldApplyPaintOrder l v true p cs = false := by
  simp [shouldApplyPaintOrder]

def effectiveOrder (visual : Bool) (order : Nat) : Nat := if visual then order else 0

theorem effective_order_non_visual (o : Nat) : effectiveOrder false o = 0 := rfl

def hasMarkerChildren (cs : List (Nat × Bool)) : Bool := cs.any (·.2)

theorem has_marker_children_iff (cs : List (Nat × Bool)) : hasMarkerChildren cs = true ↔ markerChildren cs ≠ [] := by
  simp [hasMarkerChildren, markerChildren, List.filter_eq_nil_iff]

/-- `IsStateFreeNode`. -/
def stateFree (overflow transformed clip clipPath innerClip mask opacity filter blend isolation : Bool) : Bool :=
  !overflow && !transformed && !clip && !clipPath && !innerClip && !mask && !opacity && !filter && !blend && !isolation

theorem state_free_plain : stateFree false false false false false false false false false false = true := rfl

theorem state_free_overflow (a b c d e f g h i : Bool) : stateFree true a b c d e f g h i = false := rfl

/-- `TryRenderTransformOnlySimpleChildrenToCanvas` guard. -/
def transformOnly (untilSet : Bool) (identity localVisuals : Bool) (children : Nat) (stateFreeOtherwise : Bool) : Bool :=
  !untilSet && !identity && !localVisuals && children > 0 && stateFreeOtherwise

theorem transform_only_identity (u l : Bool) (n : Nat) (s : Bool) : transformOnly u true l n s = false := by
  simp [transformOnly]

/-- `CanRenderTransformedSimpleChild`: hidden children are trivially fine; others must be single
    simple solid fills. -/
def simpleChild (hidden : Bool) (fillOnly solid pathOk stateFree : Bool) : Bool :=
  hidden || (fillOnly && solid && pathOk && stateFree)

theorem simple_child_hidden (a b c d : Bool) : simpleChild true a b c d = true := rfl

theorem simple_child_stroked (b c d : Bool) : simpleChild false false b c d = false := rfl

/-- `IsSimpleSolidFill`. -/
def simpleSolid (fillStyle nonScaling hasColor shader colorFilter imageFilter pathEffect srcOver : Bool) : Bool :=
  fillStyle && !nonScaling && hasColor && !shader && !colorFilter && !imageFilter && !pathEffect && srcOver

theorem simple_solid_gradient (a b c e f g h : Bool) : simpleSolid a b c true e f g h = false := by
  simp [simpleSolid]

/-- `CanInlineSimpleLeafOpacity`. -/
def inlineOpacity (enable hasOpacity : Bool) (v : Rat) : Bool := !enable || !hasOpacity || (decide (0 ≤ v) && decide (v ≤ 1))

theorem inline_opacity_out_of_range : inlineOpacity true true 2 = false := by decide +kernel

/-- `RenderTransformedSimpleChild`: hidden children draw nothing. -/
def childDraws (hidden : Bool) : Nat := if hidden then 0 else 1

theorem hidden_child_no_draw : childDraws true = 0 := rfl

/-- `GetSimpleLeafFill`: the opacity is folded into the fill alpha. -/
def leafAlpha (enable hasOpacity : Bool) (alpha opacity : Rat) : Rat :=
  if !enable || !hasOpacity || 1 ≤ opacity then alpha else alpha * opacity

theorem leaf_alpha_opaque (e h : Bool) (a : Rat) : leafAlpha e h a 1 = a := by simp [leafAlpha]

theorem leaf_alpha_le (a o : Rat) (ha : 0 ≤ a) : leafAlpha true true a o ≤ a ∨ 1 ≤ o := by
  unfold leafAlpha
  by_cases h : 1 ≤ o
  · exact Or.inr h
  · left; simp only [Bool.not_true, Bool.false_or, decide_eq_true_eq, h, ite_false]
    have : a * o ≤ a * 1 := Rat.mul_le_mul_of_nonneg_left (by grind) ha
    grind

/-- Path commands of the simple fill fast path. -/
inductive PCmd where
  | rect
  | poly (points : Nat)
  | move
  | line
  | close
  | other
  deriving DecidableEq

/-- `IsClosedPolyline`: move, at least two lines, close. -/
def closedPolyline (cs : List PCmd) : Bool :=
  cs.length ≥ 4 && cs.head? == some .move && cs.getLast? == some .close && (cs.drop 1).dropLast.all (· == .line)

theorem closed_polyline_triangle : closedPolyline [.move, .line, .line, .close] = true := rfl

theorem closed_polyline_short : closedPolyline [.move, .line, .close] = false := rfl

/-- `CanCreateTransformedSimpleFillPath` (both overloads). -/
def canTransform (cs : List PCmd) : Bool :=
  match cs with
  | [] => false
  | [.rect] => true
  | [.poly n] => decide (3 ≤ n)
  | [_] => false
  | _ => closedPolyline cs

theorem can_transform_empty : canTransform [] = false := rfl

theorem can_transform_line_poly : canTransform [.poly 2] = false := rfl

/-- `TryCreateTransformedSimpleFillPath` / `CreateTransformedClosedPolylinePath`: number of
    polygon points produced. -/
def transformedPoints (cs : List PCmd) : Option Nat :=
  match cs with
  | [.rect] => some 4
  | [.poly n] => if 3 ≤ n then some n else none
  | _ => if cs.length ≠ 1 && closedPolyline cs then some (cs.length - 1) else none

theorem rect_four_points : transformedPoints [.rect] = some 4 := rfl

theorem polyline_points : transformedPoints [.move, .line, .line, .line, .close] = some 4 := rfl

def createTransformed (cs : List PCmd) : Option Nat := if cs.isEmpty then none else transformedPoints cs

theorem create_transformed_empty : createTransformed [] = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneRenderer"
  let f := "src/Svg.SceneGraph/SvgSceneRenderer.Part01.cs"
  [ ⟨``fill_phase_continues, .impl, s, f, "L13-L34", [], "The fill phase never stops rendering."⟩,
    ⟨``background_markers_phase, .impl, s, f, "L36-L56", ["painting.Markers"], "The marker phase reports its children."⟩,
    ⟨``local_fill_needs_path, .impl, s, f, "L58-L68", ["painting.FillProperties"], "Local fills need a path."⟩,
    ⟨``local_stroke_hidden, .impl, s, f, "L70-L80", ["painting.StrokeProperties"], "Non-renderable nodes draw no stroke."⟩,
    ⟨``apply_picture_length, .impl, s, f, "L82-L93", [], "Metadata is applied to every command."⟩,
    ⟨``apply_cmd_stamped, .impl, s, f, "L95-L111", [], "Every command ends up with source metadata."⟩,
    ⟨``apply_keeps_existing, .impl, s, f, "L95-L111", [], "Existing metadata is kept unless overwritten."⟩,
    ⟨``render_children_stop, .impl, s, f, "L113-L131", [], "A failing child stops the siblings."⟩,
    ⟨``background_marker_only, .impl, s, f, "L133-L155", ["painting.Markers"], "The marker pass renders only markers."⟩,
    ⟨``non_marker_excludes, .impl, s, f, "L157-L179", ["painting.Markers"], "The non-marker pass skips markers."⟩,
    ⟨``background_children_stop, .impl, s, f, "L181-L196", [], "A failing background child stops rendering."⟩,
    ⟨``marker_partition, .impl, s, f, "L198-L219", ["painting.Markers"], "Marker and non-marker passes cover every child once."⟩,
    ⟨``background_non_marker_count, .impl, s, f, "L221-L242", [], "The background non-marker pass renders at most every child."⟩,
    ⟨``paint_order_default, .impl, s, f, "L244-L256", [], "The default paint order needs no phase dispatch."⟩,
    ⟨``effective_order_non_visual, .impl, s, f, "L258-L263", [], "Non-visual nodes use the normal paint order."⟩,
    ⟨``has_marker_children_iff, .impl, s, f, "L265-L276", ["painting.Markers"], "Marker children are detected."⟩,
    ⟨``state_free_plain, .impl, s, f, "L278-L298", [], "Nodes without state need no save."⟩,
    ⟨``state_free_overflow, .impl, s, f, "L278-L298", ["masking.OverflowAndClipProperties"], "Overflow clipping is state."⟩,
    ⟨``transform_only_identity, .impl, s, f, "L300-L344", ["coords.TransformAttribute"], "Identity transforms do not use the transform-only path."⟩,
    ⟨``simple_child_hidden, .impl, s, f, "L346-L380", [], "Hidden children do not block the fast path."⟩,
    ⟨``simple_child_stroked, .impl, s, f, "L346-L380", [], "Stroked children block the fast path."⟩,
    ⟨``simple_solid_gradient, .impl, s, f, "L382-L392", ["painting.SpecifyingPaint"], "Shader fills are not simple."⟩,
    ⟨``inline_opacity_out_of_range, .impl, s, f, "L394-L399", ["masking.ObjectAndGroupOpacityProperties"], "Out-of-range opacity is not inlined."⟩,
    ⟨``hidden_child_no_draw, .impl, s, f, "L401-L420", [], "Hidden simple children draw nothing."⟩,
    ⟨``leaf_alpha_opaque, .impl, s, f, "L422-L435", ["masking.ObjectAndGroupOpacityProperties"], "Opaque leaves keep their fill."⟩,
    ⟨``leaf_alpha_le, .impl, s, f, "L422-L435", ["masking.ObjectAndGroupOpacityProperties"], "Inlined opacity never increases alpha."⟩,
    ⟨``can_transform_empty, .impl, s, f, "L437-L441", [], "Empty paths cannot use the fast path."⟩,
    ⟨``can_transform_line_poly, .impl, s, f, "L443-L451", [], "Polygons need three points."⟩,
    ⟨``create_transformed_empty, .impl, s, f, "L453-L459", [], "Empty paths produce no transformed path."⟩,
    ⟨``rect_four_points, .impl, s, f, "L461-L495", ["element.rect"], "Rectangles become four-point polygons."⟩,
    ⟨``closed_polyline_triangle, .impl, s, f, "L497-L515", [], "Move, lines and close form a closed polyline."⟩,
    ⟨``closed_polyline_short, .impl, s, f, "L497-L515", [], "Closed polylines need two lines."⟩,
    ⟨``polyline_points, .impl, s, f, "L529-L551", [], "Closed polylines keep one point per vertex."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererChildren

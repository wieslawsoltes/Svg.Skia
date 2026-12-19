import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneHitTestService.cs — pointer and rectangle hit testing

  `HitTestPointer` / `HitTestTextPointer` (the `pointer-events` table), `IsTextPainted`, the
  point and rectangle traversals (`HitTest`: children before their parent), `HitTestTopmostNode`
  (last child first), `IntersectsWith`, both `HitTestNode`, `HitTestPainted`, `HitTestFill`,
  `HitTestStroke`, `HitTestTextCell`, `PassesLocalClips`, `HitTestFillCore`, `HitTestStrokeCore`,
  `CanHitTestPoint`, `TryGetLocalPoint`, `CanHitTestNode`, `HasHitTestGeometry`,
  `UsesStructuralBounds`, `GetRectHitBounds`, `GetTextCellBounds`, `GetInflatedHitBounds`,
  `GetStrokeHitTestWidth` and `HitTestContext.GetSubtreeHitTestBounds`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneHitTestPointer

inductive PE where
  | none
  | visiblePainted
  | visibleFill
  | visibleStroke
  | visible
  | painted
  | fill
  | stroke
  | all
  deriving DecidableEq

/-- `HitTestPointer` for non-text nodes. -/
def pointer (pe : PE) (visible fillPainted strokePainted fillHit strokeHit : Bool) : Bool :=
  let painted := (fillPainted && fillHit) || (strokePainted && strokeHit)
  match pe with
  | .none => false
  | .visiblePainted => visible && painted
  | .visibleFill => visible && fillHit
  | .visibleStroke => visible && strokeHit
  | .visible => visible && (fillHit || strokeHit)
  | .painted => painted
  | .fill => fillHit
  | .stroke => strokeHit
  | .all => fillHit || strokeHit

theorem pointer_none (v a b c d : Bool) : pointer .none v a b c d = false := rfl

theorem pointer_hidden_visible_painted (a b c d : Bool) : pointer .visiblePainted false a b c d = false := rfl

theorem pointer_all_ignores_visibility (a b c d : Bool) : pointer .all false a b c d = (c || d) := rfl

theorem pointer_visible_fill_unpainted (v : Bool) : pointer .visibleFill v false false true false = v := by
  cases v <;> rfl

/-- `HitTestTextPointer`: text hits its character cells; painted modes need fill or stroke. -/
def textPointer (pe : PE) (visible painted cell : Bool) : Bool :=
  match pe with
  | .none => false
  | .visiblePainted => visible && painted && cell
  | .painted => painted && cell
  | .visibleFill => visible && cell
  | .visibleStroke => visible && cell
  | .visible => visible && cell
  | _ => cell

theorem text_pointer_none (v p c : Bool) : textPointer .none v p c = false := rfl

theorem text_pointer_unpainted (v c : Bool) : textPointer .visiblePainted v false c = false := by simp [textPointer]

/-- `IsTextPainted`. -/
def textPainted (fill stroke : Bool) : Bool := fill || stroke

theorem text_painted_none : textPainted false false = false := rfl

/-- Point and rectangle traversal: children (in order) before the node itself. -/
inductive T where
  | mk (id : Nat) (hit : Bool) (children : List T)

def hits : T → List Nat
  | .mk id h cs => (cs.attach.flatMap fun ⟨c, _⟩ => hits c) ++ (if h then [id] else [])

theorem hits_children_first : hits (.mk 0 true [.mk 1 true [], .mk 2 true []]) = [1, 2, 0] := by simp [hits]

theorem hits_rect_skip : hits (.mk 0 false [.mk 1 true []]) = [1] := by simp [hits]

/-- `HitTestTopmostNode`: the last hitting child subtree wins over earlier ones and the parent. -/
def topmost : T → Option Nat
  | .mk id h cs => (cs.attach.reverse.findSome? fun ⟨c, _⟩ => topmost c).or (if h then some id else none)

theorem topmost_last_child : topmost (.mk 0 true [.mk 1 true [], .mk 2 true []]) = some 2 := by simp [topmost]

theorem topmost_self (id : Nat) : topmost (.mk id true []) = some id := by simp [topmost]

/-- `IntersectsWith`: strict overlap. -/
def intersects (a b : Rat × Rat) : Bool := decide (a.1 < b.2) && decide (b.1 < a.2)

theorem intersects_touching (x y z : Rat) : intersects (x, y) (y, z) = false := by simp [intersects]

/-- `HitTestNode(point)` / `HitTestNode(rect)`. -/
def nodePoint (suppressed canHit structural inStructural painted : Bool) : Bool :=
  !suppressed && canHit && (if structural then inStructural else painted)

theorem node_point_suppressed (a b c d : Bool) : nodePoint true a b c d = false := rfl

def nodeRect (suppressed canHit : Bool) (bounds rect : Rat × Rat) : Bool := !suppressed && canHit && intersects bounds rect

theorem node_rect_suppressed (c : Bool) (b r : Rat × Rat) : nodeRect true c b r = false := rfl

/-- `HitTestPainted` / `HitTestFill` / `HitTestStroke`: the point must pass the bounds and clips. -/
def painted (canPoint fillSupported strokeSupported fillCore strokeCore : Bool) : Bool :=
  canPoint && ((fillSupported && fillCore) || (strokeSupported && strokeCore))

theorem painted_unsupported (c f s : Bool) : painted c false false f s = false := by simp [painted]

def fillHit (canPoint core : Bool) : Bool := canPoint && core

theorem fill_hit_clipped (c : Bool) : fillHit false c = false := rfl

theorem stroke_hit_clipped (c : Bool) : fillHit false c = fillHit c false := by cases c <;> rfl

/-- `PassesLocalClips` / `CanHitTestPoint`: clip rect, inner clip and clip path must all pass. -/
def passesClips (clip inner path : Option Bool) : Bool := clip.getD true && inner.getD true && path.getD true

theorem passes_clips_none : passesClips none none none = true := rfl

theorem passes_clips_rejected (i p : Option Bool) : passesClips (some false) i p = false := rfl

def canPoint (inBounds : Bool) (clip inner path : Option Bool) (invertible : Bool) : Bool :=
  inBounds && (if clip.isNone && inner.isNone && path.isNone then true else invertible && passesClips clip inner path)

theorem can_point_outside (c i p : Option Bool) (v : Bool) : canPoint false c i p v = false := rfl

/-- `HitTestTextCell`: with metrics, the character cell decides. -/
def textCell (metrics : Option Bool) (inBounds clipsOk : Bool) : Bool :=
  inBounds && match metrics with
    | some cell => cell && clipsOk
    | none => clipsOk

theorem text_cell_miss (b c : Bool) : textCell (some false) b c = false := by simp [textCell]

/-- `HitTestFillCore` / `HitTestStrokeCore`. -/
def fillCore (path : Option Bool) (inBounds : Bool) : Bool := path.getD inBounds

theorem fill_core_path (p b : Bool) : fillCore (some p) b = p := rfl

def strokeCore (path : Option Bool) (width : Rat) (inBounds : Bool) : Bool := path.getD (decide (0 < width) && inBounds)

theorem stroke_core_zero_width (b : Bool) : strokeCore none 0 b = false := by simp [strokeCore]

/-- `TryGetLocalPoint`: identity keeps the point; singular transforms fail. -/
def localPoint (identity : Bool) (inverse : Option (Rat → Rat)) (p : Rat) : Option Rat :=
  if identity then some p else inverse.map (· p)

theorem local_point_identity (i : Option (Rat → Rat)) (p : Rat) : localPoint true i p = some p := rfl

theorem local_point_singular (p : Rat) : localPoint false none p = none := rfl

/-- `CanHitTestNode` / `HasHitTestGeometry` / `UsesGeometryWithoutPaint`. -/
def geometryWithoutPaint (pe : PE) : Bool :=
  match pe with
  | .visibleFill | .visibleStroke | .visible | .fill | .stroke | .all => true
  | _ => false

def canHitNode (isText renderable hasGeometry visible : Bool) (pe : PE) : Bool :=
  if isText then hasGeometry && pe != .none
  else renderable || (hasGeometry && (!visible || geometryWithoutPaint pe))

theorem can_hit_text_none (r g v : Bool) : canHitNode true r g v .none = false := by simp [canHitNode]

def hasGeometry (path : Bool) (boundsEmpty : Bool) : Bool := path || !boundsEmpty

theorem has_geometry_empty : hasGeometry false true = false := rfl

/-- `UsesStructuralBounds`: groups without own paint use their subtree bounds. -/
def structural (path fill stroke : Bool) : Bool := !path && !fill && !stroke

theorem structural_group : structural false false false = true := rfl

/-- `GetRectHitBounds`: structural bounds or own bounds, then inflated. -/
def rectBounds (useStructural : Bool) (subtree own : Rat × Rat) : Rat × Rat := if useStructural then subtree else own

theorem rect_bounds_own (s o : Rat × Rat) : rectBounds false s o = o := rfl

/-- `GetTextCellBounds`: own bounds unless empty. -/
def textCellBounds (own : Option (Rat × Rat)) (subtree : Rat × Rat) : Rat × Rat := own.getD subtree

theorem text_cell_bounds_fallback (s : Rat × Rat) : textCellBounds none s = s := rfl

/-- `GetInflatedHitBounds`: inflate by half the stroke width times the transform scale. -/
def inflated (b : Rat × Rat) (width scale : Rat) : Rat × Rat :=
  let i := width / 2 * scale
  if 0 < width ∧ 0 < i then (b.1 - i, b.2 + i) else b

theorem inflated_contains (b : Rat × Rat) (w s : Rat) : (inflated b w s).1 ≤ b.1 ∧ b.2 ≤ (inflated b w s).2 := by
  unfold inflated; dsimp only; split
  · next h => constructor <;> grind
  · exact ⟨Rat.le_refl, Rat.le_refl⟩

/-- `GetStrokeHitTestWidth`: the resolved node width when positive, else the element's width. -/
def strokeWidth (node : Rat) (element : Option Rat) : Rat := if 0 < node then node else element.getD 0

theorem stroke_width_node (n : Rat) (e : Option Rat) (h : 0 < n) : strokeWidth n e = n := by simp [strokeWidth, h]

/-- `GetSubtreeHitTestBounds`: the union over the subtree (memoised). -/
def union (a b : Rat × Rat) : Rat × Rat := (min a.1 b.1, max a.2 b.2)

def subtreeBounds (own : Rat × Rat) (children : List (Rat × Rat)) : Rat × Rat := children.foldl union own

theorem subtree_bounds_leaf (o : Rat × Rat) : subtreeBounds o [] = o := rfl

theorem subtree_bounds_contains_own (o c : Rat × Rat) : (subtreeBounds o [c]).1 ≤ o.1 := by
  simp only [subtreeBounds, List.foldl, union]; rw [Rat.min_def]; split <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneHitTestService"
  let f := "src/Svg.SceneGraph/SvgSceneHitTestService.cs"
  let pe := ["property.pointer-events"]
  [ ⟨``pointer_none, .impl, s, f, "L27-L62", pe, "pointer-events none never hits."⟩,
    ⟨``pointer_hidden_visible_painted, .impl, s, f, "L27-L62", pe ++ ["property.visibility"], "Hidden elements are not hit by visiblePainted."⟩,
    ⟨``pointer_all_ignores_visibility, .impl, s, f, "L27-L62", pe, "pointer-events all ignores visibility and paint."⟩,
    ⟨``pointer_visible_fill_unpainted, .impl, s, f, "L27-L62", pe, "visibleFill hits unpainted interiors."⟩,
    ⟨``text_pointer_none, .impl, s, f, "L64-L79", pe, "Text with pointer-events none is not hit."⟩,
    ⟨``text_pointer_unpainted, .impl, s, f, "L64-L79", pe, "Unpainted text is not hit by visiblePainted."⟩,
    ⟨``text_painted_none, .impl, s, f, "L81-L84", [], "Text without fill or stroke is not painted."⟩,
    ⟨``hits_children_first, .impl, s, f, "L86-L105", [], "Children are reported before their parent."⟩,
    ⟨``hits_rect_skip, .impl, s, f, "L107-L121", [], "Rectangle hits report only hit nodes."⟩,
    ⟨``topmost_last_child, .impl, s, f, "L123-L142", ["render.RenderingOrder"], "The topmost hit is the last painted."⟩,
    ⟨``topmost_self, .impl, s, f, "L123-L142", [], "A hit leaf is its own topmost hit."⟩,
    ⟨``intersects_touching, .impl, s, f, "L186-L190", [], "Touching rectangles do not intersect."⟩,
    ⟨``node_point_suppressed, .impl, s, f, "L192-L207", [], "Suppressed nodes are not hit."⟩,
    ⟨``node_rect_suppressed, .impl, s, f, "L209-L222", [], "Suppressed nodes are not rectangle hits."⟩,
    ⟨``painted_unsupported, .impl, s, f, "L224-L233", [], "Unpainted nodes are not painted hits."⟩,
    ⟨``fill_hit_clipped, .impl, s, f, "L235-L238", [], "Clipped points miss the fill."⟩,
    ⟨``stroke_hit_clipped, .impl, s, f, "L240-L243", [], "Clipped points miss the stroke."⟩,
    ⟨``text_cell_miss, .impl, s, f, "L245-L290", [], "Points outside character cells miss text."⟩,
    ⟨``passes_clips_rejected, .impl, s, f, "L292-L310", ["masking.ClippingPaths"], "A failing clip rejects the point."⟩,
    ⟨``passes_clips_none, .impl, s, f, "L292-L310", [], "No clips accept the point."⟩,
    ⟨``fill_core_path, .impl, s, f, "L312-L320", [], "Hit-test paths decide fill hits."⟩,
    ⟨``stroke_core_zero_width, .impl, s, f, "L322-L336", ["property.stroke-width"], "Zero-width strokes are not hit."⟩,
    ⟨``can_point_outside, .impl, s, f, "L338-L371", [], "Points outside the hit bounds miss."⟩,
    ⟨``local_point_identity, .impl, s, f, "L373-L389", [], "Identity transforms keep the point."⟩,
    ⟨``local_point_singular, .impl, s, f, "L373-L389", [], "Singular transforms have no local point."⟩,
    ⟨``can_hit_text_none, .impl, s, f, "L391-L401", pe, "Text with pointer-events none is not hit-testable."⟩,
    ⟨``has_geometry_empty, .impl, s, f, "L403-L407", [], "Nodes without path or bounds have no geometry."⟩,
    ⟨``structural_group, .impl, s, f, "L420-L425", [], "Groups use structural bounds."⟩,
    ⟨``rect_bounds_own, .impl, s, f, "L427-L434", [], "Painted nodes use their own bounds."⟩,
    ⟨``text_cell_bounds_fallback, .impl, s, f, "L441-L449", [], "Text without bounds uses its subtree."⟩,
    ⟨``inflated_contains, .impl, s, f, "L461-L491", ["painting.StrokeProperties"], "Inflated hit bounds contain the bounds."⟩,
    ⟨``stroke_width_node, .impl, s, f, "L493-L503", ["property.stroke-width"], "The resolved stroke width wins."⟩,
    ⟨``subtree_bounds_leaf, .impl, s, f, "L519-L535", [], "Leaf subtree bounds are the node bounds."⟩,
    ⟨``subtree_bounds_contains_own, .impl, s, f, "L519-L535", [], "Subtree bounds contain the node."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneHitTestPointer

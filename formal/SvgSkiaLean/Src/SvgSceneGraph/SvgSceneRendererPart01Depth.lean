import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneRenderer.Part01.cs — quantified laws

  The transformed simple-fill fast path: which command lists qualify, agreement between the
  "can create" checks and actual creation, closed polylines, and inline leaf opacity.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererPart01Depth

abbrev P := Int × Int

inductive Cmd | moveTo (p : P) | lineTo (p : P) | close | addRect (l t r b : Int) | addPoly (pts : List P) (close : Bool) | other

def Cmd.isLineTo : Cmd → Bool | .lineTo _ => true | _ => false

/-- `IsClosedPolyline`: `moveTo`, at least two `lineTo`s, then `close`. -/
def isClosedPolyline (cmds : List Cmd) : Bool :=
  match cmds with
  | .moveTo _ :: rest =>
    decide (3 ≤ rest.length) && (match rest.getLast? with | some .close => true | _ => false) &&
      rest.dropLast.all Cmd.isLineTo
  | _ => false

theorem is_closed_polyline_shape (p : P) (pts : List P) (cmds : List Cmd) :
    (isClosedPolyline (.moveTo p :: (pts.map .lineTo ++ [.close])) = true ↔ 2 ≤ pts.length) ∧
    (isClosedPolyline cmds = true → ∃ q rest, cmds = .moveTo q :: rest ∧ rest.getLast? = some .close) := by
  constructor
  · simp only [isClosedPolyline, List.length_append, List.length_map, List.length_singleton,
      List.getLast?_append, List.getLast?_singleton, Option.some_or, List.dropLast_concat,
      Bool.and_true]
    have : (pts.map Cmd.lineTo).all Cmd.isLineTo = true := by simp [Cmd.isLineTo]
    simp only [this, Bool.and_true, decide_eq_true_eq]
    omega
  · intro h
    match cmds, h with
    | .moveTo q :: rest, h =>
      refine ⟨q, rest, rfl, ?_⟩
      simp only [isClosedPolyline, Bool.and_eq_true, decide_eq_true_eq] at h
      obtain ⟨⟨_, hl⟩, _⟩ := h
      split at hl
      · rename_i hc; exact hc
      · simp at hl

/-- `CanCreateTransformedSimpleFillPath(IList<PathCommand>)`. -/
def canCreateCommands (cmds : List Cmd) : Bool :=
  match cmds with
  | [.addRect _ _ _ _] => true
  | [.addPoly pts _] => decide (3 ≤ pts.length)
  | [_] => false
  | _ => isClosedPolyline cmds

/-- `CanCreateTransformedSimpleFillPath(SKPath)`: needs a non-empty command list. -/
def canCreatePath (cmds : List Cmd) : Bool := !cmds.isEmpty && canCreateCommands cmds

/-- `CreateTransformedClosedPolylinePath`: the `moveTo` point and every `lineTo` point mapped. -/
def closedPolylinePoints (tf : P → P) (cmds : List Cmd) : List P :=
  (match cmds.head? with | some (.moveTo p) => [tf p] | _ => []) ++
    (cmds.drop 1).dropLast.filterMap (fun c => match c with | .lineTo q => some (tf q) | _ => none)

/-- `TryCreateTransformedSimpleFillPath`: the transformed polygon points. -/
def tryCreate (tf : P → P) (cmds : List Cmd) : Option (List P) :=
  match cmds with
  | [.addRect l t r b] => some [tf (l, t), tf (r, t), tf (r, b), tf (l, b)]
  | [.addPoly pts _] => if 3 ≤ pts.length then some (pts.map tf) else none
  | [_] => none
  | _ => if isClosedPolyline cmds then some (closedPolylinePoints tf cmds) else none

/-- `CreateTransformedSimpleFillPath(SKPath, SKMatrix)`. -/
def createPath (tf : P → P) (cmds : List Cmd) : Option (List P) :=
  if !cmds.isEmpty then tryCreate tf cmds else none

/-- Creation succeeds exactly when the "can create" check says so. -/
theorem try_create_iff_can_create (tf : P → P) (cmds : List Cmd) :
    (tryCreate tf cmds).isSome = canCreateCommands cmds := by
  unfold tryCreate canCreateCommands
  split <;> (try split) <;> simp_all

/-- A rectangle becomes its four mapped corners, a polygon of at least three points its mapped
    points, a closed polyline its mapped vertices; other single commands are rejected. -/
theorem try_create_shapes (tf : P → P) (l t r b : Int) (pts : List P) (cl : Bool) (p : P) (qs : List P) :
    tryCreate tf [.addRect l t r b] = some [tf (l, t), tf (r, t), tf (r, b), tf (l, b)] ∧
    (3 ≤ pts.length → tryCreate tf [.addPoly pts cl] = some (pts.map tf)) ∧
    (pts.length < 3 → tryCreate tf [.addPoly pts cl] = none) ∧
    tryCreate tf [.close] = none ∧
    (2 ≤ qs.length → tryCreate tf (.moveTo p :: (qs.map .lineTo ++ [.close])) =
      some (closedPolylinePoints tf (.moveTo p :: (qs.map .lineTo ++ [.close])))) := by
  refine ⟨rfl, fun h => by simp [tryCreate, h], fun h => by simp [tryCreate]; omega, rfl, fun h => ?_⟩
  have hc := (is_closed_polyline_shape p qs []).1.mpr h
  match qs, h with
  | _ :: _ :: _, _ =>
    simp only [List.map_cons, List.cons_append] at hc ⊢
    simp only [tryCreate, hc, ↓reduceIte]

/-- The path-level check agrees with the command-level check (an empty path never qualifies). -/
theorem can_create_path_agrees (cmds : List Cmd) : canCreatePath cmds = canCreateCommands cmds := by
  cases cmds with
  | nil => simp [canCreatePath, canCreateCommands, isClosedPolyline]
  | cons c cs => simp [canCreatePath]

/-- The path-level creation is the command-level creation, and an empty path yields nothing. -/
theorem create_path_agrees (tf : P → P) (cmds : List Cmd) :
    createPath tf cmds = tryCreate tf cmds ∧ (createPath tf [] = none) := by
  constructor
  · cases cmds with
    | nil => simp [createPath, tryCreate, isClosedPolyline]
    | cons c cs => simp [createPath]
  · rfl

/-- A closed polyline's polygon is its start point followed by its line points, all mapped. -/
theorem closed_polyline_points_mapped (tf : P → P) (p : P) (pts : List P) :
    closedPolylinePoints tf (.moveTo p :: (pts.map .lineTo ++ [.close])) = (p :: pts).map tf := by
  simp only [closedPolylinePoints, List.head?_cons, List.drop_succ_cons, List.drop_zero,
    List.dropLast_concat, List.map_cons, List.cons_append, List.nil_append, List.cons.injEq, true_and]
  induction pts with
  | nil => rfl
  | cons q qs ih => simp [ih]

/-- `CanInlineSimpleLeafOpacity` (opacity in thousandths). -/
def canInlineOpacity (enableOpacity : Bool) (opacity : Option Int) (value : Int) : Bool :=
  !enableOpacity || opacity.isNone || (decide (0 ≤ value) && decide (value ≤ 1000))

theorem can_inline_opacity_iff (e : Bool) (o : Option Int) (v : Int) :
    canInlineOpacity e o v = false ↔ e = true ∧ o.isSome = true ∧ (v < 0 ∨ 1000 < v) := by
  cases e <;> cases o <;> simp [canInlineOpacity] <;> omega

/-- `RenderTransformedSimpleChild`: the single fill draw, if any, uses `parent ∘ child`. -/
def renderTransformedSimpleChild {M : Type} (preConcat : M → M → M) (displayNone suppressed : Bool)
    (parent child : M) : Option M :=
  if displayNone || suppressed then none else some (preConcat parent child)

theorem render_transformed_simple_child_draws {M : Type} (pc : M → M → M) (dn sup : Bool) (parent child : M) :
    (renderTransformedSimpleChild pc dn sup parent child).isSome = (!dn && !sup) ∧
    (∀ m, renderTransformedSimpleChild pc dn sup parent child = some m → m = pc parent child) := by
  cases dn <;> cases sup <;> simp [renderTransformedSimpleChild]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneRenderer.Part01"
  let f := "src/Svg.SceneGraph/SvgSceneRenderer.Part01.cs"
  [ ⟨``can_inline_opacity_iff, .impl, s, f, "L394-L399", [], "Leaf opacity is inlined unless enabled, declared and outside [0, 1]."⟩,
    ⟨``render_transformed_simple_child_draws, .impl, s, f, "L401-L420", [], "Simple children draw once with the composed transform unless hidden."⟩,
    ⟨``can_create_path_agrees, .impl, s, f, "L437-L441", [], "The path-level fast-path check agrees with the command-level check."⟩,
    ⟨``try_create_iff_can_create, .impl, s, f, "L443-L451", [], "The fast-path check predicts exactly when a transformed fill path is created."⟩,
    ⟨``create_path_agrees, .impl, s, f, "L453-L459", [], "Creating from a path equals creating from its commands; empty paths give nothing."⟩,
    ⟨``try_create_shapes, .impl, s, f, "L461-L495", [], "Rectangles, polygons and closed polylines become transformed polygons; other commands are rejected."⟩,
    ⟨``is_closed_polyline_shape, .impl, s, f, "L497-L515", [], "Closed polylines are moveTo, at least two lineTo commands, then close."⟩,
    ⟨``closed_polyline_points_mapped, .impl, s, f, "L529-L551", [], "A closed polyline maps to the polygon of its transformed points."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererPart01Depth

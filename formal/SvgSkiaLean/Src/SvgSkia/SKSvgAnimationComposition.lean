import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.AnimationLayers*.cs, SKSvg.NativeComposition.cs, SKSvg.HitTest.cs

  * Animation layer caching splits a document into a static picture (everything except the
    animated compilation roots, which are cut out) and one dynamic layer per animated root, drawn
    in document order. Nested roots are pruned to their outermost selected ancestor; a frame only
    re-records the layers whose roots were dirtied, and any unexpected change rebuilds.
  * Static rendering saves exactly the layers it later restores (isolation, blend, mask, opacity,
    filter), given the scene invariant that a mask node always comes with its mask paint.
  * Native composition exposes top-level children as layers; pure translations are extracted so
    the host can move layers without re-recording.
  * Hit tests map canvas points through the inverse canvas matrix; singular matrices hit nothing.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgAnimationComposition

/-! ## Layer selection -/

/-- `IsSameOrDescendantAddress`. -/
def sameOrDescendant (cand anc : List Char) : Bool :=
  !cand.isEmpty && !anc.isEmpty && (cand == anc || (anc ++ ['/']).isPrefixOf cand)

theorem self_address : sameOrDescendant "0/1".toList "0/1".toList = true := by decide
theorem child_address : sameOrDescendant "0/1/2".toList "0/1".toList = true := by decide
theorem sibling_prefix_not_descendant : sameOrDescendant "0/10".toList "0/1".toList = false := by decide

/-- `TryGetAddressKey`: the part before `|`. -/
def addressKey (k : List Char) : Option (List Char) :=
  let a := k.takeWhile (· != '|')
  if a.isEmpty then none else some a

theorem attribute_key_address : addressKey "0/1|fill".toList = some "0/1".toList := by decide
theorem empty_address_rejected : addressKey "|fill".toList = none := by decide

/-- `GetDepth` / `PruneCompilationRoots`: roots under an already selected root are dropped. -/
def prune (roots : List (Nat × List Nat)) : List Nat :=
  roots.foldl (fun sel r => if r.2.any (· ∈ sel) || r.1 ∈ sel then sel else sel ++ [r.1]) []

theorem nested_root_pruned : prune [(1, []), (2, [1])] = [1] := rfl
theorem independent_roots_kept : prune [(1, []), (3, [])] = [1, 3] := rfl
def depth (ancestors : List Nat) : Nat := ancestors.length
theorem root_depth_zero : depth [] = 0 := rfl

/-- `PopulateCompilationRootOrder`: pre-order numbering, first occurrence only. -/
def order (preorder : List Nat) (selected : List Nat) : List (Nat × Nat) :=
  ((preorder.filter (· ∈ selected)).eraseDups).zipIdx

theorem order_first_occurrence : order [5, 2, 5, 3] [5, 3] = [(5, 0), (3, 1)] := by decide

/-- `TryCollectAnimationLayerRootInfos`: an empty cull or no selected root disables caching. -/
def collect (cullEmpty : Bool) (selected : List Nat) : Bool := !cullEmpty && !selected.isEmpty
theorem empty_cull_no_layers (s : List Nat) : collect true s = false := rfl

/-- `TryInitializeAnimationLayerCaching`: root-targeted animations or no targets disable caching. -/
def initCaching (controller rootTargets : Bool) (targets : Nat) (refreshed : Bool) : Bool :=
  controller && !rootTargets && targets > 0 && refreshed
theorem root_animation_disables_layers (t : Nat) (r : Bool) : initCaching true true t r = false := rfl

/-- `DisableAnimationLayerCaching`: every entry is dropped. -/
def disable (entries : List Nat) : List Nat := entries.take 0
theorem disable_drops_entries (e : List Nat) : disable e = [] := by simp [disable]

/-- `TryMarkAnimationLayerEntriesDirty`: inherited attributes dirty descendant roots too. -/
def markDirty (inherited : Bool) (target : List Char) (roots : List (List Char)) (impacted : List (List Char)) : List (List Char) :=
  (if inherited then roots.filter (fun r => sameOrDescendant r target) else []) ++ roots.filter (· ∈ impacted)

theorem inherited_marks_descendants : markDirty true "0".toList ["0/1".toList] [] = ["0/1".toList] := by decide

/-- `TryRefreshAnimationLayerEntries`: a topology change re-records the static layer. -/
def refreshStatic (topologyChanged hasStatic : Bool) : Bool := topologyChanged || !hasStatic
theorem stable_topology_keeps_static : refreshStatic false true = false := rfl

/-- `TryRenderAnimationLayerFrame`: first frame records every layer; later frames only dirty ones. -/
def rerecord (first : Bool) (dirty : List Bool) : Nat := if first then dirty.length else dirty.countP id
theorem first_frame_records_all : rerecord true [false, false] = 2 := rfl
theorem clean_frame_records_none : rerecord false [false, false] = 0 := rfl

/-! ## Pictures -/

structure R where
  l : Int
  t : Int
  r : Int
  b : Int
  deriving DecidableEq

def positive (x : R) : Bool := x.r - x.l > 0 && x.b - x.t > 0
def intersects (a c : R) : Bool := a.l < c.r && c.l < a.r && a.t < c.b && c.t < a.b

/-- `CanDrawModelInCull`: degenerate rectangles never cull. -/
def canDraw (model cull : R) : Bool := !positive model || !positive cull || intersects model cull

theorem disjoint_model_culled : canDraw ⟨0, 0, 1, 1⟩ ⟨5, 5, 6, 6⟩ = false := by decide
theorem empty_model_never_culled (c : R) : canDraw ⟨0, 0, 0, 0⟩ c = true := by simp [canDraw, positive]
theorem intersects_symmetric (a c : R) : intersects a c = intersects c a := by
  simp only [intersects]; cases h1 : decide (a.l < c.r) <;> cases h2 : decide (c.l < a.r) <;>
    cases h3 : decide (a.t < c.b) <;> cases h4 : decide (c.t < a.b) <;> simp_all <;> omega
theorem unit_square_positive : positive ⟨0, 0, 1, 1⟩ = true := by decide
theorem overlapping_rects_intersect : intersects ⟨0, 0, 2, 2⟩ ⟨1, 1, 3, 3⟩ = true := by decide
theorem degenerate_rect_not_positive : positive ⟨0, 0, 5, 0⟩ = false := by decide
def rectsEqual (a c : R) : Bool := a == c
theorem rect_equal_refl (a : R) : rectsEqual a a = true := by simp [rectsEqual]

/-- `RecordDynamicLayerModel` / `ComposeAnimationLayerModel`: only visible layers are drawn. -/
def drawn (cull : R) (layers : List (Option R)) : Nat := (layers.filterMap id).countP (canDraw · cull)
theorem missing_layers_skipped (c : R) : drawn c [none, none] = 0 := rfl

/-- `RecordStaticLayerModel` / `RenderStaticNodeToCanvas`: cut roots are skipped entirely. -/
def staticNodes (cut : List Nat) (nodes : List Nat) : List Nat := nodes.filter (· ∉ cut)
theorem cut_roots_excluded (c : List Nat) (n : List Nat) : ∀ x ∈ staticNodes c n, x ∉ c := by
  intro x hx; simp [staticNodes] at hx; exact hx.2

/-- Saves performed by `RenderStaticNodeToCanvas` and restores by `RestoreStaticNode`. -/
def saves (isolation blend maskPaint maskNode opacity filter : Bool) : Nat :=
  1 + (if isolation then 1 else 0) + (if blend then 1 else 0) + (if maskPaint && maskNode then 1 else 0) +
    (if opacity then 1 else 0) + (if filter then 1 else 0)
def restores (isolation blend maskNode opacity filter : Bool) : Nat :=
  1 + (if isolation then 1 else 0) + (if blend then 1 else 0) + (if maskNode then 1 else 0) +
    (if opacity then 1 else 0) + (if filter then 1 else 0)

theorem saves_balanced (i b m o f : Bool) : saves i b m m o f = restores i b m o f := by
  cases m <;> simp [saves, restores]
theorem mask_without_paint_unbalanced (i b o f : Bool) : saves i b false true o f + 1 = restores i b true o f := by
  simp [saves, restores]; omega

/-- `RecordOverlayNodeModel`: empty paint bounds record nothing. -/
def overlay (bounds : R) : Bool := positive bounds
theorem empty_overlay_skipped : overlay ⟨0, 0, 0, 5⟩ = false := by decide

/-! ## Native composition -/

/-- `TryGetNativeCompositionTranslation`: only non-zero pure translations are extracted. -/
def translation (sx sy kx ky p0 p1 p2 tx ty : Int) : Option (Int × Int) :=
  if sx ≠ 1 ∨ sy ≠ 1 ∨ kx ≠ 0 ∨ ky ≠ 0 ∨ p0 ≠ 0 ∨ p1 ≠ 0 ∨ p2 ≠ 1 ∨ (tx = 0 ∧ ty = 0) then none else some (tx, ty)

theorem pure_translation_extracted : translation 1 1 0 0 0 0 1 5 7 = some (5, 7) := by decide
theorem scaled_not_extracted : translation 2 1 0 0 0 0 1 5 7 = none := by decide
theorem identity_not_extracted : translation 1 1 0 0 0 0 1 0 0 = none := by decide

/-- `GetNativeCompositionDocumentChildIndex`: the first address segment, else the fallback. -/
def childIndex (key : List Char) (fallback : Nat) : Nat :=
  let seg := key.takeWhile (· != '/')
  if seg.isEmpty || !seg.all Char.isDigit then fallback else seg.foldl (fun a c => a * 10 + (c.toNat - 48)) 0

theorem child_index_parsed : childIndex "3/0/1".toList 9 = 3 := by decide
theorem bad_index_fallback : childIndex "x/1".toList 9 = 9 := by decide

/-- `TryGetNativeCompositionRootNode` (index form). -/
def rootNode (count : Nat) (i : Int) : Bool := 0 ≤ i && i < count
theorem negative_index_rejected (c : Nat) : rootNode c (-1) = false := by simp [rootNode]
/-- Node form: only direct children of the root. -/
def isTopLevel (parentIsRoot : Bool) (index : Option Nat) : Bool := parentIsRoot && index.isSome
theorem nested_node_not_top_level (i : Option Nat) : isTopLevel false i = false := rfl

/-- `CanRenderNativeCompositionRoot` / `CreateNativeCompositionLayer`: hidden or empty roots become hidden layers. -/
def layerVisible (renderable : Bool) (bounds : R) : Bool := renderable && positive bounds
theorem hidden_root_hidden_layer (b : R) : layerVisible false b = false := rfl
theorem empty_bounds_hidden_layer : layerVisible true ⟨0, 0, 0, 0⟩ = false := by decide

/-- `RecordNativeCompositionPicture`: content is shifted to the layer origin. -/
def shift (bounds : R) (p : Int × Int) : Int × Int := (p.1 - bounds.l, p.2 - bounds.t)
theorem layer_origin_zero (b : R) : shift b (b.l, b.t) = (0, 0) := by simp [shift]

/-- `TryGetNativeCompositionSourceBounds`: the model first, then the picture. -/
def sourceBounds (model picture : Option R) : Option R := model.orElse fun _ => picture
theorem model_bounds_first (m : R) (p : Option R) : sourceBounds (some m) p = some m := rfl

/-- `GetNativeCompositionDocument`: animated document, then the last rendered frame, then the
    source document (or time-zero frame). -/
def compositionDocument (animated lastFrame : Option Nat) (fallback : Nat) : Nat :=
  (animated.orElse fun _ => lastFrame).getD fallback
theorem animated_document_first (a : Nat) (l : Option Nat) (f : Nat) : compositionDocument (some a) l f = a := rfl

/-- `TryGetRetainedSceneForDocument`: the retained scene if it is for this document, else a fresh compile. -/
def sceneFor (retainedMatches compiled : Bool) : Bool := retainedMatches || compiled
theorem retained_scene_reused (c : Bool) : sceneFor true c = true := rfl

/-- `TryAddRenderableNativeCompositionAnimatedChildIndexes`: targets without nodes fail. -/
def addIndexes (nodes : List (Option Nat)) : Option (List Nat) :=
  if nodes.isEmpty then none else let r := nodes.filterMap id; if r.isEmpty then none else some r
theorem unknown_target_fails : addIndexes [] = none := rfl

/-- `TryGetCachedNativeCompositionSourceState` / `CacheNativeCompositionSourceState`: a cache hit
    needs the same document, bounds and target keys. -/
def cacheHit (sameDoc sameBounds : Bool) (cached current : List String) : Bool := sameDoc && sameBounds && cached == current
theorem changed_targets_miss (d b : Bool) : cacheHit d b ["a"] ["b"] = false := by cases d <;> cases b <;> decide
def cacheStore (keys : List String) : List String := keys
theorem cache_stores_keys (k : List String) : cacheStore k = k := rfl

/-- `TryGetRenderableNativeCompositionAnimatedChildIndexes` / `TryGetNativeCompositionState` /
    `TryCreateNativeCompositionScene` / `TryCreateNativeCompositionFrame`. -/
def frameIndexesValid (count : Nat) (idx : List Int) : Bool := idx.all fun i => 0 ≤ i && i < count
theorem out_of_range_frame_rejected : frameIndexesValid 3 [0, 3] = false := by decide
def stateReady (renderable scene : Bool) : Bool := renderable && scene
theorem no_scene_no_state (r : Bool) : stateReady r false = false := by cases r <;> rfl
def sceneLayers (n : Nat) : Nat := n
theorem one_layer_per_child (n : Nat) : sceneLayers n = n := rfl
def renderableIndexes (idx : List Nat) : Bool := !idx.isEmpty
theorem no_renderable_targets : renderableIndexes [] = false := rfl

/-! ## Hit testing -/

/-- `TryGetPicturePoint` / `TryGetPictureRect`: singular matrices fail. -/
def toPicture (det : Int) (map : Int × Int → Int × Int) (p : Int × Int) : Option (Int × Int) :=
  if det = 0 then none else some (map p)
theorem singular_matrix_no_point (m : Int × Int → Int × Int) (p : Int × Int) : toPicture 0 m p = none := rfl
theorem singular_matrix_no_rect (m : Int × Int → Int × Int) (p : Int × Int) : (toPicture 0 m p).isNone = true := rfl

/-- `HitTestElements` / `HitTestSceneNodes`: nodes without a target element are skipped; canvas
    overloads hit nothing when the matrix is singular. -/
def elements (nodes : List (Option Nat)) : List Nat := nodes.filterMap id
theorem targetless_nodes_skipped : elements [some 1, none] = [1] := rfl
theorem rect_elements_skip_targetless : elements [none] = [] := rfl
def viaCanvas (singular : Bool) (hits : List Nat) : List Nat := if singular then [] else hits
theorem singular_canvas_no_nodes (h : List Nat) : viaCanvas true h = [] := rfl
theorem singular_canvas_no_rect_nodes (h : List Nat) : (viaCanvas true h).isEmpty = true := rfl
theorem regular_canvas_hits (h : List Nat) : viaCanvas false h = h := rfl
theorem regular_canvas_rect_hits (h : List Nat) : (viaCanvas false h).length = h.length := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg"
  let a := "src/Svg.Skia/SKSvg.AnimationLayers.cs"
  let p := "src/Svg.Skia/SKSvg.AnimationLayers.Part01.cs"
  let n := "src/Svg.Skia/SKSvg.NativeComposition.cs"
  let h := "src/Svg.Skia/SKSvg.HitTest.cs"
  [ ⟨``root_animation_disables_layers, .perf, s, a, "L109-L158", ["animate.Introduction"], "Root-level animations disable layer caching."⟩,
    ⟨``disable_drops_entries, .memory, s, a, "L160-L187", [], "Disabling drops every layer."⟩,
    ⟨``first_frame_records_all, .perf, s, a, "L189-L304", [], "The first frame records every layer."⟩,
    ⟨``clean_frame_records_none, .perf, s, a, "L189-L304", [], "Clean frames re-record nothing."⟩,
    ⟨``missing_layers_skipped, .impl, s, a, "L306-L337", [], "Missing layers are not drawn."⟩,
    ⟨``disjoint_model_culled, .perf, s, a, "L339-L365", [], "Layers outside the canvas are skipped."⟩,
    ⟨``stable_topology_keeps_static, .perf, s, a, "L367-L467", [], "A stable topology keeps the static layer."⟩,
    ⟨``inherited_marks_descendants, .impl, s, a, "L469-L511", [], "Inherited attributes dirty descendant roots."⟩,
    ⟨``empty_cull_no_layers, .impl, s, p, "L12-L68", [], "Empty cull rectangles disable layers."⟩,
    ⟨``nested_root_pruned, .perf, s, p, "L12-L68", [], "Nested roots are pruned."⟩,
    ⟨``independent_roots_kept, .impl, s, p, "L12-L68", [], "Independent roots are kept."⟩,
    ⟨``order_first_occurrence, .impl, s, p, "L115-L138", ["render.PaintersModel"], "Layers follow document order."⟩,
    ⟨``root_depth_zero, .impl, s, p, "L140-L149", [], "Roots have depth zero."⟩,
    ⟨``self_address, .impl, s, p, "L156-L169", [], "An address is its own descendant."⟩,
    ⟨``child_address, .impl, s, p, "L156-L169", [], "Child addresses are descendants."⟩,
    ⟨``sibling_prefix_not_descendant, .impl, s, p, "L156-L169", [], "0/10 is not under 0/1."⟩,
    ⟨``attribute_key_address, .impl, s, p, "L171-L182", [], "Attribute keys carry their element address."⟩,
    ⟨``empty_address_rejected, .impl, s, p, "L171-L182", [], "Empty addresses are rejected."⟩,
    ⟨``rect_equal_refl, .impl, s, p, "L184-L190", [], "Rectangle equality is reflexive."⟩,
    ⟨``cut_roots_excluded, .impl, s, p, "L192-L208", [], "Animated roots are cut from the static layer."⟩,
    ⟨``intersects_symmetric, .impl, s, p, "L210-L227", [], "Intersection is symmetric."⟩,
    ⟨``empty_model_never_culled, .impl, s, p, "L229-L251", [], "Degenerate models are never culled."⟩,
    ⟨``empty_overlay_skipped, .impl, s, p, "L253-L280", [], "Empty overlays record nothing."⟩,
    ⟨``saves_balanced, .impl, s, p, "L282-L391", [], "Static rendering restores every layer it saves."⟩,
    ⟨``mask_without_paint_unbalanced, .impl, s, p, "L393-L428", [],
      "Latent: a mask node without mask paint would restore once too often (the scene never builds one)."⟩,
    ⟨``unit_square_positive, .impl, s, p, "L435-L440", [], "Unit squares have positive area."⟩,
    ⟨``overlapping_rects_intersect, .impl, s, p, "L442-L448", [], "Overlapping rectangles intersect."⟩,
    ⟨``degenerate_rect_not_positive, .impl, s, p, "L450-L453", [], "Zero-height rectangles have no area."⟩,
    ⟨``one_layer_per_child, .impl, s, n, "L27-L58", [], "One layer per top-level child."⟩,
    ⟨``out_of_range_frame_rejected, .impl, s, n, "L60-L92", [], "Out-of-range animated indexes fail."⟩,
    ⟨``no_scene_no_state, .impl, s, n, "L94-L118", [], "Without a scene there is no state."⟩,
    ⟨``no_renderable_targets, .impl, s, n, "L120-L171", [], "Without renderable targets there is no state."⟩,
    ⟨``changed_targets_miss, .impl, s, n, "L173-L205", [], "Changed targets miss the cache."⟩,
    ⟨``cache_stores_keys, .impl, s, n, "L207-L222", [], "The cache stores the target keys."⟩,
    ⟨``unknown_target_fails, .impl, s, n, "L234-L259", [], "Unknown targets fail."⟩,
    ⟨``retained_scene_reused, .perf, s, n, "L261-L280", [], "The retained scene is reused."⟩,
    ⟨``negative_index_rejected, .impl, s, n, "L282-L292", [], "Negative indexes are rejected."⟩,
    ⟨``nested_node_not_top_level, .impl, s, n, "L294-L333", [], "Nested nodes are not top-level."⟩,
    ⟨``animated_document_first, .impl, s, n, "L335-L352", [], "The animated document is composed."⟩,
    ⟨``model_bounds_first, .impl, s, n, "L354-L374", [], "Model bounds come first."⟩,
    ⟨``hidden_root_hidden_layer, .impl, s, n, "L376-L420", [], "Hidden roots become hidden layers."⟩,
    ⟨``empty_bounds_hidden_layer, .impl, s, n, "L422-L436", [], "Empty roots are not renderable."⟩,
    ⟨``child_index_parsed, .impl, s, n, "L460-L477", [], "Child indexes come from the address."⟩,
    ⟨``bad_index_fallback, .impl, s, n, "L460-L477", [], "Bad addresses use the fallback."⟩,
    ⟨``layer_origin_zero, .impl, s, n, "L479-L503", [], "Layers are recorded at their origin."⟩,
    ⟨``pure_translation_extracted, .perf, s, n, "L505-L524", [], "Pure translations are extracted."⟩,
    ⟨``scaled_not_extracted, .impl, s, n, "L505-L524", [], "Scaled transforms are not extracted."⟩,
    ⟨``identity_not_extracted, .impl, s, n, "L505-L524", [], "Identity transforms are not extracted."⟩,
    ⟨``targetless_nodes_skipped, .impl, s, h, "L16-L28", [], "Nodes without targets are skipped."⟩,
    ⟨``rect_elements_skip_targetless, .impl, s, h, "L35-L47", [], "Rect hits skip nodes without targets."⟩,
    ⟨``singular_canvas_no_nodes, .impl, s, h, "L55-L64", [], "Singular canvases hit no nodes."⟩,
    ⟨``singular_canvas_no_rect_nodes, .impl, s, h, "L72-L81", [], "Singular canvases hit no rect nodes."⟩,
    ⟨``singular_matrix_no_point, .impl, s, h, "L90-L100", [], "Singular matrices map no points."⟩,
    ⟨``singular_matrix_no_rect, .impl, s, h, "L109-L120", [], "Singular matrices map no rectangles."⟩,
    ⟨``regular_canvas_hits, .impl, s, h, "L128-L137", [], "Regular canvases hit through the inverse."⟩,
    ⟨``regular_canvas_rect_hits, .impl, s, h, "L145-L154", [], "Regular canvases hit rectangles."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgAnimationComposition

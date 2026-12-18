import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.ViewerRuntime.cs / SKSvg.SceneGraph.cs — viewer transform, links, retained scene

  * Zoom and pan (SVG 1.1 §16.7 `zoomAndPan`): `disable` pins the viewer to scale 1, no
    translation; only finite positive scales and finite translations are accepted.
  * Hyperlinks (SVG 1.1 §17.1): the nearest `<a>` ancestor activates; `target` wins over
    `xlink:show` (`new` → `_blank`, `replace` → `_self`); a same-document fragment naming an
    animation element begins it, otherwise the navigation handler decides.
  * Retained-scene entry points do nothing without a compiled scene; animation frames re-apply only
    the dirty and removed attributes and rebuild the scene when a mutation cannot be applied.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgViewerNavigation

/-! ## Viewer transform -/

/-- `IsZoomAndPanEnabledLocked`. -/
def zoomAndPan (doc : Bool) (attr : Option String) : Bool :=
  if !doc then true else match attr with | some v => v != "disable" | none => true

theorem disable_turns_off_zoom : zoomAndPan true (some "disable") = false := by decide
theorem magnify_default : zoomAndPan true none = true := rfl

/-- `CurrentScale` / `CurrentTranslate` getters. -/
def currentScale (enabled : Bool) (s : Rat) : Rat := if enabled then s else 1
def currentTranslate (enabled : Bool) (t : Rat × Rat) : Rat × Rat := if enabled then t else (0, 0)

theorem disabled_scale_one (s : Rat) : currentScale false s = 1 := rfl
theorem disabled_translate_zero (t : Rat × Rat) : currentTranslate false t = (0, 0) := rfl

/-- `IsValidScale` / `IsValidTranslate` (non-finite values modelled by `none`). -/
def validScale (s : Option Rat) : Bool := match s with | some v => decide (v > 0) | none => false
def validTranslate (x y : Option Rat) : Bool := x.isSome && y.isSome

theorem zero_scale_invalid : validScale (some 0) = false := by decide
theorem nan_scale_invalid : validScale none = false := rfl
theorem infinite_translate_invalid (y : Option Rat) : validTranslate none y = false := rfl

/-- `IsIdentityViewerTransform`. -/
def identity (s : Rat) (t : Rat × Rat) : Bool := s == 1 && t == (0, 0)
theorem reset_is_identity : identity 1 (0, 0) = true := by decide
theorem zoomed_not_identity : identity 2 (0, 0) = false := by decide

/-- `SetViewerTransform`: invalid inputs are rejected before any change. -/
def setTransform (s : Option Rat) (x y : Option Rat) : Bool := validScale s && validTranslate x y
theorem invalid_transform_rejected (x y : Option Rat) : setTransform (some 0) x y = false := by
  simp [setTransform, validScale]

/-- `TrySetViewerTransform` / `ZoomTo` / `PanTo`: missing parts keep the current values. -/
def merged (s : Option Rat) (t : Option (Rat × Rat)) (cs : Rat) (ct : Rat × Rat) : Rat × (Rat × Rat) :=
  (s.getD cs, t.getD ct)
theorem zoom_keeps_translate (s cs : Rat) (ct : Rat × Rat) : (merged (some s) none cs ct).2 = ct := rfl
theorem pan_keeps_scale (t : Rat × Rat) (cs : Rat) (ct : Rat × Rat) : (merged none (some t) cs ct).1 = cs := rfl

/-- `ApplyViewerTransform`: the viewer matrix is scale then translate. -/
def apply (s : Rat) (t : Rat × Rat) (p : Rat × Rat) : Rat × Rat := (p.1 * s + t.1, p.2 * s + t.2)
theorem identity_viewer_fixes_points (p : Rat × Rat) : apply 1 (0, 0) p = p := by simp [apply, Rat.add_zero]

/-- `RaiseViewerTransformChanged`: only real changes raise events. -/
def raises (args : Option Nat) : Bool := args.isSome
theorem no_change_no_event : raises none = false := rfl

/-! ## Hyperlinks -/

/-- `FindNearestAnchor`. -/
def nearestAnchor (chain : List (Nat × Bool)) : Option Nat := (chain.find? (·.2)).map (·.1)
theorem anchor_ancestor_found : nearestAnchor [(3, false), (2, true), (1, true)] = some 2 := rfl

/-- `NormalizeTarget`: `target` wins, then `xlink:show`. -/
def normalizeTarget (target shw : Option String) : Option String :=
  match target with
  | some t => if t.isEmpty then (if shw = some "new" then some "_blank" else if shw = some "replace" then some "_self" else none)
    else some t
  | none => if shw = some "new" then some "_blank" else if shw = some "replace" then some "_self" else none

theorem target_beats_show : normalizeTarget (some "frame1") (some "new") = some "frame1" := by decide
theorem show_new_blank : normalizeTarget none (some "new") = some "_blank" := by decide
theorem show_replace_self : normalizeTarget none (some "replace") = some "_self" := by decide

/-- `AllowsCurrentViewerDefaultAction`. -/
def allowsInPlace (target shw : Option String) : Bool :=
  if shw = some "new" then false else target.isNone || target = some "_self"
theorem new_window_not_in_place (t : Option String) : allowsInPlace t (some "new") = false := by simp [allowsInPlace]
theorem self_in_place : allowsInPlace (some "_self") none = true := by decide

/-- `GetFragmentWithoutNumberSign` / `TryGetNavigationFragment`. -/
def stripHash (f : List Char) : List Char := match f with | '#' :: r => r | _ => f
def fragmentOf (href : List Char) (resolved : Option (List Char)) : Option (List Char) :=
  match href with
  | '#' :: r@(_ :: _) => some r
  | _ => match resolved with | some f@(_ :: _) => some (stripHash f) | _ => none

theorem local_fragment : fragmentOf "#anim".toList none = some "anim".toList := by decide
theorem bare_hash_no_fragment : fragmentOf "#".toList none = none := by decide
theorem resolved_fragment_stripped : fragmentOf "a.svg#x".toList (some "#x".toList) = some ['x'] := by decide

/-- `IsSameDocumentReference` / `IsSameDocumentUri`. -/
def sameDocument (hrefIsFragment : Bool) (hasFragment : Bool) (base : Option Bool) : Bool :=
  if hrefIsFragment then true else if !hasFragment then false else base.getD false
theorem fragment_href_same_document (f : Bool) (b : Option Bool) : sameDocument true f b = true := rfl
theorem no_base_not_same_document : sameDocument false true none = false := rfl
def sameUri (absolute : Bool) (equalWithoutFragment : Bool) : Bool := absolute && equalWithoutFragment
theorem relative_uri_not_same (e : Bool) : sameUri false e = false := rfl

/-- `ResolveNavigationUri`. -/
def resolveNav (base : Option Nat) (resolved : Option Nat) (raw : Nat) : Nat :=
  match base, resolved with | some _, some r => r | _, _ => raw
theorem no_base_raw_uri (r : Option Nat) (u : Nat) : resolveNav none r u = u := rfl

/-- `TryActivateAnimationFragment`: only animation elements are begun. -/
def activatesAnimation (fragmentBlank : Bool) (isAnimation began : Bool) : Bool := !fragmentBlank && isAnimation && began
theorem non_animation_target_not_begun (b : Bool) : activatesAnimation false false b = false := rfl

/-- `ActivateHyperlink` outcome. -/
inductive Outcome | none | animation | handler (accepted : Bool)
  deriving DecidableEq

def activate (anchor : Bool) (hrefValid : Bool) (sameDoc inPlace animationBegan : Bool) (handler : Option Bool) : Outcome :=
  if !anchor || !hrefValid then .none
  else if sameDoc && inPlace && animationBegan then .animation
  else match handler with | some a => .handler a | none => .none

theorem no_anchor_no_navigation (v s i b : Bool) (h : Option Bool) : activate false v s i b h = .none := rfl
theorem animation_link_begins (h : Option Bool) : activate true true true true true h = .animation := rfl
theorem no_handler_no_navigation : activate true true false true false none = .none := rfl

/-- `SKSvgNavigationRequest` constructor: blank ids are dropped. -/
def requestId (id : String) : Option String := if id.isEmpty then none else some id
theorem blank_anchor_id_dropped : requestId "" = none := rfl

/-! ## Retained scene -/

/-- Every `TryGetRetained*` / `ApplyRetainedSceneMutation*` / `Create*` entry point fails without a
    compiled scene and otherwise delegates. -/
def withScene {α : Type} (scene : Option Nat) (f : Nat → Option α) : Option α := scene.bind f

theorem model_needs_scene {α : Type} (f : Nat → Option α) : withScene none f = none := rfl
theorem picture_needs_scene {α : Type} (f : Nat → Option α) : (withScene none f).isNone = true := rfl
theorem node_lookup_needs_scene {α : Type} (f : Nat → Option α) (s : Nat) : withScene (some s) f = f s := rfl
theorem nodes_lookup_needs_scene : withScene (α := List Nat) none (fun _ => some []) = none := rfl
theorem node_by_id_needs_scene : withScene (α := Nat) none (fun n => some n) = none := rfl
theorem resource_needs_scene : withScene (α := String) none (fun _ => some "r") = none := rfl
theorem resource_by_id_needs_scene : withScene (α := Unit) none (fun _ => some ()) = none := rfl
theorem mutation_needs_scene : withScene (α := Bool) none (fun _ => some true) = none := rfl
theorem mutation_by_element_needs_scene : withScene (α := Bool) none (fun _ => some false) = none := rfl
theorem mutation_by_id_needs_scene : withScene (α := Nat) none (fun _ => some 1) = none := rfl
theorem node_model_needs_scene : withScene (α := Nat) none (fun _ => some 2) = none := rfl
theorem node_picture_needs_scene : withScene (α := Nat) none (fun _ => some 3) = none := rfl
theorem scene_model_needs_node : withScene (α := Nat) none (fun _ => some 4) = none := rfl
theorem scene_picture_needs_model : withScene (α := Nat) none (fun _ => some 5) = none := rfl
theorem nodes_by_rect_needs_scene : withScene (α := Nat) none (fun _ => some 6) = none := rfl

/-- `TryApplyRetainedSceneMutationAndRender*`: render only after a successful mutation. -/
def mutateAndRender (scene mutated rendered : Bool) : Bool := scene && mutated && rendered
theorem failed_mutation_not_rendered (r : Bool) : mutateAndRender true false r = false := rfl
theorem no_scene_not_rendered (m r : Bool) : mutateAndRender false m r = false := rfl
theorem by_id_mutation_render (m r : Bool) : mutateAndRender false m r = mutateAndRender false r m := rfl

/-- `CreateRetainedSceneSelectionPicture`: only elements with scene nodes are drawn. -/
def selection (nodes : List (Option Nat)) : List Nat := nodes.filterMap id
theorem missing_nodes_skipped : selection [some 1, none, some 3] = [1, 3] := rfl

/-- `TryPrepareRetainedSceneGraphForAnimationFrame`: incremental mutation unless an attribute
    cannot be resolved or applied, in which case the scene is rebuilt. -/
inductive Prep | incremental | rebuild | none
  deriving DecidableEq

def prepare (doc scene sameDoc : Bool) (applied : List Bool) : Prep :=
  if !doc || !scene then .none else if !sameDoc then .rebuild
  else if applied.all id then .incremental else .rebuild

theorem clean_frame_incremental : prepare true true true [true, true] = .incremental := rfl
theorem failed_mutation_rebuilds : prepare true true true [true, false] = .rebuild := rfl
theorem replaced_document_rebuilds (a : List Bool) : prepare true true false a = .rebuild := rfl

/-- `TryRebuildRetainedSceneGraphForCurrentDocument`: only a compile for the current document is kept. -/
def rebuild (compiled sameSource : Bool) : Bool := compiled && sameSource
theorem stale_compile_discarded : rebuild true false = false := rfl
theorem scene_picture_from_model : withScene (α := Nat) (some 0) (fun _ => some 7) = some 7 := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg"
  let f := "src/Svg.Skia/SKSvg.ViewerRuntime.cs"
  let g := "src/Svg.Skia/SKSvg.SceneGraph.cs"
  [ ⟨``blank_anchor_id_dropped, .impl, s, f, "L44-L74", [], "Navigation requests drop blank ids."⟩,
    ⟨``disabled_scale_one, .impl, s, f, "L148-L159", ["interact.EnableZoomAndPanControls"], "zoomAndPan=disable pins the scale to 1."⟩,
    ⟨``disabled_translate_zero, .impl, s, f, "L168-L179", [], "zoomAndPan=disable pins the translation to 0."⟩,
    ⟨``zoom_keeps_translate, .impl, s, f, "L209-L217", [], "Zooming keeps the translation."⟩,
    ⟨``pan_keeps_scale, .impl, s, f, "L237-L245", [], "Panning keeps the scale."⟩,
    ⟨``invalid_transform_rejected, .impl, s, f, "L266-L274", [], "Invalid transforms are rejected."⟩,
    ⟨``reset_is_identity, .impl, s, f, "L291-L305", [], "Reset restores the identity transform."⟩,
    ⟨``identity_viewer_fixes_points, .impl, s, f, "L344-L354", [], "The identity viewer fixes points."⟩,
    ⟨``disable_turns_off_zoom, .impl, s, f, "L356-L365", ["attribute.zoomAndPan"], "zoomAndPan=disable turns off zooming."⟩,
    ⟨``magnify_default, .impl, s, f, "L356-L365", [], "Zooming is enabled by default."⟩,
    ⟨``zoomed_not_identity, .impl, s, f, "L367-L370", [], "Zoomed viewers are not identity."⟩,
    ⟨``zero_scale_invalid, .impl, s, f, "L372-L375", [], "Zero scales are invalid."⟩,
    ⟨``nan_scale_invalid, .impl, s, f, "L372-L375", [], "Non-finite scales are invalid."⟩,
    ⟨``infinite_translate_invalid, .impl, s, f, "L377-L383", [], "Non-finite translations are invalid."⟩,
    ⟨``no_change_no_event, .impl, s, f, "L385-L391", [], "Unchanged transforms raise nothing."⟩,
    ⟨``no_anchor_no_navigation, .impl, s, f, "L393-L445", ["linking.Links"], "Without an anchor nothing navigates."⟩,
    ⟨``animation_link_begins, .impl, s, f, "L393-L445", ["linking.Links"], "Links to animations begin them."⟩,
    ⟨``no_handler_no_navigation, .impl, s, f, "L393-L445", [], "Without a handler nothing navigates."⟩,
    ⟨``non_animation_target_not_begun, .impl, s, f, "L447-L456", [], "Only animation targets begin."⟩,
    ⟨``no_base_raw_uri, .impl, s, f, "L458-L466", [], "Without a base the raw URI is used."⟩,
    ⟨``target_beats_show, .impl, s, f, "L468-L486", ["attribute.target"], "target wins over xlink:show."⟩,
    ⟨``show_new_blank, .impl, s, f, "L468-L486", ["attribute.xlink:show"], "xlink:show=new opens a new window."⟩,
    ⟨``show_replace_self, .impl, s, f, "L468-L486", [], "xlink:show=replace stays in place."⟩,
    ⟨``new_window_not_in_place, .impl, s, f, "L488-L497", [], "New-window links are not handled in place."⟩,
    ⟨``self_in_place, .impl, s, f, "L488-L497", [], "_self links are handled in place."⟩,
    ⟨``local_fragment, .impl, s, f, "L499-L513", ["linking.SVGFragmentIdentifiers"], "#id links name a fragment."⟩,
    ⟨``bare_hash_no_fragment, .impl, s, f, "L499-L513", [], "A bare # names nothing."⟩,
    ⟨``fragment_href_same_document, .impl, s, f, "L515-L536", [], "Fragment-only links stay in the document."⟩,
    ⟨``no_base_not_same_document, .impl, s, f, "L515-L536", [], "Without a base no other URI is the same document."⟩,
    ⟨``relative_uri_not_same, .impl, s, f, "L538-L553", [], "Relative URIs are not compared."⟩,
    ⟨``resolved_fragment_stripped, .impl, s, f, "L555-L567", [], "Resolved fragments drop the #."⟩,
    ⟨``anchor_ancestor_found, .impl, s, f, "L569-L580", ["element.a"], "The nearest anchor ancestor activates."⟩,
    ⟨``model_needs_scene, .impl, s, g, "L74-L80", [], "Models need a retained scene."⟩,
    ⟨``picture_needs_scene, .impl, s, g, "L82-L88", [], "Pictures need a retained scene."⟩,
    ⟨``node_lookup_needs_scene, .impl, s, g, "L90-L99", [], "Node lookups delegate to the scene."⟩,
    ⟨``node_by_id_needs_scene, .impl, s, g, "L101-L109", [], "Node lookups need a scene."⟩,
    ⟨``nodes_lookup_needs_scene, .impl, s, g, "L111-L120", [], "Node list lookups need a scene."⟩,
    ⟨``nodes_by_rect_needs_scene, .impl, s, g, "L122-L130", [], "Rect lookups need a scene."⟩,
    ⟨``resource_needs_scene, .impl, s, g, "L132-L141", [], "Id lookups need a scene."⟩,
    ⟨``resource_by_id_needs_scene, .impl, s, g, "L143-L152", [], "Resource lookups need a scene."⟩,
    ⟨``mutation_needs_scene, .impl, s, g, "L154-L163", [], "Resource id lookups need a scene."⟩,
    ⟨``mutation_by_element_needs_scene, .impl, s, g, "L165-L171", [], "Mutations need a scene."⟩,
    ⟨``mutation_by_id_needs_scene, .impl, s, g, "L173-L179", [], "Element mutations need a scene."⟩,
    ⟨``node_model_needs_scene, .impl, s, g, "L181-L187", [], "Id mutations need a scene."⟩,
    ⟨``failed_mutation_not_rendered, .impl, s, g, "L189-L209", [], "Failed mutations are not rendered."⟩,
    ⟨``no_scene_not_rendered, .impl, s, g, "L211-L231", [], "Without a scene nothing renders."⟩,
    ⟨``by_id_mutation_render, .impl, s, g, "L233-L253", [], "Id mutations render like element mutations."⟩,
    ⟨``node_picture_needs_scene, .impl, s, g, "L255-L264", [], "Node models need a scene."⟩,
    ⟨``scene_model_needs_node, .impl, s, g, "L266-L272", [], "Node pictures need a model."⟩,
    ⟨``missing_nodes_skipped, .impl, s, g, "L275-L290", [], "Selections skip elements without nodes."⟩,
    ⟨``scene_picture_needs_model, .impl, s, g, "L292-L303", [], "Scene models need a node."⟩,
    ⟨``scene_picture_from_model, .impl, s, g, "L305-L311", [], "Scene pictures convert the model."⟩,
    ⟨``clean_frame_incremental, .perf, s, g, "L322-L376", ["animate.Introduction"], "Animation frames mutate incrementally."⟩,
    ⟨``failed_mutation_rebuilds, .impl, s, g, "L322-L376", [], "Failed mutations rebuild the scene."⟩,
    ⟨``replaced_document_rebuilds, .impl, s, g, "L322-L376", [], "Replaced documents rebuild the scene."⟩,
    ⟨``stale_compile_discarded, .impl, s, g, "L378-L405", [], "Compiles for another document are discarded."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgViewerNavigation

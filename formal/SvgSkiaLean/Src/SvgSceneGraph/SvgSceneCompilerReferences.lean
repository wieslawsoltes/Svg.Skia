import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part07.cs — marker references, feature gating, direct visuals

  * Marker references (SVG 1.1 §11.6.2 `marker-start`/`-mid`/`-end` and the `marker` shorthand):
    the element's own declaration wins (`none`/`initial` declare no marker, `inherit`/`unset` use the
    computed value), then the computed style, the DOM property and finally the raw attribute. URIs
    accept `url(…)`, quoted values and bare IRIs; `none`/`inherit`/blank give no URI.
  * Declaration scans (`SubtreeMayContain…`) are `any` over the subtree.
  * Requested cascaded features by element kind; conditional processing (§5.8.2) is skipped when
    the document declares no conditional attributes or they are ignored.
  * Direct path visuals, the effective document cull rect fallback chain and default hit-test
    targets (graphics elements are their own targets; containers are not).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerReferences

/-! ## Marker references -/

/-- `HasMarkerVisualChildren`: `any` over the children's "is visual" flags. -/
def hasVisualChildren (children : List Bool) : Bool := children.any id

theorem childless_marker_empty : hasVisualChildren [] = false := rfl

/-- Own declaration outcome (`TryGetOwnMarkerReferenceDeclaration`). -/
inductive Own | none | noMarker | cssWide (computed : Option Nat) | uri (u : Option Nat) | invalid

def ownDeclared : Own → Option (Option Nat)
  | .none | .invalid => Option.none
  | .noMarker => some Option.none
  | .cssWide c => some c
  | .uri u => u.map some

/-- `GetEffectiveMarkerReferenceUri`: own declaration, computed value, DOM property, attribute. -/
def effectiveMarker (own : Own) (computed dom attr : Option Nat) : Option Nat :=
  match ownDeclared own with
  | some r => r
  | Option.none => computed <|> dom <|> attr

theorem marker_none_declares_none (c d a : Option Nat) : effectiveMarker .noMarker c d a = Option.none := rfl

theorem own_uri_wins (u : Nat) (c d a : Option Nat) : effectiveMarker (.uri (some u)) c d a = some u := rfl

theorem invalid_own_falls_back (c d a : Option Nat) : effectiveMarker .invalid c d a = (c <|> d <|> a) := rfl

theorem attribute_last (a : Option Nat) : effectiveMarker .none Option.none Option.none a = a := by
  simp [effectiveMarker, ownDeclared]

/-- `HasMarkerReference`: any of the three positions. -/
def hasMarker (start mid end_ : Option Nat) : Bool := start.isSome || mid.isSome || end_.isSome

theorem no_markers (_u : Unit) : hasMarker Option.none Option.none Option.none = false := rfl

/-- `GetComputedMarkerReferenceUri`. -/
def computedMarker (computed : Option (Option Nat)) : Option Nat := computed.bind id

theorem missing_computed_marker : computedMarker Option.none = Option.none := rfl

/-- `TryCreateMarkerReferenceUri` (on the normalised value). -/
inductive Raw | none | inherit | url (inner : String) | quoted (inner : String) | bare (v : String)

def markerUri (r : Raw) : Option String :=
  match r with
  | .none | .inherit => Option.none
  | .url s | .quoted s | .bare s => if s.isEmpty then Option.none else some s

theorem none_marker_uri : markerUri .none = Option.none ∧ markerUri .inherit = Option.none := ⟨rfl, rfl⟩

theorem empty_url_no_uri : markerUri (.url "") = Option.none := rfl

theorem url_unwrapped (s : String) (h : s ≠ "") : markerUri (.url s) = some s := by
  simp [markerUri, h]

/-- `TryGetUriAttribute`: blank attributes give no URI. -/
def uriAttribute (blank : Bool) (r : Raw) : Option String := if blank then Option.none else markerUri r

theorem blank_attribute_no_uri (r : Raw) : uriAttribute true r = Option.none := rfl

/-- `HasRecursiveMarkerReference`: only marker-capable elements can recurse. -/
def recursiveMarker (isMarkerElement recursive : Bool) : Bool := isMarkerElement && recursive

theorem non_marker_not_recursive (r : Bool) : recursiveMarker false r = false := rfl

/-! ## Declaration scans and features -/

/-- `SubtreeMayContainMarkerReferenceDeclarations` / `SubtreeMayContainClipPathDeclarations` over the
    pre-order candidate flags. -/
def subtreeHas (preorder : List Bool) : Bool := preorder.any id

theorem subtree_root_candidate (rest : List Bool) : subtreeHas (true :: rest) = true := rfl

theorem subtree_found_anywhere (pre post : List Bool) : subtreeHas (pre ++ true :: post) = true := by
  simp [subtreeHas]

/-- `HasOwnClipPathDeclarationCandidate`: a non-blank style or attribute value. -/
def clipCandidate (style attr : Option String) : Bool :=
  (style.any (!·.isEmpty)) || (attr.any (!·.isEmpty))

theorem no_clip_declaration : clipCandidate Option.none Option.none = false := rfl

/-- `GetRequestedCascadedStyleFeatureFlags`: (marker, blend+cursor, isolation+background). -/
def requested (isVisual isUse hasChildren isContainer : Bool) : Bool × Bool × Bool :=
  (isVisual || isUse || hasChildren, isVisual || isContainer, isContainer)

theorem leaf_non_visual_requests_nothing : requested false false false false = (false, false, false) := rfl

theorem container_requests_isolation (v u c : Bool) : (requested v u c true).2.2 = true := rfl

/-- `FilterIgnoredConditionalProcessingFeatureFlags` / `HasFeatures`: ignored attributes are removed;
    with nothing left to test every element passes. -/
def activeFlags (declared ignored : List Nat) : List Nat := declared.filter (· ∉ ignored)

def hasFeatures (declared ignored : List Nat) (passes : Bool) : Bool := (activeFlags declared ignored).isEmpty || passes

theorem undeclared_conditions_pass (i : List Nat) (p : Bool) : hasFeatures [] i p = true := by simp [hasFeatures, activeFlags]

theorem ignored_conditions_pass (d : List Nat) (p : Bool) : hasFeatures d d p = true := by
  simp [hasFeatures, activeFlags]

/-! ## Direct visuals -/

/-- `TryGetDirectVisualElement`: the seven basic shapes and paths. -/
inductive Elem | path | rect | circle | ellipse | line | polyline | polygon | text | group
  deriving DecidableEq, Repr

def directVisual : Elem → Bool | .text | .group => false | _ => true

theorem basic_shapes_direct : [Elem.path, .rect, .circle, .ellipse, .line, .polyline, .polygon].all directVisual = true := rfl

theorem text_not_direct : directVisual .text = false := rfl

/-- `CreateDirectPathVisual`: outcome by paint availability (stroke failure keeps the fallback path). -/
inductive Visual | path | none | fallback
  deriving DecidableEq, Repr

def directPathVisual (fillOk strokeOk contextStroke hasFill hasStroke emptyCull : Bool) : Visual :=
  if fillOk && !strokeOk && !contextStroke then .fallback
  else if !hasFill && !hasStroke then .none
  else if emptyCull then .none
  else .path

theorem unpainted_path_dropped (c e : Bool) : directPathVisual true true c false false e = .none := by
  cases c <;> rfl

theorem failed_stroke_falls_back (hf hs e : Bool) : directPathVisual true false false hf hs e = .fallback := rfl

/-! ## Cull rect and hit testing -/

/-- `GetEffectiveDocumentCullRect`: the first rect with positive area among the requested cull
    rect, the renderable bounds and the transformed bounds; else the requested rect. -/
def positive (r : Int × Int) : Bool := decide (r.1 > 0) && decide (r.2 > 0)

def effectiveCull (requested renderable transformed : Int × Int) : Int × Int :=
  if positive requested then requested else if positive renderable then renderable
  else if positive transformed then transformed else requested

theorem requested_cull_wins (r a b : Int × Int) (h : positive r = true) : effectiveCull r a b = r := by
  simp [effectiveCull, h]

theorem empty_scene_keeps_request (r : Int × Int) : effectiveCull r (0, 0) (0, 0) = r := by
  unfold effectiveCull; split <;> rfl

/-- `HasPositiveArea`. -/
theorem zero_area_not_positive (w : Int) : positive (w, 0) = false := by simp [positive]

/-- `AssignGeneratedHitTestTarget`: every generated node gets the same target. -/
def assignTarget {E : Type} (nodes : List Nat) (target : Option E) : List (Option E) := nodes.map fun _ => target

theorem all_nodes_targeted {E : Type} (ns : List Nat) (t : Option E) : ∀ x ∈ assignTarget ns t, x = t := by
  simp [assignTarget]

/-- `GetDefaultHitTestTargetElement`. -/
inductive NodeKind | path | shape | text | image | use | fragment | group | anchor | switch | marker | mask | container | other
  deriving DecidableEq, Repr

def defaultTarget (k : NodeKind) (hasVisuals : Bool) : Bool :=
  match k with
  | .path | .shape | .text | .image | .use => true
  | .other => hasVisuals
  | _ => false

theorem graphics_are_targets : [NodeKind.path, .shape, .text, .image, .use].all (defaultTarget · false) = true := rfl

theorem containers_not_targets : [NodeKind.fragment, .group, .anchor, .switch, .marker, .mask, .container].all (fun k => !defaultTarget k true) = true := rfl

/-- `CompileTemporaryChildrenScene`: a synthetic group root carrying the requested opacity
    (1 when opacity is ignored) with every compilable child appended in order. -/
def temporaryRootOpacity (ignoreOpacity : Bool) (opacity : Int) : Int := if ignoreOpacity then 100 else max 0 (min 100 opacity)

theorem ignored_opacity_is_one (o : Int) : temporaryRootOpacity true o = 100 := rfl

theorem temporary_opacity_clamped (o : Int) : 0 ≤ temporaryRootOpacity false o ∧ temporaryRootOpacity false o ≤ 100 := by
  simp [temporaryRootOpacity]; omega

def temporaryChildren (compiled : List (Option Nat)) : List Nat := compiled.filterMap id

theorem failed_children_skipped (rest : List (Option Nat)) : temporaryChildren (none :: rest) = temporaryChildren rest := rfl

/-- Part08 `TryGetMaskResourceKey` / `GetReferenceUri`: no (or a blank) `mask` value, no key. -/
def maskKey (value : Option String) (resolved : Option Nat) (passes : Bool) : Option Nat :=
  match value with
  | none => none
  | some v => if v.isEmpty then none else match resolved with | some m => if passes then some m else none | none => none

theorem no_mask_no_key (r : Option Nat) (p : Bool) : maskKey none r p = none := rfl

theorem blank_mask_reference (r : Option Nat) (p : Bool) : maskKey (some "") r p = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part07.cs"
  [ ⟨``ignored_opacity_is_one, .impl, s, f, "L314-L404", ["masking.ObjectAndGroupOpacityProperties"],
      "Temporary scenes ignore opacity when requested."⟩,
    ⟨``temporary_opacity_clamped, .impl, s, f, "L314-L404", ["masking.ObjectAndGroupOpacityProperties"],
      "Temporary scene opacity is clamped to [0, 1]."⟩,
    ⟨``failed_children_skipped, .impl, s, f, "L314-L404", [],
      "Children that fail to compile are skipped."⟩,
    ⟨``no_mask_no_key, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs", "L125-L138", ["property.mask"],
      "Without a mask reference there is no mask key."⟩,
    ⟨``blank_mask_reference, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs", "L415-L425", [],
      "Blank reference values give no URI."⟩,
    ⟨``childless_marker_empty, .impl, s, f, "L17-L28", ["painting.MarkerElement"],
      "A marker without children has no visual content."⟩,
    ⟨``marker_none_declares_none, .impl, s, f, "L30-L51", ["property.marker-start"],
      "marker-start:none suppresses the marker."⟩,
    ⟨``own_uri_wins, .impl, s, f, "L30-L51", ["property.marker-start"],
      "The element's own marker declaration wins."⟩,
    ⟨``invalid_own_falls_back, .impl, s, f, "L53-L64", ["property.marker"],
      "Invalid own declarations fall back to the computed value."⟩,
    ⟨``attribute_last, .impl, s, f, "L30-L51", [],
      "The raw attribute is the last fallback."⟩,
    ⟨``missing_computed_marker, .impl, s, f, "L103-L108", [],
      "Without a computed value there is no computed marker."⟩,
    ⟨``no_markers, .impl, s, f, "L110-L115", ["painting.MarkerProperties"],
      "Without marker references an element has no markers."⟩,
    ⟨``subtree_root_candidate, .perf, s, f, "L117-L157", [],
      "Marker declaration scans stop at the first candidate."⟩,
    ⟨``subtree_found_anywhere, .impl, s, f, "L166-L188", [],
      "Clip-path declaration scans find candidates anywhere in the subtree."⟩,
    ⟨``no_clip_declaration, .impl, s, f, "L190-L194", [],
      "Without clip-path style or attribute there is no candidate."⟩,
    ⟨``leaf_non_visual_requests_nothing, .perf, s, f, "L196-L218", [],
      "Leaf non-visual elements request no cascaded features."⟩,
    ⟨``container_requests_isolation, .impl, s, f, "L196-L218", [],
      "Containers request isolation and enable-background."⟩,
    ⟨``non_marker_not_recursive, .impl, s, f, "L234-L240", [],
      "Only marker-capable elements can reference markers recursively."⟩,
    ⟨``blank_attribute_no_uri, .impl, s, f, "L242-L251", [],
      "Blank URI attributes give no URI."⟩,
    ⟨``none_marker_uri, .impl, s, f, "L253-L278", ["property.marker-start"],
      "none and inherit give no marker URI."⟩,
    ⟨``empty_url_no_uri, .impl, s, f, "L253-L278", [],
      "url() with an empty IRI gives no URI."⟩,
    ⟨``url_unwrapped, .impl, s, f, "L253-L278", ["painting.MarkerProperties"],
      "url(...) is unwrapped to its IRI."⟩,
    ⟨``undeclared_conditions_pass, .perf, s, f, "L280-L290", ["struct.ConditionalProcessing"],
      "Without conditional attributes every element passes."⟩,
    ⟨``ignored_conditions_pass, .impl, s, f, "L292-L312", ["struct.ConditionalProcessing"],
      "Ignored conditional attributes are not tested."⟩,
    ⟨``basic_shapes_direct, .perf, s, f, "L416-L431", ["shapes.Introduction"],
      "Paths and the basic shapes compile directly."⟩,
    ⟨``text_not_direct, .impl, s, f, "L416-L431", [],
      "Text is not a direct path visual."⟩,
    ⟨``unpainted_path_dropped, .impl, s, f, "L433-L504", [],
      "A path with neither fill nor stroke paint produces no visual."⟩,
    ⟨``failed_stroke_falls_back, .impl, s, f, "L433-L504", [],
      "An unresolvable stroke paint falls back to the full compiler."⟩,
    ⟨``requested_cull_wins, .impl, s, f, "L506-L524", [],
      "A requested cull rect with area is used."⟩,
    ⟨``empty_scene_keeps_request, .impl, s, f, "L506-L524", [],
      "An empty scene keeps the requested cull rect."⟩,
    ⟨``zero_area_not_positive, .impl, s, f, "L526-L529", [],
      "Zero-height rects have no positive area."⟩,
    ⟨``all_nodes_targeted, .impl, s, f, "L536-L545", ["interact.hit-testing"],
      "Generated nodes hit-test as their source element."⟩,
    ⟨``graphics_are_targets, .impl, s, f, "L547-L572", ["interact.hit-testing"],
      "Graphics nodes are their own hit-test targets."⟩,
    ⟨``containers_not_targets, .impl, s, f, "L547-L572", ["interact.hit-testing"],
      "Container nodes are not hit-test targets."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerReferences

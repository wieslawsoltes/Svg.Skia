import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneRenderer.cs — rendering entry points and paint order

  `PushDocumentFonts`, `Render` (falls back to the root bounds as cull rectangle), `RenderSelection`
  with `SelectionRenderContext` (a node is included when it or one of its descendants is selected),
  `RenderNodePicture`, `RenderBackgroundToCanvasCore` (layer order: isolation, blend, mask,
  opacity, filter; nodes on the path to `until` skip their compositing layers),
  `DrawNodeLocalVisuals`, `RenderNodeContentToCanvas`, `RenderBackgroundNodeContentToCanvas` and
  the two paint-order phase dispatchers (each order draws fill, stroke and markers exactly once).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererPipeline

/-- `PushDocumentFonts`: needs a source document and a font-loading asset loader. -/
def pushFonts (hasDocument fontLoader : Bool) : Bool := hasDocument && fontLoader

theorem push_fonts_no_document (f : Bool) : pushFonts false f = false := rfl

/-- `Render` / `RenderSelection` cull rectangle: the document cull rect, else the root bounds. -/
def cullRect (cullEmpty : Bool) (cull root : Nat) (rootEmpty : Bool) : Option Nat :=
  if !cullEmpty then some cull else if rootEmpty then none else some root

theorem cull_falls_back (c r : Nat) : cullRect true c r false = some r := rfl

theorem cull_none (c r : Nat) : cullRect true c r true = none := rfl

/-- `Render`: a missing document gives no picture. -/
def render (doc : Option Nat) (cull : Option Nat) : Option Nat := doc.bind fun _ => cull

theorem render_null (c : Option Nat) : render none c = none := rfl

/-- `SelectionRenderContext`: ancestors are collected along parent chains, stopping at the first
    ancestor already collected. -/
def addChain (parent : Nat → Option Nat) : Nat → Nat → List Nat → List Nat
  | 0, _, acc => acc
  | fuel + 1, n, acc =>
    match parent n with
    | none => acc
    | some p => if p ∈ acc then acc else addChain parent fuel p (p :: acc)

def ancestors (parent : Nat → Option Nat) (selected : List Nat) : List Nat :=
  selected.foldl (fun acc n => addChain parent 10 n acc) []

def includes (parent : Nat → Option Nat) (selected : List Nat) (n : Nat) : Bool :=
  selected.contains n || (ancestors parent selected).contains n

/-- Tree `0 ← 1 ← {2, 3}`, `4 ← 0`… concretely: parents 1→0, 2→1, 3→1, 5→4. -/
def sampleParent : Nat → Option Nat
  | 1 => some 0
  | 2 => some 1
  | 3 => some 1
  | 5 => some 4
  | _ => none

theorem selection_includes_ancestors : includes sampleParent [2, 3] 0 = true ∧ includes sampleParent [2, 3] 1 = true ∧
    includes sampleParent [2, 3] 4 = false ∧ includes sampleParent [2, 3] 5 = false := by decide

theorem selection_includes_selected (p : Nat → Option Nat) (s : List Nat) (n : Nat) (h : n ∈ s) : includes p s n = true := by
  simp [includes, h]

/-- `RenderSelection`: empty selections and selections outside the root draw nothing. -/
def selectionPicture (count : Nat) (rootIncluded : Bool) (cull : Option Nat) : Option Nat :=
  if count = 0 then none else if !rootIncluded then none else cull

theorem selection_empty (r : Bool) (c : Option Nat) : selectionPicture 0 r c = none := rfl

/-- `RenderNodePicture`: an explicit clip wins over the node bounds. -/
def nodeCull (clip : Option Nat) (bounds : Nat) : Nat := clip.getD bounds

theorem node_cull_clip (c b : Nat) : nodeCull (some c) b = c := rfl

/-- `RenderBackgroundToCanvasCore`: compositing layers pushed for a node. -/
inductive Layer where
  | isolation
  | blend
  | mask
  | opacity
  | filter
  deriving DecidableEq

def layers (onUntilPath mask opacity filter blend isolation : Bool) : List Layer :=
  if onUntilPath then [] else
    let iso := isolation && !blend && !mask && !opacity && !filter
    (if iso then [.isolation] else []) ++ (if blend then [.blend] else []) ++ (if mask then [.mask] else []) ++
    (if opacity then [.opacity] else []) ++ (if filter then [.filter] else [])

theorem layers_on_until_path (m o f b i : Bool) : layers true m o f b i = [] := rfl

theorem layers_order : layers false true true true true false = [.blend, .mask, .opacity, .filter] := rfl

theorem isolation_only_alone (m o f b : Bool) (h : m || o || f || b = true) : Layer.isolation ∉ layers false m o f b true := by
  cases m <;> cases o <;> cases f <;> cases b <;> simp_all [layers]

/-- Early exits: reaching `until` stops; hidden or suppressed nodes are skipped successfully. -/
def backgroundEntry (isUntil displayNone suppressed : Bool) : Option Bool :=
  if isUntil then some false else if displayNone || suppressed then some true else none

theorem background_until (d s : Bool) : backgroundEntry true d s = some false := rfl

theorem background_hidden (s : Bool) : backgroundEntry false true s = some true := rfl

/-- `DrawNodeLocalVisuals`: a recorded local model wins; otherwise fill then stroke of the path. -/
inductive Draw where
  | picture
  | fill
  | stroke
  deriving DecidableEq

def localDraws (model path fill stroke : Bool) : List Draw :=
  if model then [.picture] else if !path then [] else (if fill then [.fill] else []) ++ (if stroke then [.stroke] else [])

theorem local_model_wins (p f s : Bool) : localDraws true p f s = [.picture] := rfl

theorem local_fill_before_stroke : localDraws false true true true = [.fill, .stroke] := rfl

/-- `RenderNodeContentToCanvas`: selection ancestors contribute only their children. -/
inductive Content where
  | childrenOnly
  | localThenChildren
  | phasesThenChildren
  deriving DecidableEq

def content (selection paintOrder : Bool) : Content :=
  if selection then .childrenOnly else if !paintOrder then .localThenChildren else .phasesThenChildren

theorem selection_children_only (p : Bool) : content true p = .childrenOnly := rfl

/-- `RenderBackgroundNodeContentToCanvas`: the same without selection. -/
theorem background_content_plain : content false false = .localThenChildren := rfl

/-- Paint-order phases. -/
inductive Phase where
  | fill
  | stroke
  | markers
  deriving DecidableEq

inductive Order where
  | normal
  | fillMarkersStroke
  | strokeFillMarkers
  | strokeMarkersFill
  | markersFillStroke
  | markersStrokeFill

def phases : Order → List Phase
  | .fillMarkersStroke => [.fill, .markers, .stroke]
  | .strokeFillMarkers => [.stroke, .fill, .markers]
  | .strokeMarkersFill => [.stroke, .markers, .fill]
  | .markersFillStroke => [.markers, .fill, .stroke]
  | .markersStrokeFill => [.markers, .stroke, .fill]
  | .normal => [.fill, .stroke, .markers]

theorem phases_each_once (o : Order) (p : Phase) : (phases o).count p = 1 := by
  cases o <;> cases p <;> decide

/-- The background variant uses the same dispatch. -/
theorem background_phases_length (o : Order) : (phases o).length = 3 := by cases o <;> rfl

/-- Phases stop at the first failure (`&&`). -/
def runPhases (ok : Phase → Bool) (ps : List Phase) : Bool := ps.all ok

theorem run_phases_stop (ok : Phase → Bool) (o : Order) (p : Phase) (h : ok p = false) : runPhases ok (phases o) = false := by
  cases o <;> cases p <;> simp_all [runPhases, phases]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneRenderer"
  let f := "src/Svg.SceneGraph/SvgSceneRenderer.cs"
  [ ⟨``push_fonts_no_document, .impl, s, f, "L19-L28", ["element.font-face"], "Without a document no fonts are pushed."⟩,
    ⟨``render_null, .impl, s, f, "L30-L53", [], "A missing scene renders nothing."⟩,
    ⟨``cull_falls_back, .impl, s, f, "L30-L53", [], "An empty cull rectangle falls back to the root bounds."⟩,
    ⟨``cull_none, .impl, s, f, "L60-L84", [], "Empty bounds render nothing."⟩,
    ⟨``selection_empty, .impl, s, f, "L60-L84", [], "Empty selections render nothing."⟩,
    ⟨``selection_includes_ancestors, .impl, s, f, "L91-L98", [], "Ancestors of selected nodes are included."⟩,
    ⟨``selection_includes_selected, .impl, s, f, "L100-L100", [], "Selected nodes are included."⟩,
    ⟨``node_cull_clip, .impl, s, f, "L103-L125", [], "An explicit clip is the node picture's cull rectangle."⟩,
    ⟨``background_until, .impl, s, f, "L316-L432", ["filters.AccessingBackgroundImage"], "Background rendering stops at the target node."⟩,
    ⟨``background_hidden, .impl, s, f, "L316-L432", ["property.display"], "Hidden nodes are skipped."⟩,
    ⟨``layers_on_until_path, .impl, s, f, "L316-L432", ["filters.AccessingBackgroundImage"], "Ancestors of the target push no layers."⟩,
    ⟨``layers_order, .impl, s, f, "L316-L432", ["masking.Masking"], "Layers nest blend, mask, opacity, filter."⟩,
    ⟨``isolation_only_alone, .impl, s, f, "L316-L432", [], "Isolation needs no other layer."⟩,
    ⟨``local_model_wins, .impl, s, f, "L434-L462", [], "Recorded local models are drawn as is."⟩,
    ⟨``local_fill_before_stroke, .impl, s, f, "L434-L462", ["painting.FillProperties"], "Local fill is drawn before stroke."⟩,
    ⟨``selection_children_only, .impl, s, f, "L464-L494", [], "Selection ancestors draw only their children."⟩,
    ⟨``background_content_plain, .impl, s, f, "L496-L518", [], "Nodes without paint order draw locally then children."⟩,
    ⟨``phases_each_once, .impl, s, f, "L520-L554", [], "Every paint order draws each phase once."⟩,
    ⟨``run_phases_stop, .impl, s, f, "L520-L554", [], "A failing phase stops the node."⟩,
    ⟨``background_phases_length, .impl, s, f, "L556-L589", [], "Background paint order has three phases."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererPipeline

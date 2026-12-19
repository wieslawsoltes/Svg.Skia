import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneDocument.Part02.cs — runtime payload resolution

  `ResolveRuntimePayloadTree` (document feature hints apply only to the document root),
  `ResolveRuntimePayload` (opacity, mask, clip, paint and filter payloads of one node),
  `GetCachedFillPaint`, `GetFillPayload`, `GetStrokePayload`, `HasOwnPaintPayload`,
  `RequiresResolvedFillPayload`, `ResolveClipPath`, `ResolveMaskPayload`, `ResolveFilterPayload`,
  `ResolveUntrackedFilterPayload`, `CollectResourceDependents` (transitive over reverse
  dependencies) and `Traverse` (pre-order).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentPayloads

/-- `ResolveRuntimePayloadTree`: a subtree assumes every declaration kind may occur. -/
def featureHint (isDocumentRoot hint : Bool) : Bool := if isDocumentRoot then hint else true

theorem subtree_assumes_declarations (h : Bool) : featureHint false h = true := rfl

theorem root_uses_hint (h : Bool) : featureHint true h = h := rfl

/-- `ResolveRuntimePayload` opacity: ignored opacity is 1 with no layer paint. -/
def opacity (ignore : Bool) (value : Rat) : Rat × Bool :=
  if ignore then (1, false) else (value, decide (value < 1))

theorem opacity_ignored (v : Rat) : opacity true v = (1, false) := rfl

theorem opaque_no_layer : opacity false 1 = (1, false) := by decide +kernel

/-- Filter payloads: valid ones are applied, invalid ones suppress the subtree. -/
inductive FilterPayload where
  | valid
  | invalid
  | none

def applyFilter (mayContain ignore : Bool) (p : FilterPayload) : Bool × Bool :=
  if mayContain && !ignore then
    match p with
    | .valid => (true, false)
    | .invalid => (false, true)
    | .none => (false, false)
  else (false, false)

theorem invalid_filter_suppresses : applyFilter true false .invalid = (false, true) := rfl

theorem ignored_filter (m : Bool) (p : FilterPayload) : applyFilter m true p = (false, false) := by
  cases m <;> rfl

/-- Stroke width is only kept for nodes with their own paint payload. -/
def strokeWidth (own : Bool) (stroke : Option Rat) : Rat := if own then stroke.getD 0 else 0

theorem stroke_width_without_payload (s : Option Rat) : strokeWidth false s = 0 := rfl

/-- `GetCachedFillPaint`: solid fills are memoised by key. -/
def cachedFill (cache : List (Nat × Nat)) (key : Option Nat) (create : Nat → Nat) (fallback : Nat) : Nat × List (Nat × Nat) :=
  match key with
  | some k =>
    match cache.lookup k with
    | some p => (p, cache)
    | none => (create k, (k, create k) :: cache)
  | none => (fallback, cache)

theorem cached_fill_reused (c : List (Nat × Nat)) (k : Nat) (f : Nat → Nat) (b : Nat) :
    (cachedFill (cachedFill c (some k) f b).2 (some k) f b).1 = (cachedFill c (some k) f b).1 := by
  unfold cachedFill
  cases h : c.lookup k <;> simp [h]

/-- `GetFillPayload` / `GetStrokePayload`: a node's local paint wins. -/
def payload (local_ : Option Nat) (resolved : Nat) : Nat := local_.getD resolved

theorem fill_payload_local (l r : Nat) : payload (some l) r = l := rfl

theorem stroke_payload_resolved (r : Nat) : payload none r = r := rfl

/-- `HasOwnPaintPayload`. -/
def ownPaint (localVisuals hitPath fillHit strokeHit : Bool) : Bool := localVisuals || hitPath || fillHit || strokeHit

theorem own_paint_none : ownPaint false false false false = false := rfl

/-- `RequiresResolvedFillPayload`: text resolves fill only with a hit-test path. -/
def requiresFill (isText hitPath : Bool) : Bool := !isText || hitPath

theorem text_without_path_no_fill : requiresFill true false = false := rfl

/-- `ResolveClipPath` / `ResolveMaskPayload`: blank or unknown resource keys resolve nothing. -/
def resolveResource (ignore : Bool) (key : Option String) (lookup : String → Option Nat) : Option Nat :=
  if ignore then none else match key with
    | some k => if k.isEmpty then none else lookup k
    | none => none

theorem clip_ignored (k : Option String) (l : String → Option Nat) : resolveResource true k l = none := rfl

theorem mask_blank_key (l : String → Option Nat) : resolveResource false (some "") l = none := rfl

/-- `ResolveFilterPayload`: untracked filters are used for blank or unknown keys. -/
def resolveFilter (key : Option String) (lookup : String → Option Nat) (untracked : Option Nat) : Option Nat :=
  match key with
  | some k => if k.isEmpty then untracked else (lookup k).or untracked
  | none => untracked

theorem filter_unknown_key (k : String) (u : Option Nat) (h : k.isEmpty = false) :
    resolveFilter (some k) (fun _ => none) u = u := by simp [resolveFilter, h]

/-- `ResolveUntrackedFilterPayload`. -/
def untracked (declared hasPaint valid : Bool) : FilterPayload :=
  if !declared then .none else if hasPaint then .valid else if valid then .none else .invalid

theorem untracked_undeclared (p v : Bool) : untracked false p v = .none := rfl

theorem untracked_broken : untracked true false false = .invalid := rfl

/-- `CollectResourceDependents`: the dependents of every reachable reverse dependency. -/
def collect (deps : Nat → List String) (reverse : Nat → List Nat) : Nat → List Nat → List Nat → List String
  | 0, _, _ => []
  | _ + 1, [], _ => []
  | n + 1, r :: rs, visited =>
    if r ∈ visited then collect deps reverse n rs visited
    else deps r ++ collect deps reverse n (reverse r ++ rs) (r :: visited)

theorem collect_start (deps : Nat → List String) (rev : Nat → List Nat) (n r : Nat) (x : String) (h : x ∈ deps r) :
    x ∈ collect deps rev (n + 1) [r] [] := by
  simp [collect, h]

theorem collect_cycle : collect (fun r => [toString r]) (fun r => [1 - r]) 10 [0] [] = ["0", "1"] := by decide

/-- `Traverse`: pre-order, the mask after the children. -/
inductive SNode where
  | mk (id : Nat) (children : List SNode) (mask : Option SNode)

def traverse : SNode → List Nat
  | .mk id cs m => id :: (cs.attach.flatMap fun ⟨c, _⟩ => traverse c) ++ (match m with | some n => traverse n | none => [])

theorem traverse_root_first (id : Nat) (cs : List SNode) (m : Option SNode) : (traverse (.mk id cs m)).head? = some id := by
  rw [traverse.eq_def]; simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneDocument"
  let f := "src/Svg.SceneGraph/SvgSceneDocument.Part02.cs"
  [ ⟨``subtree_assumes_declarations, .impl, s, f, "L17-L81", [], "Subtree resolution assumes declarations may exist."⟩,
    ⟨``root_uses_hint, .impl, s, f, "L17-L81", [], "Document roots use the analysed feature hints."⟩,
    ⟨``opacity_ignored, .impl, s, f, "L83-L200", ["property.opacity"], "Ignored opacity resolves to 1."⟩,
    ⟨``opaque_no_layer, .impl, s, f, "L83-L200", ["property.opacity"], "Opaque nodes need no opacity layer."⟩,
    ⟨``invalid_filter_suppresses, .impl, s, f, "L83-L200", ["property.filter"], "Invalid filters suppress the subtree."⟩,
    ⟨``ignored_filter, .impl, s, f, "L83-L200", ["property.filter"], "Ignored filters are not applied."⟩,
    ⟨``stroke_width_without_payload, .impl, s, f, "L83-L200", ["property.stroke-width"], "Nodes without paint payload have no stroke width."⟩,
    ⟨``cached_fill_reused, .impl, s, f, "L218-L243", ["property.fill"], "Solid fill paints are reused."⟩,
    ⟨``fill_payload_local, .impl, s, f, "L245-L253", ["property.fill"], "Local fills win over resolved fills."⟩,
    ⟨``stroke_payload_resolved, .impl, s, f, "L255-L268", ["property.stroke"], "Without a local stroke the resolved stroke is used."⟩,
    ⟨``own_paint_none, .impl, s, f, "L270-L276", [], "Nodes without visuals or hit tests have no own paint payload."⟩,
    ⟨``text_without_path_no_fill, .impl, s, f, "L278-L282", [], "Text without a hit-test path skips fill resolution."⟩,
    ⟨``clip_ignored, .impl, s, f, "L289-L299", ["property.clip-path"], "Ignored clip paths resolve nothing."⟩,
    ⟨``mask_blank_key, .impl, s, f, "L301-L311", ["property.mask"], "Blank mask keys resolve nothing."⟩,
    ⟨``filter_unknown_key, .impl, s, f, "L313-L323", ["property.filter"], "Unknown filter keys fall back to untracked filters."⟩,
    ⟨``untracked_undeclared, .impl, s, f, "L325-L357", ["property.filter"], "Elements without a filter declaration get none."⟩,
    ⟨``untracked_broken, .impl, s, f, "L325-L357", ["property.filter"], "Broken filters give an invalid payload."⟩,
    ⟨``collect_start, .impl, s, f, "L389-L414", [], "A resource's own dependents are collected."⟩,
    ⟨``collect_cycle, .impl, s, f, "L389-L414", [], "Cyclic reverse dependencies are visited once."⟩,
    ⟨``traverse_root_first, .impl, s, f, "L416-L436", [], "Traversal starts at the root."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentPayloads

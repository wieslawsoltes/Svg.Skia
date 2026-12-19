import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneDocument.cs — scene document indexes and lookups

  The constructor (argument checks, the first rebuild bumps the revision), the address, id and
  resource lookups (`TryGetNodes`, both `TryGetNode`, `TryGetNodeById`, `TryGetResourceById`,
  `TryGetResource`, `TryGetElementById`, `TryGetCompilationRoot`, `GetResourcesForAddress`),
  `MarkDirty` (bumps the revision only when nodes exist), `ApplyMutation`, `CreateNodeModel`,
  the mask re-entrancy guard (`TryEnterMaskResolution` / `ExitMaskResolution`),
  `TryResolveElement` (child-index address keys such as `0/2/1`),
  `GetCompilationRootsForMutation` (union of direct, on-demand and resource-dependent roots),
  `RebuildIndexesAndDependencies`, `EnsureIndexCapacity`, `ReindexNodes` (pre-order, first id
  wins) and `RebuildResourceGraph`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentIndexes

/-- Constructor: root and asset loader are required; the initial rebuild sets revision 1. -/
def create (hasRoot hasLoader : Bool) : Option Nat := if hasRoot && hasLoader then some 1 else none

theorem create_requires_root (l : Bool) : create false l = none := rfl

theorem create_initial_revision : create true true = some 1 := rfl

/-- Dictionary lookups used by every `TryGet*`. -/
def lookup {V : Type} (m : List (String × V)) (k : String) : Option V := (m.find? (·.1 == k)).map (·.2)

theorem lookup_missing {V : Type} (k : String) : lookup ([] : List (String × V)) k = none := rfl

theorem lookup_hit {V : Type} (k : String) (v : V) (rest : List (String × V)) : lookup ((k, v) :: rest) k = some v := by
  simp [lookup]

/-- `TryGetNodes`: missing addresses give the empty list. -/
def tryGetNodes (m : List (String × List Nat)) (k : String) : Bool × List Nat :=
  match lookup m k with
  | some ns => (true, ns)
  | none => (false, [])

theorem try_get_nodes_missing (k : String) : tryGetNodes [] k = (false, []) := rfl

/-- `TryGetNode(string)`: the first node registered for the address. -/
def tryGetNode (m : List (String × List Nat)) (k : String) : Option Nat := (lookup m k).bind List.head?

theorem try_get_node_first (k : String) (n : Nat) (ns : List Nat) (rest : List (String × List Nat)) :
    tryGetNode ((k, n :: ns) :: rest) k = some n := by simp [tryGetNode, lookup_hit]

theorem try_get_node_empty_list (k : String) (rest : List (String × List Nat)) : tryGetNode ((k, []) :: rest) k = none := by
  simp [tryGetNode, lookup_hit]

/-- `TryGetNode(SvgElement)`: elements without an address key are looked up under "". -/
def elementKey (address : Option String) : String := address.getD ""

theorem element_key_missing : elementKey none = "" := rfl

/-- `TryGetElementById`: needs a source document and a non-blank id. -/
def elementByIdOk (hasDocument blank found : Bool) : Bool := hasDocument && !blank && found

theorem element_by_id_blank (d f : Bool) : elementByIdOk d true f = false := by simp [elementByIdOk]

/-- `MarkDirty`: returns the number of nodes and bumps the revision only for known addresses. -/
def markDirty (nodes : Option Nat) (rev : Nat) : Nat × Nat :=
  match nodes with
  | some n => (n, rev + 1)
  | none => (0, rev)

theorem mark_dirty_unknown (r : Nat) : markDirty none r = (0, r) := rfl

theorem mark_dirty_bumps (n r : Nat) : (markDirty (some n) r).2 = r + 1 := rfl

/-- `ApplyMutation(element)` / `CreateNodeModel`: null arguments throw. -/
def requireArg {T : Type} (x : Option T) : Except String T :=
  match x with
  | some v => .ok v
  | none => .error "ArgumentNullException"

theorem apply_mutation_null {T : Type} : requireArg (none : Option T) = .error "ArgumentNullException" := rfl

theorem create_node_model_ok {T : Type} (v : T) : requireArg (some v) = .ok v := rfl

/-- Mask resolution guard: a key can be entered once until it is exited. -/
def enterMask (active : List String) (k : String) : Bool × List String :=
  if k.isEmpty || active.contains k then (false, active) else (true, k :: active)

def exitMask (active : List String) (k : String) : List String := active.filter (· != k)

theorem enter_mask_reentry (a : List String) (k : String) (h : (enterMask a k).1 = true) :
    (enterMask (enterMask a k).2 k).1 = false := by
  unfold enterMask at h ⊢
  by_cases hk : (k.isEmpty || a.contains k) = true
  · simp only [hk, ite_true] at h; simp at h
  · simp only [hk, Bool.false_eq_true, ite_false]
    simp

theorem exit_then_enter (a : List String) (k : String) (h : k.isEmpty = false) :
    (enterMask (exitMask a k) k).1 = true := by
  simp [enterMask, exitMask, h]

/-- `TryResolveElement` address parsing: `/`-separated child indexes, no empty segment. -/
def parseSegments : List Char → List Char → Option (List Nat)
  | [], cur => if cur.isEmpty then none else some [cur.foldl (fun n c => n * 10 + (c.toNat - 48)) 0]
  | c :: cs, cur =>
    if c = '/' then
      if cur.isEmpty || cs.isEmpty then none
      else (parseSegments cs []).map (cur.foldl (fun n c => n * 10 + (c.toNat - 48)) 0 :: ·)
    else if c.isDigit then parseSegments cs (cur ++ [c]) else none

def parseAddress (s : String) : Option (List Nat) := if s.isEmpty then none else parseSegments s.toList []

theorem parse_address_vectors : parseAddress "0/12/3" = some [0, 12, 3] ∧ parseAddress "0/" = none ∧
    parseAddress "a" = none ∧ parseAddress "" = none ∧ parseAddress "1//2" = none := by decide

/-- Walking the element tree by child indexes. -/
inductive Tree where
  | node (children : List Tree)

def walk : Tree → List Nat → Option Tree
  | t, [] => some t
  | .node cs, i :: is => match cs[i]? with
    | some c => walk c is
    | none => none

theorem walk_out_of_range (i : Nat) (is : List Nat) : walk (.node []) (i :: is) = none := rfl

theorem walk_first_child (c : Tree) (cs : List Tree) : walk (.node (c :: cs)) [0] = some c := rfl

/-- `GetResourcesForAddress`: missing addresses have no resources. -/
def resourcesFor (m : List (String × List Nat)) (k : String) : List Nat := (lookup m k).getD []

theorem resources_for_missing (k : String) : resourcesFor [] k = [] := rfl

/-- `GetCompilationRootsForMutation`: the union of direct, on-demand and resource dependents. -/
def rootsForMutation (blank : Bool) (direct onDemand dependents : List String) : List String :=
  if blank then [] else direct ++ onDemand ++ dependents

theorem roots_include_direct (d o r : List String) (x : String) (h : x ∈ d) : x ∈ rootsForMutation false d o r := by
  simp [rootsForMutation, h]

theorem roots_blank (d o r : List String) : rootsForMutation true d o r = [] := rfl

/-- `RebuildIndexesAndDependencies`: subtree registration needs a reference-free document whose
    addressable elements are all indexed; every rebuild bumps the revision. -/
def subtreeRegistration (references : Bool) (addressable indexed : Nat) : Bool :=
  !references && addressable > 0 && indexed ≥ addressable

theorem subtree_registration_references (a i : Nat) : subtreeRegistration true a i = false := rfl

def rebuildRevision (r : Nat) : Nat := r + 1

theorem rebuild_bumps (r : Nat) : r < rebuildRevision r := by simp [rebuildRevision]

/-- `EnsureIndexCapacity`: only positive counts reserve capacity. -/
def ensureCapacity (current requested : Nat) : Nat := if requested > 0 then max current requested else current

theorem ensure_capacity_zero (c : Nat) : ensureCapacity c 0 = c := rfl

theorem ensure_capacity_ge (c r : Nat) : r ≤ ensureCapacity c r ∨ r = 0 := by
  unfold ensureCapacity; split <;> omega

/-- `ReindexNodes`: ids are registered in pre-order and the first node with an id wins. -/
def registerIds (pairs : List (String × Nat)) : List (String × Nat) :=
  pairs.foldl (fun acc p => if acc.any (·.1 == p.1) then acc else acc ++ [p]) []

theorem register_ids_first_wins : lookup (registerIds [("a", 1), ("b", 2), ("a", 3)]) "a" = some 1 := by decide

/-- Pre-order with the mask node after the children (the stack pushes the mask first). -/
inductive SNode where
  | mk (id : Nat) (children : List SNode) (mask : Option SNode)

def preorder : SNode → List Nat
  | .mk id cs m => id :: (cs.attach.flatMap fun ⟨c, _⟩ => preorder c) ++ (match m with | some n => preorder n | none => [])

theorem preorder_mask_last : preorder (.mk 0 [.mk 1 [] none] (some (.mk 2 [] none))) = [0, 1, 2] := by
  simp [preorder]

/-- `RebuildResourceGraph`: documents without resource elements skip the rebuild. -/
def rebuildResources (mayContain : Bool) (graph : Nat) (rebuilt : Nat) : Nat := if mayContain then rebuilt else graph

theorem rebuild_resources_skipped (g r : Nat) : rebuildResources false g r = g := rfl

theorem lookup_first_wins {V : Type} (k : String) (v w : V) (rest : List (String × V)) :
    lookup ((k, v) :: (k, w) :: rest) k = some v := by simp [lookup]

theorem lookup_other_key {V : Type} (k k' : String) (v : V) (h : k ≠ k') : lookup [(k, v)] k' = none := by
  simp [lookup, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneDocument"
  let f := "src/Svg.SceneGraph/SvgSceneDocument.cs"
  [ ⟨``create_requires_root, .impl, s, f, "L44-L62", [], "A scene document needs a root."⟩,
    ⟨``create_initial_revision, .impl, s, f, "L44-L62", [], "The initial rebuild sets revision 1."⟩,
    ⟨``try_get_nodes_missing, .impl, s, f, "L87-L97", [], "Unknown addresses have no nodes."⟩,
    ⟨``try_get_node_first, .impl, s, f, "L99-L110", [], "The first node of an address is returned."⟩,
    ⟨``try_get_node_empty_list, .impl, s, f, "L99-L110", [], "Empty node lists give no node."⟩,
    ⟨``element_key_missing, .impl, s, f, "L112-L120", [], "Elements without an address use the empty key."⟩,
    ⟨``lookup_hit, .impl, s, f, "L122-L131", ["attribute.id"], "Registered ids resolve to their node."⟩,
    ⟨``lookup_missing, .impl, s, f, "L133-L142", ["attribute.id"], "Unknown resource ids do not resolve."⟩,
    ⟨``lookup_first_wins, .impl, s, f, "L144-L153", [], "Resource keys resolve to their entry."⟩,
    ⟨``element_by_id_blank, .impl, s, f, "L160-L170", ["attribute.id"], "Blank ids do not resolve."⟩,
    ⟨``mark_dirty_unknown, .impl, s, f, "L172-L193", [], "Unknown addresses leave the revision unchanged."⟩,
    ⟨``mark_dirty_bumps, .impl, s, f, "L172-L193", [], "Marking nodes dirty bumps the revision."⟩,
    ⟨``apply_mutation_null, .impl, s, f, "L195-L203", [], "Mutating a null element throws."⟩,
    ⟨``create_node_model_ok, .impl, s, f, "L246-L255", [], "Node models need a node."⟩,
    ⟨``lookup_other_key, .impl, s, f, "L257-L266", [], "Unknown compilation root keys do not resolve."⟩,
    ⟨``enter_mask_reentry, .impl, s, f, "L268-L276", ["element.mask"], "A mask cannot be entered twice."⟩,
    ⟨``exit_then_enter, .impl, s, f, "L278-L284", ["element.mask"], "Exiting a mask allows entering it again."⟩,
    ⟨``parse_address_vectors, .impl, s, f, "L286-L338", [], "Address keys are slash-separated child indexes."⟩,
    ⟨``walk_out_of_range, .impl, s, f, "L286-L338", [], "Out-of-range child indexes do not resolve."⟩,
    ⟨``walk_first_child, .impl, s, f, "L286-L338", [], "Index 0 selects the first child."⟩,
    ⟨``resources_for_missing, .impl, s, f, "L340-L345", [], "Unknown addresses have no resources."⟩,
    ⟨``roots_include_direct, .impl, s, f, "L347-L399", [], "Direct compilation roots are always recompiled."⟩,
    ⟨``roots_blank, .impl, s, f, "L347-L399", [], "Blank addresses affect no compilation roots."⟩,
    ⟨``subtree_registration_references, .impl, s, f, "L406-L438", [], "References disable subtree registration."⟩,
    ⟨``rebuild_bumps, .impl, s, f, "L406-L438", [], "Rebuilding bumps the revision."⟩,
    ⟨``ensure_capacity_zero, .impl, s, f, "L452-L467", [], "Zero counts reserve nothing."⟩,
    ⟨``ensure_capacity_ge, .impl, s, f, "L452-L467", [], "Positive counts reserve at least that capacity."⟩,
    ⟨``register_ids_first_wins, .impl, s, f, "L469-L515", ["attribute.id"], "The first node with an id wins."⟩,
    ⟨``preorder_mask_last, .impl, s, f, "L469-L515", [], "Nodes are indexed in pre-order with masks after children."⟩,
    ⟨``rebuild_resources_skipped, .impl, s, f, "L517-L528", [], "Documents without resources skip the resource graph."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentIndexes

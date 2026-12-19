import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneDocument.Part01.cs — resource graph and dependency registration

  `RebuildResourceGraph` (every address inside a resource subtree belongs to all enclosing
  resources; dependencies and reverse dependencies are recorded symmetrically and only between
  known resources), the three `RegisterNodeDependencies` overloads, `AnalyzeDependencyRequirements`,
  `RegisterCompilationRootSubtreeAddressesFromNode`, `RegisterCompilationRootSubtreeAddresses` and
  `BuildCompilationRootLookup`. The recursive registrations keep a stack of active keys: a node is
  registered with every key on its ancestor-or-self path, outermost first.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentDependencies

/-- A scene (or element) tree: an optional key opened at the node, an optional address. -/
inductive N where
  | mk (key : Option String) (addr : Option String) (children : List N)

/-- Registrations `(address, key)` made with the active key stack. -/
def regs (active : List String) : N → List (String × String)
  | .mk k a cs =>
    let act := active ++ k.toList
    (match a with | some ad => act.map (ad, ·) | none => []) ++ cs.attach.flatMap fun ⟨c, _⟩ => regs act c

theorem regs_nested : regs [] (.mk (some "r") (some "0") [.mk (some "q") (some "0/0") [], .mk none (some "0/1") []]) =
    [("0", "r"), ("0/0", "r"), ("0/0", "q"), ("0/1", "r")] := by
  simp [regs]

theorem regs_outside_root : regs [] (.mk none (some "a") [.mk none (some "a/0") []]) = [] := by
  simp [regs]

theorem regs_own_key (k a : String) (cs : List N) : ((a, k) : String × String) ∈ regs [] (.mk (some k) (some a) cs) := by
  rw [regs.eq_def]; simp

/-- `RebuildResourceGraph`: resource dependency edges between known resources. -/
def edges (pending : List (Nat × List Nat)) (isResource : Nat → Bool) : List (Nat × Nat) :=
  pending.flatMap fun (r, ks) => (ks.filter isResource).map (r, ·)

def deps (es : List (Nat × Nat)) (a : Nat) : List Nat := (es.filter (·.1 == a)).map (·.2)

def reverseDeps (es : List (Nat × Nat)) (b : Nat) : List Nat := (es.filter (·.2 == b)).map (·.1)

theorem deps_symmetric (es : List (Nat × Nat)) (a b : Nat) : b ∈ deps es a ↔ a ∈ reverseDeps es b := by
  simp [deps, reverseDeps]

theorem edges_only_resources (p : List (Nat × List Nat)) (f : Nat → Bool) (e : Nat × Nat) (h : e ∈ edges p f) :
    f e.2 = true := by
  simp [edges] at h
  obtain ⟨r, ks, _, k, hk, rfl⟩ := h
  exact hk.2

theorem resource_subtree_addresses : regs [] (.mk (some "clip") (some "1") [.mk none (some "1/0") []]) =
    [("1", "clip"), ("1/0", "clip")] := by simp [regs]

/-- `RegisterNodeDependencies(cache, incl)`: node-subtree registration needs no references and a
    complete address index. -/
def useNodeSubtree (incl : Bool) (addressable indexed : Nat) : Bool := !incl && addressable > 0 && indexed ≥ addressable

theorem node_subtree_with_references (a i : Nat) : useNodeSubtree true a i = false := rfl

/-- `RegisterNodeDependencies` (private): without roots nothing happens; without references the
    document switches to on-demand subtree roots. -/
inductive Mode where
  | nothing
  | onDemand
  | fromNodes
  | fromElements
  deriving DecidableEq

def registerMode (roots : Nat) (incl nodeSubtree : Bool) : Mode :=
  if roots = 0 then .nothing else if !incl then .onDemand else if nodeSubtree then .fromNodes else .fromElements

theorem register_no_roots (i n : Bool) : registerMode 0 i n = .nothing := rfl

theorem register_on_demand (r : Nat) (n : Bool) (h : 0 < r) : registerMode r false n = .onDemand := by
  simp [registerMode]; omega

/-- `AnalyzeDependencyRequirements`: a known marker hint replaces scanning; the document itself is
    not addressable. -/
def markerFlag (known : Option Bool) (scanned : Bool) : Bool :=
  match known with
  | some v => v
  | none => scanned

theorem marker_flag_known (v s : Bool) : markerFlag (some v) s = v := rfl

def addressable (elements : Nat) : Nat := elements - 1

theorem addressable_document_only : addressable 1 = 0 := rfl

def analyze (hasDocument : Bool) (elements : Nat) : Nat := if hasDocument then addressable elements else 0

theorem analyze_no_document (n : Nat) : analyze false n = 0 := rfl

/-- `RegisterCompilationRootSubtreeAddressesFromNode` registers along the node tree. -/
theorem node_registration_inherits (k a b : String) :
    regs [] (.mk (some k) (some a) [.mk none (some b) []]) = [(a, k), (b, k)] := by simp [regs]

/-- `RegisterCompilationRootSubtreeAddresses`: nothing without a document or a lookup. -/
def elementRegistrations (hasDocument : Bool) (lookup : List (String × List String)) (t : N) : List (String × String) :=
  if !hasDocument || lookup.isEmpty then [] else regs [] t

theorem element_registrations_empty (t : N) : elementRegistrations true [] t = [] := rfl

/-- `BuildCompilationRootLookup`: leaf roots are registered directly, others go into the lookup. -/
inductive Target where
  | direct
  | lookup
  deriving DecidableEq

def lookupTarget (childCount : Nat) : Target := if childCount = 0 then .direct else .lookup

theorem leaf_root_direct : lookupTarget 0 = .direct := rfl

theorem parent_root_lookup (n : Nat) : lookupTarget (n + 1) = .lookup := rfl

/-- `RegisterNodeDependencies` (recursive): references go to the resource when it exists. -/
def referenceTarget (isResource : Bool) : Target := if isResource then .lookup else .direct

theorem reference_to_resource : referenceTarget true = .lookup := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneDocument"
  let f := "src/Svg.SceneGraph/SvgSceneDocument.Part01.cs"
  [ ⟨``resource_subtree_addresses, .impl, s, f, "L17-L143", [], "Addresses inside a resource belong to it."⟩,
    ⟨``deps_symmetric, .impl, s, f, "L17-L143", ["attribute.xlink:href"], "Resource dependencies and reverse dependencies agree."⟩,
    ⟨``edges_only_resources, .impl, s, f, "L17-L143", ["attribute.xlink:href"], "Only references to resources become dependencies."⟩,
    ⟨``node_subtree_with_references, .impl, s, f, "L150-L161", [], "References disable node-subtree registration."⟩,
    ⟨``register_no_roots, .impl, s, f, "L163-L200", [], "Without compilation roots nothing is registered."⟩,
    ⟨``register_on_demand, .impl, s, f, "L163-L200", [], "Reference-free documents resolve roots on demand."⟩,
    ⟨``marker_flag_known, .impl, s, f, "L202-L274", ["element.marker"], "A known marker hint replaces scanning."⟩,
    ⟨``addressable_document_only, .impl, s, f, "L202-L274", [], "The document itself is not addressable."⟩,
    ⟨``analyze_no_document, .impl, s, f, "L202-L274", [], "Without a document nothing is analysed."⟩,
    ⟨``node_registration_inherits, .impl, s, f, "L330-L364", [], "Descendants register with enclosing compilation roots."⟩,
    ⟨``regs_own_key, .impl, s, f, "L330-L364", [], "A compilation root registers its own address."⟩,
    ⟨``element_registrations_empty, .impl, s, f, "L366-L434", [], "An empty root lookup registers nothing."⟩,
    ⟨``regs_nested, .impl, s, f, "L366-L434", [], "Nested roots register outermost first."⟩,
    ⟨``leaf_root_direct, .impl, s, f, "L436-L502", [], "Leaf compilation roots register directly."⟩,
    ⟨``parent_root_lookup, .impl, s, f, "L436-L502", [], "Compilation roots with children go into the lookup."⟩,
    ⟨``regs_outside_root, .impl, s, f, "L504-L569", [], "Nodes outside compilation roots register nothing."⟩,
    ⟨``reference_to_resource, .impl, s, f, "L504-L569", ["attribute.xlink:href"], "References to resources become resource dependents."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentDependencies

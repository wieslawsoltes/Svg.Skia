import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `feImage` local fragment documents

  `TryCreateLocalFragmentDocument`, `SuppressOwningFilterReferences` (an element rendered by its own
  filter's `feImage` must not re-apply that filter), `GetAncestorFilter`, `HasDefinitionAncestor`,
  `ReferencesFilterId` (element and URI overloads), `TryGetReferenceFragment`,
  `PruneDocumentToReferencedElement`, `PruneElementChildren`, `FindNodeBoundsById`.
  Subtrees are modelled as their pre-order node lists where the traversal order does not matter.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextFeImageFragment

inductive Kind
  | filter | defs | visual | other
  deriving DecidableEq, Repr

/-- `GetAncestorFilter`: the nearest `filter` ancestor (`ancestors` is parent-first, `(kind, id)`). -/
def ancestorFilter (ancestors : List (Kind × String)) : Option String :=
  (ancestors.find? (·.1 == .filter)).map (·.2)

/-- `HasDefinitionAncestor`. -/
def hasDefsAncestor (ancestors : List (Kind × String)) : Bool := ancestors.any (·.1 == .defs)

theorem nearest_filter_wins (id : String) (rest : List (Kind × String)) (pre : List (Kind × String))
    (h : ∀ a ∈ pre, a.1 ≠ .filter) : ancestorFilter (pre ++ (.filter, id) :: rest) = some id := by
  induction pre with
  | nil => simp [ancestorFilter]
  | cons a as ih =>
    have ha : (a.1 == Kind.filter) = false := by simpa using h a List.mem_cons_self
    have := ih (fun x hx => h x (List.mem_cons_of_mem _ hx))
    simp only [ancestorFilter, List.cons_append, List.find?_cons, ha] at this ⊢
    exact this

theorem defs_ancestor_iff (anc : List (Kind × String)) : hasDefsAncestor anc = true ↔ ∃ a ∈ anc, a.1 = .defs := by
  simp [hasDefsAncestor]

/-! ## Reference fragments -/

def ws (c : Char) : Bool := c.isWhitespace

def trim (l : List Char) : List Char := ((l.dropWhile ws).reverse.dropWhile ws).reverse

def isQuote (c : Char) : Bool := c == '\'' || c == '"'

/-- Text after the last `#`, when non-blank. -/
def afterHash (t : List Char) : Option (List Char) :=
  if '#' ∉ t then none
  else
    let f := (t.reverse.takeWhile (· != '#')).reverse
    if f.all ws then none else some f

/-- `TryGetReferenceFragment`: strip `url(...)` and quotes, then take the text after the last `#`. -/
def fragment (s : List Char) : Option (List Char) :=
  let t := trim s
  afterHash (if (t.take 4).map Char.toLower == "url(".toList && t.getLast? == some ')' then
      ((trim ((t.drop 4).dropLast)).dropWhile isQuote).reverse.dropWhile isQuote |>.reverse
    else t)

theorem mem_take_while (p : Char → Bool) : ∀ (l : List Char) (x : Char), x ∈ l.takeWhile p → p x = true := by
  intro l
  induction l with
  | nil => simp
  | cons a as ih =>
    intro x hx
    simp only [List.takeWhile_cons] at hx
    split at hx
    · rcases List.mem_cons.mp hx with rfl | hx
      · assumption
      · exact ih x hx
    · simp at hx

theorem after_hash_no_hash (t f : List Char) (h : afterHash t = some f) : '#' ∉ f := by
  unfold afterHash at h
  split at h
  · simp at h
  · simp only at h
    split at h
    · simp at h
    · simp only [Option.some.injEq] at h
      subst h
      intro hm
      have := mem_take_while _ _ _ (List.mem_reverse.mp hm)
      simp at this

theorem fragment_has_no_hash (s f : List Char) (h : fragment s = some f) : '#' ∉ f :=
  after_hash_no_hash _ f h

theorem fragment_vectors :
    fragment "#f1".toList = some "f1".toList ∧ fragment "url('#f1')".toList = some "f1".toList ∧
    fragment "doc.svg#a#b".toList = some "b".toList ∧ fragment "#".toList = none ∧
    fragment "noref".toList = none := by
  decide

/-- `ReferencesFilterId(Uri, id)`: ordinal comparison of the fragment. -/
def uriReferences (s : List Char) (id : List Char) : Bool := fragment s == some id

/-- `ReferencesFilterId(element, id)`: the CSS list when there is one, else the legacy reference. -/
def elementReferences (css : Option (List (Option (List Char)))) (legacy : Option (List Char)) (id : List Char) : Bool :=
  match css with
  | some steps => steps.any fun s => match s with | some u => uriReferences u id | none => false
  | none => match legacy with
    | some u => uriReferences u id
    | none => false

theorem element_references_css_authoritative (steps : List (Option (List Char))) (legacy id : List Char)
    (h : ∀ s ∈ steps, s = none) : elementReferences (some steps) (some legacy) id = false := by
  simp only [elementReferences, List.any_eq_false]
  intro s hs; simp [h s hs]

theorem uri_references_vector : uriReferences "url(#owner)".toList "owner".toList = true ∧
    uriReferences "#Owner".toList "owner".toList = false := by decide

/-! ## Suppression, pruning, lookup -/

/-- A node of the referenced subtree: whether it is visual and which filter ids it references. -/
structure N where
  visual : Bool
  refs : List String
  deriving DecidableEq, Repr

/-- `SuppressOwningFilterReferences` over the subtree's nodes: `(nodes, suppressed?)`. -/
def suppress (owner : Option String) (nodes : List N) : List N × Bool :=
  match owner with
  | none => (nodes, false)
  | some id =>
    if id.isEmpty then (nodes, false)
    else (nodes.map fun n => if n.visual && n.refs.contains id then { n with refs := [] } else n,
      nodes.any fun n => n.visual && n.refs.contains id)

theorem suppression_complete (id : String) (nodes : List N) (h : id.isEmpty = false) :
    (∀ n ∈ (suppress (some id) nodes).1, ¬(n.visual = true ∧ id ∈ n.refs)) ∧
    ((suppress (some id) nodes).2 = true ↔ ∃ n ∈ nodes, n.visual = true ∧ id ∈ n.refs) := by
  simp only [suppress, h, Bool.false_eq_true, ite_false]
  constructor
  · intro n hn
    simp only [List.mem_map] at hn
    obtain ⟨m, -, rfl⟩ := hn
    split <;> simp_all
  · simp

theorem no_owner_no_suppression (nodes : List N) : suppress none nodes = (nodes, false) := rfl

/-- One level of `PruneElementChildren`: keep path children and, under the document root, `defs`. -/
def pruneLevel {E : Type} (atRoot : Bool) (onPath isDefs : E → Bool) (children : List E) : List E :=
  children.filter fun c => (atRoot && isDefs c) || onPath c

theorem prune_level_spec {E : Type} (r : Bool) (p d : E → Bool) (cs : List E) (c : E) :
    c ∈ pruneLevel r p d cs ↔ c ∈ cs ∧ ((r = true ∧ d c = true) ∨ p c = true) := by
  simp [pruneLevel]

/-- `PruneDocumentToReferencedElement`: the path is the element and its ancestors; the element itself
    is never pruned. -/
def ancestorPath {E : Type} (element : E) (ancestors : List E) : List E := element :: ancestors

theorem referenced_never_pruned {E : Type} [DecidableEq E] (e : E) (anc : List E) (r : Bool) (d : E → Bool)
    (cs : List E) (h : e ∈ cs) : e ∈ pruneLevel r (fun x => decide (x ∈ ancestorPath e anc)) d cs := by
  rw [prune_level_spec]; simp [ancestorPath, h]

/-- Scene nodes for `FindNodeBoundsById`. -/
inductive SNode
  | mk (id : String) (bounds : Nat) (children : List SNode)

mutual
def findBounds (id : String) : SNode → Option Nat
  | .mk i b cs => if i = id then some b else findList id cs
def findList (id : String) : List SNode → Option Nat
  | [] => none
  | c :: cs => match findBounds id c with
    | some b => some b
    | none => findList id cs
end

/-- `FindNodeBoundsById` (blank ids never match). -/
def findById (id : String) (root : SNode) : Option Nat := if id.isEmpty then none else findBounds id root

theorem find_by_id_rules (id : String) (b : Nat) (cs : List SNode) (h : id.isEmpty = false) :
    findById "" (.mk "" b cs) = none ∧ findById id (.mk id b cs) = some b := by
  simp [findById, findBounds, h]

theorem find_first_child_wins (id i : String) (b b1 : Nat) (c : SNode) (cs : List SNode) (h : i ≠ id)
    (hc : findBounds id c = some b1) : findBounds id (.mk i b (c :: cs)) = some b1 := by
  simp [findBounds, h, findList, hc]

/-- `TryCreateLocalFragmentDocument` outputs: `(translateToPrimitiveRegion, measures a wrapper use)`. -/
def fragmentDocOutputs (suppressed hasDefs : Bool) : Bool × Bool := (hasDefs || !suppressed, suppressed || hasDefs)

theorem fragment_doc_outputs (s d : Bool) :
    ((fragmentDocOutputs s d).1 = false ↔ s = true ∧ d = false) ∧ ((fragmentDocOutputs s d).2 = false ↔ s = false ∧ d = false) := by
  cases s <;> cases d <;> decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``nearest_filter_wins, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L110-L121", ["filters.FilterElement"], "GetAncestorFilter returns the nearest filter ancestor."⟩,
    ⟨``defs_ancestor_iff, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L213-L224", [], "HasDefinitionAncestor holds iff some ancestor is a defs element."⟩,
    ⟨``fragment_has_no_hash, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L156-L174", [], "A reference fragment is the text after the last #."⟩,
    ⟨``fragment_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L156-L174", ["attribute.xlink:href"], "url() wrappers and quotes are stripped before taking the fragment."⟩,
    ⟨``uri_references_vector, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L144-L154", [], "URI fragments are compared ordinally with the filter id."⟩,
    ⟨``element_references_css_authoritative, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L123-L142", ["property.filter"],
      "An element with a CSS filter list without url() steps references no filter id."⟩,
    ⟨``suppression_complete, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L66-L96", ["filters.feImageElement"],
      "Every visual node referencing the owning filter is suppressed, and the flag reports whether any was."⟩,
    ⟨``no_owner_no_suppression, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L66-L96", [], "Without an owning filter nothing is suppressed."⟩,
    ⟨``prune_level_spec, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L187-L211", [], "Pruning keeps only path children and root-level defs."⟩,
    ⟨``referenced_never_pruned, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L176-L185", [], "The referenced element is never pruned."⟩,
    ⟨``find_by_id_rules, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L226-L249", [], "Blank ids never match; a matching root returns its bounds."⟩,
    ⟨``find_first_child_wins, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L226-L249", [], "Children are searched in order and the first match wins."⟩,
    ⟨``fragment_doc_outputs, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs", "L16-L64", ["filters.feImageElement"],
      "The fragment is measured through a wrapper use and placed at the subregion origin per the suppression/defs flags."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextFeImageFragment

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneDocument.cs — quantified laws

  Node lookup by element and node re-indexing (ids keep the first node in traversal order,
  compilation roots the last).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentDepth

/-- `TryGetNode(SvgElement)`: a null element throws; otherwise look up its address key, using the
    empty key when the element has none. -/
def tryGetNodeByElement {E N : Type} (addressKey : E → Option String) (lookup : String → Option N)
    (element : Option E) : Except String (Option N) :=
  match element with
  | none => .error "element"
  | some e => .ok (lookup ((addressKey e).getD ""))

theorem try_get_node_by_element_cases {E N : Type} (addressKey : E → Option String)
    (lookup : String → Option N) (element : Option E) :
    (element = none → ∃ msg, tryGetNodeByElement addressKey lookup element = .error msg) ∧
    (∀ e k, element = some e → addressKey e = some k → tryGetNodeByElement addressKey lookup element = .ok (lookup k)) ∧
    (∀ e, element = some e → addressKey e = none → tryGetNodeByElement addressKey lookup element = .ok (lookup "")) := by
  refine ⟨?_, ?_, ?_⟩
  · rintro rfl; exact ⟨_, rfl⟩
  · rintro e k rfl hk; simp [tryGetNodeByElement, hk]
  · rintro e rfl hk; simp [tryGetNodeByElement, hk]

/-- What `ReindexNodes` reads from a node: id and boundary root key (both already non-blank or
    absent). -/
structure NodeInfo where
  id : Option String
  rootKey : Option String

/-- `_nodesById`: add only when the id is not yet present (`ContainsKey`; first occurrence wins). -/
def addById (m : String → Option NodeInfo) (n : NodeInfo) : String → Option NodeInfo :=
  match n.id with
  | some k => fun q => if q = k then (match m k with | some x => some x | none => some n) else m q
  | none => m

/-- `_compilationRootsByKey[key] = node` (overwrite: last occurrence wins). -/
def setRoot (m : String → Option NodeInfo) (n : NodeInfo) : String → Option NodeInfo :=
  match n.rootKey with
  | some k => fun q => if q = k then some n else m q
  | none => m

/-- Re-indexing folds both maps over the traversal order. -/
def reindex (order : List NodeInfo) : (String → Option NodeInfo) × (String → Option NodeInfo) :=
  (order.foldl addById (fun _ => none), order.foldl setRoot (fun _ => none))

theorem fold_add_by_id (m : String → Option NodeInfo) (ns : List NodeInfo) (k : String) :
    ns.foldl addById m k = match m k with
      | some n => some n
      | none => ns.find? (·.id = some k) := by
  induction ns generalizing m with
  | nil => cases h : m k <;> simp [h]
  | cons n ns ih =>
    simp only [List.foldl_cons, ih, List.find?_cons]
    unfold addById
    cases hi : n.id with
    | none => cases h : m k <;> simp [h]
    | some k' =>
      by_cases hk : k = k'
      · subst hk; cases h : m k <;> simp [h]
      · simp [hk, Ne.symm hk]

theorem fold_set_root (m : String → Option NodeInfo) (ns : List NodeInfo) (k : String) :
    ns.foldl setRoot m k = match ns.reverse.find? (·.rootKey = some k) with
      | some n => some n
      | none => m k := by
  induction ns generalizing m with
  | nil => simp
  | cons n ns ih =>
    simp only [List.foldl_cons, ih, List.reverse_cons, List.find?_append]
    cases ns.reverse.find? (·.rootKey = some k) with
    | some x => simp
    | none =>
      unfold setRoot
      cases hr : n.rootKey with
      | none => simp [hr]
      | some k' => by_cases hk : k = k' <;> simp [hr, hk, eq_comm]

/-- After re-indexing, an id maps to the first node carrying it in traversal order, while a
    compilation-root key maps to the last boundary node with that key. -/
theorem reindex_first_id_last_root (order : List NodeInfo) (k : String) :
    ((reindex order).1 k = order.find? (·.id = some k)) ∧
    ((reindex order).2 k = order.reverse.find? (·.rootKey = some k)) := by
  constructor
  · simp only [reindex]; rw [fold_add_by_id]
  · simp only [reindex]; rw [fold_set_root]
    cases order.reverse.find? (·.rootKey = some k) <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneDocument"
  let f := "src/Svg.SceneGraph/SvgSceneDocument.cs"
  [ ⟨``try_get_node_by_element_cases, .impl, s, f, "L112-L120", [], "Node lookup by element rejects null and uses the address key (or the empty key)."⟩,
    ⟨``reindex_first_id_last_root, .impl, s, f, "L469-L515", [], "Re-indexing keeps the first node per id and the last node per compilation-root key."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentDepth

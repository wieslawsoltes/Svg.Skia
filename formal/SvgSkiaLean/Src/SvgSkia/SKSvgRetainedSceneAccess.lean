import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.SceneGraph.cs — retained scene access

  Every retained-scene entry point first ensures a compiled scene. With a scene it delegates to
  the scene document; without one it returns a fixed default (`false` with no node, no resource,
  an unapplied mutation, or no picture). Element overloads use the element's address key, or the
  empty key when the element has none. A selection picture renders exactly the selected elements
  that have nodes, in selection order. A rebuild keeps a compiled scene only when it was compiled
  from the current document; otherwise the retained scene is invalidated.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgRetainedSceneAccess

/-- The common shape: delegate with a scene, a default without one. -/
def withScene {σ β : Type} (scene : Option σ) (query : σ → β) (default : β) : β :=
  match scene with
  | some s => query s
  | none => default

theorem with_scene_some {σ β : Type} (s : σ) (q : σ → β) (d : β) : withScene (some s) q d = q s := rfl

theorem with_scene_none {σ β : Type} (q : σ → β) (d : β) : withScene none q d = d := rfl

/-- `TryGetRetainedSceneNode(addressKey)` and the other lookups: `(found, value)`. -/
def lookup {σ α : Type} (scene : Option σ) (find : σ → Bool × Option α) : Bool × Option α :=
  withScene scene find (false, none)

theorem lookup_without_scene {σ α : Type} (f : σ → Bool × Option α) : lookup none f = (false, none) := rfl

/-- A successful lookup always comes from the compiled scene. -/
theorem lookup_found_from_scene {σ α : Type} (scene : Option σ) (f : σ → Bool × Option α) (r : Option α)
    (h : lookup scene f = (true, r)) : ∃ s, scene = some s ∧ f s = (true, r) := by
  cases scene with
  | none => simp [lookup, withScene] at h
  | some s => exact ⟨s, rfl, h⟩

theorem node_lookup_delegates {σ α : Type} (s : σ) (f : σ → Bool × Option α) : lookup (some s) f = f s := rfl

theorem nodes_lookup_without_scene {σ α : Type} (f : σ → Bool × Option α) : lookup none f = (false, none) := rfl

theorem node_by_id_found_from_scene {σ α : Type} (scene : Option σ) (f : σ → Bool × Option α) (r : Option α)
    (h : lookup scene f = (true, r)) : ∃ s, scene = some s ∧ f s = (true, r) :=
  lookup_found_from_scene scene f r h

theorem resource_found_from_scene {σ α : Type} (scene : Option σ) (f : σ → Bool × Option α) (r : Option α)
    (h : lookup scene f = (true, r)) : ∃ s, scene = some s ∧ f s = (true, r) :=
  lookup_found_from_scene scene f r h

theorem resource_by_id_found_from_scene {σ α : Type} (scene : Option σ) (f : σ → Bool × Option α) (r : Option α)
    (h : lookup scene f = (true, r)) : ∃ s, scene = some s ∧ f s = (true, r) :=
  lookup_found_from_scene scene f r h

/-- Element overloads look up the element's address key, or the empty key. -/
def elementKey (key : Option String) : String := key.getD ""

theorem element_key_some (k : String) : elementKey (some k) = k := rfl

theorem element_key_none : elementKey none = "" := rfl

theorem element_nodes_key (key : Option String) (h : key = none) : elementKey key = "" := by
  subst h; rfl

/-- `ApplyRetainedSceneMutation`: `(applied, changed nodes, changed resources)`. -/
def mutate {σ : Type} (scene : Option σ) (apply : σ → Bool × Nat × Nat) : Bool × Nat × Nat :=
  withScene scene apply (false, 0, 0)

theorem mutation_applied_needs_scene {σ : Type} (scene : Option σ) (a : σ → Bool × Nat × Nat) (n m : Nat)
    (h : mutate scene a = (true, n, m)) : ∃ s, scene = some s ∧ a s = (true, n, m) := by
  cases scene with
  | none => simp [mutate, withScene] at h
  | some s => exact ⟨s, rfl, h⟩

theorem mutation_by_key_without_scene {σ : Type} (a : σ → Bool × Nat × Nat) : mutate none a = (false, 0, 0) := rfl

theorem mutation_by_id_delegates {σ : Type} (s : σ) (a : σ → Bool × Nat × Nat) : mutate (some s) a = a s := rfl

/-- Picture creation: a picture exists exactly when the scene and its model exist. -/
def picture {σ μ : Type} (scene : Option σ) (model : σ → Option μ) : Option μ := withScene scene model none

theorem picture_some_iff {σ μ : Type} (scene : Option σ) (m : σ → Option μ) (p : μ) :
    picture scene m = some p ↔ ∃ s, scene = some s ∧ m s = some p := by
  cases scene <;> simp [picture, withScene]

theorem node_picture_needs_model {σ μ : Type} (scene : Option σ) (m : σ → Option μ) (h : ∀ s, m s = none) :
    picture scene m = none := by
  cases scene <;> simp [picture, withScene, h]

/-- `CreateRetainedSceneModel(element)`: a node lookup, then the node model. -/
def elementModel {ν μ : Type} (node : Option ν) (model : ν → Option μ) : Option μ := node.bind model

theorem element_model_needs_node {ν μ : Type} (m : ν → Option μ) : elementModel none m = none := rfl

theorem element_picture_from_node {ν μ : Type} (node : Option ν) (m : ν → Option μ) (p : μ)
    (h : elementModel node m = some p) : ∃ n, node = some n ∧ m n = some p := by
  cases node with
  | none => simp [elementModel] at h
  | some n => exact ⟨n, rfl, h⟩

/-- `CreateRetainedSceneSelectionPicture`: the selected elements that have nodes, in order. -/
def selectionNodes {ε ν : Type} (nodeOf : ε → Option ν) (elements : List ε) : List ν := elements.filterMap nodeOf

theorem selection_nodes_length {ε ν : Type} (f : ε → Option ν) (es : List ε) :
    (selectionNodes f es).length ≤ es.length := List.length_filterMap_le _ _

theorem selection_nodes_mem {ε ν : Type} (f : ε → Option ν) (es : List ε) (n : ν) :
    n ∈ selectionNodes f es ↔ ∃ e ∈ es, f e = some n := by
  simp [selectionNodes]

/-- `TryRebuildRetainedSceneGraphForCurrentDocument`: keep a scene compiled from the current document. -/
def rebuild {σ : Type} (compiled : Option σ) (fromCurrent : σ → Bool) : Option σ :=
  match compiled with
  | some s => if fromCurrent s then some s else none
  | none => none

theorem rebuild_some_iff {σ : Type} (c : Option σ) (f : σ → Bool) (s : σ) :
    rebuild c f = some s ↔ c = some s ∧ f s = true := by
  cases c with
  | none => simp [rebuild]
  | some x =>
    simp only [rebuild]
    split <;> rename_i h
    · simp only [Option.some.injEq]
      constructor
      · rintro rfl; exact ⟨rfl, h⟩
      · rintro ⟨rfl, _⟩; rfl
    · simp only [reduceCtorEq, false_iff, not_and, Option.some.injEq]
      rintro rfl; simpa using h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvgSceneGraph"
  let f := "src/Svg.Skia/SKSvg.SceneGraph.cs"
  [ ⟨``lookup_found_from_scene, .impl, s, f, "L89-L99", [], "Found nodes come from the compiled scene."⟩,
    ⟨``element_key_none, .impl, s, f, "L101-L109", [], "Elements without an address key look up the empty key."⟩,
    ⟨``nodes_lookup_without_scene, .impl, s, f, "L111-L120", [], "Without a scene no nodes are found."⟩,
    ⟨``element_nodes_key, .impl, s, f, "L122-L130", [], "Element node lookups fall back to the empty key."⟩,
    ⟨``node_by_id_found_from_scene, .impl, s, f, "L132-L141", [], "Nodes found by id come from the scene."⟩,
    ⟨``resource_found_from_scene, .impl, s, f, "L143-L152", [], "Found resources come from the scene."⟩,
    ⟨``resource_by_id_found_from_scene, .impl, s, f, "L154-L163", [], "Resources found by id come from the scene."⟩,
    ⟨``mutation_applied_needs_scene, .impl, s, f, "L165-L171", [], "Applied mutations come from the scene."⟩,
    ⟨``mutation_by_key_without_scene, .impl, s, f, "L173-L179", [], "Without a scene mutations are not applied."⟩,
    ⟨``mutation_by_id_delegates, .impl, s, f, "L181-L187", [], "Mutations by id delegate to the scene."⟩,
    ⟨``picture_some_iff, .impl, s, f, "L255-L264", [], "A node model exists exactly with a scene and a model."⟩,
    ⟨``node_picture_needs_model, .impl, s, f, "L266-L272", [], "No model means no picture."⟩,
    ⟨``selection_nodes_mem, .impl, s, f, "L275-L290", [], "Selections render exactly the selected elements with nodes."⟩,
    ⟨``selection_nodes_length, .memory, s, f, "L275-L290", [], "A selection has at most one node per element."⟩,
    ⟨``element_picture_from_node, .impl, s, f, "L292-L303", [], "Element models come from the element's node."⟩,
    ⟨``element_model_needs_node, .impl, s, f, "L305-L311", [], "Elements without a node have no picture."⟩,
    ⟨``rebuild_some_iff, .impl, s, f, "L378-L405", [], "Rebuilt scenes are kept exactly when compiled from the current document."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgRetainedSceneAccess

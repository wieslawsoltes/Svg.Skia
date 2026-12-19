import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneNode.cs — quantified laws

  Lazily allocated side state (resource keys, effect state, opacity state) and dirty-flag
  propagation over the subtree.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeDepth

/-- A lazily allocated two-field state record (`_resourceKeys`, `_effectState`, …): `a` is the
    field being set, `b` stands for the record's other fields. -/
structure Side (A B : Type) where
  a : Option A
  b : B

/-- The `null`-aware setter pattern: clearing never allocates; setting allocates on demand
    (`fresh` is the newly created record's other fields). -/
def setLazy {A B : Type} (fresh : B) (st : Option (Side A B)) (v : Option A) : Option (Side A B) :=
  match v with
  | none => st.map (fun s => { s with a := none })
  | some x => some { (st.getD ⟨none, fresh⟩) with a := some x }

def getLazy {A B : Type} (st : Option (Side A B)) : Option A := st.bind (·.a)

/-- Reading back after setting gives the value; clearing an unallocated record keeps it
    unallocated; the record's other fields are never disturbed. -/
theorem set_lazy_laws {A B : Type} (fresh : B) (st : Option (Side A B)) (v : Option A) :
    getLazy (setLazy fresh st v) = v ∧
    (st = none → v = none → setLazy fresh st v = none) ∧
    (∀ s, st = some s → ∃ s', setLazy fresh st v = some s' ∧ s'.b = s.b) := by
  refine ⟨?_, ?_, ?_⟩
  · cases v <;> cases st <;> simp [setLazy, getLazy]
  · rintro rfl rfl; rfl
  · rintro s rfl
    cases v <;> simp [setLazy]

/-- `MaskResourceKey.set` on `_resourceKeys`. -/
def setMaskResourceKey {K B : Type} (fresh : B) (st : Option (Side K B)) (v : Option K) := setLazy fresh st v

theorem mask_resource_key_set_get {K B : Type} (fresh : B) (st : Option (Side K B)) (v : Option K) :
    getLazy (setMaskResourceKey fresh st v) = v ∧
    (st = none → v = none → setMaskResourceKey fresh st v = none) :=
  ⟨(set_lazy_laws fresh st v).1, (set_lazy_laws fresh st v).2.1⟩

/-- `Clip.set` on `_effectState` (other fields: filter clip, global-layer flag, …). -/
def setClip {C B : Type} (fresh : B) (st : Option (Side C B)) (v : Option C) := setLazy fresh st v

theorem clip_set_get {C B : Type} (fresh : B) (st : Option (Side C B)) (v : Option C) :
    getLazy (setClip fresh st v) = v ∧
    (∀ s, st = some s → ∃ s', setClip fresh st v = some s' ∧ s'.b = s.b) :=
  ⟨(set_lazy_laws fresh st v).1, (set_lazy_laws fresh st v).2.2⟩

/-- `FilterClip.set` on `_effectState` (other fields: clip, global-layer flag, …). -/
def setFilterClip {C B : Type} (fresh : B) (st : Option (Side C B)) (v : Option C) := setLazy fresh st v

theorem filter_clip_set_get {C B : Type} (fresh : B) (st : Option (Side C B)) (v : Option C) :
    getLazy (setFilterClip fresh st v) = v ∧
    (st = none → v = none → setFilterClip fresh st v = none) ∧
    (∀ s, st = some s → ∃ s', setFilterClip fresh st v = some s' ∧ s'.b = s.b) :=
  set_lazy_laws fresh st v

/-- Opacity side state: the declared opacity and its resolved value (in thousandths). -/
structure OpacityState where
  opacity : Option Int
  value : Int

/-- `OpacityValue.get`: fully opaque without state. -/
def opacityValue (st : Option OpacityState) : Int := (st.map (·.value)).getD 1000

/-- `FilterUsesGlobalLayer.get`: false without effect state. -/
def filterUsesGlobalLayer (st : Option Bool) : Bool := st.getD false

theorem opacity_value_default (st : Option OpacityState) :
    (st = none → opacityValue st = 1000) ∧ (∀ s, st = some s → opacityValue st = s.value) := by
  constructor
  · rintro rfl; rfl
  · rintro s rfl; rfl

theorem filter_uses_global_layer_default (st : Option Bool) :
    filterUsesGlobalLayer st = true ↔ st = some true := by
  cases st with
  | none => simp [filterUsesGlobalLayer]
  | some b => cases b <;> simp [filterUsesGlobalLayer]

/-- `ClearOpacityStateIfDefault`. -/
def clearOpacityStateIfDefault (st : Option OpacityState) : Option OpacityState :=
  match st with
  | some ⟨none, 1000⟩ => none
  | s => s

/-- Dropping default opacity state is unobservable: the opacity value and the declared opacity
    read the same afterwards, and only the default record is dropped. -/
theorem clear_opacity_state_unobservable (st : Option OpacityState) :
    opacityValue (clearOpacityStateIfDefault st) = opacityValue st ∧
    ((clearOpacityStateIfDefault st).bind (·.opacity) = st.bind (·.opacity)) ∧
    (clearOpacityStateIfDefault st = none ↔ st = none ∨ st = some ⟨none, 1000⟩) := by
  unfold clearOpacityStateIfDefault
  split
  · simp [opacityValue]
  · rename_i h
    refine ⟨rfl, rfl, ?_⟩
    constructor
    · intro h0; exact Or.inl h0
    · rintro (h0 | h0)
      · exact h0
      · exact absurd h0 h

/-- Scene subtrees with dirty flags (the mask node is treated as one more child). -/
inductive DNode | mk (dirty : Bool) (children : List DNode)

mutual
def setDirty (v : Bool) : DNode → DNode
  | .mk _ ch => .mk v (setDirtyList v ch)
def setDirtyList (v : Bool) : List DNode → List DNode
  | [] => []
  | t :: ts => setDirty v t :: setDirtyList v ts
end

mutual
def allDirty (v : Bool) : DNode → Prop
  | .mk d ch => d = v ∧ allDirtyList v ch
def allDirtyList (v : Bool) : List DNode → Prop
  | [] => True
  | t :: ts => allDirty v t ∧ allDirtyList v ts
end

mutual
def size : DNode → Nat
  | .mk _ ch => 1 + sizeList ch
def sizeList : List DNode → Nat
  | [] => 0
  | t :: ts => size t + sizeList ts
end

mutual
theorem set_dirty_all : (v : Bool) → (t : DNode) → allDirty v (setDirty v t) ∧ size (setDirty v t) = size t
  | v, .mk d ch => by
    have := set_dirty_list_all v ch
    simp only [setDirty, allDirty, size, true_and]
    exact ⟨this.1, by rw [this.2]⟩
theorem set_dirty_list_all : (v : Bool) → (ts : List DNode) →
    allDirtyList v (setDirtyList v ts) ∧ sizeList (setDirtyList v ts) = sizeList ts
  | v, [] => ⟨trivial, rfl⟩
  | v, t :: ts => by
    have h1 := set_dirty_all v t
    have h2 := set_dirty_list_all v ts
    simp only [setDirtyList, allDirtyList, sizeList]
    exact ⟨⟨h1.1, h2.1⟩, by rw [h1.2, h2.2]⟩
end

/-- `MarkSubtreeDirty`. -/
def markSubtreeDirty (t : DNode) : DNode := setDirty true t

/-- `ClearDirty`. -/
def clearDirty (t : DNode) : DNode := setDirty false t

/-- Marking reaches every node of the subtree (children and mask) without changing its shape. -/
theorem mark_subtree_dirty_all (t : DNode) :
    allDirty true (markSubtreeDirty t) ∧ size (markSubtreeDirty t) = size t := set_dirty_all true t

/-- Clearing resets every node of the subtree without changing its shape. -/
theorem clear_dirty_all (t : DNode) :
    allDirty false (clearDirty t) ∧ size (clearDirty t) = size t := set_dirty_all false t

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneNode"
  let f := "src/Svg.SceneGraph/SvgSceneNode.cs"
  [ ⟨``mask_resource_key_set_get, .impl, s, f, "L157-L170", [], "Mask resource keys read back as set; clearing never allocates key storage."⟩,
    ⟨``clip_set_get, .impl, s, f, "L261-L274", [], "Clips read back as set without disturbing other effect state."⟩,
    ⟨``opacity_value_default, .impl, s, f, "L375-L375", [], "Opacity defaults to fully opaque without opacity state."⟩,
    ⟨``filter_clip_set_get, .impl, s, f, "L434-L447", [], "Filter clips read back as set, never allocate on clear and keep other effect state."⟩,
    ⟨``filter_uses_global_layer_default, .impl, s, f, "L452-L452", [], "Filters use a global layer only when effect state says so."⟩,
    ⟨``clear_opacity_state_unobservable, .impl, s, f, "L534-L540", [], "Dropping default opacity state does not change observed opacity."⟩,
    ⟨``mark_subtree_dirty_all, .impl, s, f, "L700-L710", [], "Marking a subtree dirty reaches every node."⟩,
    ⟨``clear_dirty_all, .impl, s, f, "L712-L722", [], "Clearing dirty flags reaches every node."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeDepth

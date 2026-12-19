import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.AnimationLayers.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgAnimationLayersDepth

/-- `TryInitializeAnimationLayerCaching` decision. -/
def initCaching (hasController rootTargets : Bool) (keyCount : Nat) (refreshOk : Bool) : Bool :=
  hasController && !rootTargets && decide (0 < keyCount) && refreshOk

theorem init_caching_spec (c r : Bool) (n : Nat) (ok : Bool) :
    initCaching c r n ok = true ↔ c = true ∧ r = false ∧ 0 < n ∧ ok = true := by
  cases c <;> cases r <;> cases ok <;> simp [initCaching]

structure LayerState (α β : Type) where
  entries : List α
  staticPicture : Option β
  dynamicPicture : Option β
  uses : Bool

/-- `DisableAnimationLayerCaching`: returns the cleared state and the pictures it disposes. -/
def disable {α β : Type} (s : LayerState α β) : LayerState α β × List α × List β :=
  (⟨[], none, none, false⟩, s.entries, s.staticPicture.toList ++ s.dynamicPicture.toList)

theorem disable_clears_and_idempotent {α β : Type} (s : LayerState α β) :
    (disable s).1.uses = false ∧ (disable s).1.entries = [] ∧
    (disable (disable s).1).2 = ([], []) ∧
    (disable s).2.1.length + (disable s).2.2.length =
      s.entries.length + s.staticPicture.toList.length + s.dynamicPicture.toList.length := by
  simp [disable, Nat.add_assoc]

/-- `TryRenderAnimationLayerFrame`: `(rendered, deferredDisposed)`. Every path that started
    deferring disposals releases them (success under the lock, failure in `finally`). -/
def renderFrame (uses refreshOk markOk : Bool) : Bool × Bool :=
  if !uses then (false, false) else (refreshOk && markOk, true)

theorem render_frame_spec (u r m : Bool) :
    ((renderFrame u r m).1 = true ↔ u = true ∧ r = true ∧ m = true) ∧
    (u = true → (renderFrame u r m).2 = true) := by
  cases u <;> cases r <;> cases m <;> decide

/-- Without a previous frame every layer entry is marked dirty. -/
def markEntries (previousMissing : Bool) (dirty : List Bool) : List Bool :=
  if previousMissing then dirty.map fun _ => true else dirty

theorem mark_entries_all (dirty : List Bool) : ∀ d ∈ markEntries true dirty, d = true := by
  simp [markEntries]

/-- `DrawAnimationLayer` routes. -/
inductive Route | skip | model | picture | culled | nothing deriving DecidableEq

def drawRoute (hasModel visible nonScalingStroke hasPicture pictureVisible : Bool) : Route :=
  if hasModel && !visible then .skip
  else if hasModel && nonScalingStroke then .model
  else if hasPicture then (if pictureVisible then .picture else .culled)
  else if hasModel then .model
  else .nothing

theorem draw_route_spec (m v n p pv : Bool) :
    (drawRoute m v n p pv = .picture → p = true ∧ pv = true ∧ (m = false ∨ (v = true ∧ n = false))) ∧
    (m = true → v = true → n = true → drawRoute m v n p pv = .model) := by
  cases m <;> cases v <;> cases n <;> cases p <;> cases pv <;> decide

/-- `TryRefreshAnimationLayerEntries`: topology change and entries released. -/
def topologyChanged (existing : Option (List String)) (next : List String) (boundsEq syncChanged : Bool) : Bool :=
  existing != some next || !boundsEq || syncChanged

def released (existing : Option (List String)) (next : List String) : List String :=
  (existing.getD []).filter (· ∉ next)

theorem topology_unchanged (next : List String) :
    topologyChanged (some next) next true false = false := by
  simp [topologyChanged]

theorem released_changes_topology (existing : Option (List String)) (next : List String) (b s : Bool)
    (h : released existing next ≠ []) : topologyChanged existing next b s = true := by
  simp only [topologyChanged, Bool.or_eq_true, bne_iff_ne, ne_eq]
  left; left
  intro he
  subst he
  apply h
  simp [released]

theorem released_not_kept (existing : Option (List String)) (next : List String) :
    ∀ k ∈ released existing next, k ∉ next := by
  intro k hk
  simp only [released, List.mem_filter, decide_eq_true_eq] at hk
  exact hk.2

/-- The static layer is re-recorded when the topology changed or it is missing. -/
def rebuildStatic (changed staticMissing : Bool) : Bool := changed || staticMissing

theorem rebuild_static_spec (c m : Bool) : rebuildStatic c m = false ↔ c = false ∧ m = false := by
  cases c <;> cases m <;> decide

/-- `TryMarkAnimationLayerEntriesDirty`. -/
def markDirty {α : Type} (blank : Bool) (impacted : α → Bool) (entries : List α) : Bool :=
  !blank && entries.any impacted

theorem mark_dirty_spec {α : Type} (blank : Bool) (impacted : α → Bool) (entries : List α) :
    markDirty blank impacted entries = true ↔ blank = false ∧ ∃ e ∈ entries, impacted e = true := by
  cases blank <;> simp [markDirty]

/-- Including inherited descendants only widens the impacted set. -/
theorem mark_dirty_inherited_monotone {α : Type} (direct inherited : α → Bool) (entries : List α) (b : Bool) :
    markDirty b direct entries = true → markDirty b (fun e => direct e || inherited e) entries = true := by
  simp only [markDirty, Bool.and_eq_true, Bool.not_eq_eq_eq_not, Bool.not_true, List.any_eq_true, Bool.or_eq_true]
  rintro ⟨hb, e, he, hd⟩
  exact ⟨hb, e, he, Or.inl hd⟩

/-- `ReplaceRegisteredPicture` on the registered model list. -/
def replaceRegistered {α : Type} [DecidableEq α] (reg : List α) (old : Option α) (new : Option α) (newPicture : Bool) : List α :=
  let r := match old with | some o => reg.filter (· ≠ o) | none => reg
  match new with
  | some n => if newPicture then r ++ [n] else r
  | none => r

theorem replace_registered_spec {α : Type} [DecidableEq α] (reg : List α) (o n : α) (hne : o ≠ n) :
    o ∉ replaceRegistered reg (some o) (some n) true ∧ n ∈ replaceRegistered reg (some o) (some n) true := by
  simp only [replaceRegistered, ↓reduceIte, List.mem_append, List.mem_filter, List.mem_singleton]
  refine ⟨?_, Or.inr trivial⟩
  rintro (⟨_, h⟩ | h)
  · simp at h
  · exact hne h

/-- `DisposeRegisteredPicture`: `(disposedNow, deferred)`. -/
def disposeRegistered {β : Type} (picture : Option β) (deferred : Option (List β)) : List β × Option (List β) :=
  match picture, deferred with
  | none, d => ([], d)
  | some p, none => ([p], none)
  | some p, some d => ([], some (d ++ [p]))

theorem dispose_registered_once {β : Type} (p : β) (d : Option (List β)) :
    let r := disposeRegistered (some p) d
    (r.1 = [p] ∧ r.2 = d) ∨ (r.1 = [] ∧ ∃ l, d = some l ∧ r.2 = some (l ++ [p])) := by
  cases d <;> simp [disposeRegistered]

/-- `DisposeDeferredPictures`: every deferred picture is disposed and the list emptied. -/
def disposeDeferred {β : Type} (disposed deferred : List β) : List β × List β := (disposed ++ deferred, [])

theorem dispose_deferred_spec {β : Type} (disposed deferred : List β) :
    (disposeDeferred disposed deferred).2 = [] ∧ ∀ p ∈ deferred, p ∈ (disposeDeferred disposed deferred).1 := by
  simp only [disposeDeferred, List.mem_append, true_and]
  intro p hp; exact Or.inr hp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.AnimationLayers"
  let f := "src/Svg.Skia/SKSvg.AnimationLayers.cs"
  [ ⟨``init_caching_spec, .impl, s, f, "L109-L158", [], "Layer caching starts only with a controller, non-root targets, keys and a successful refresh."⟩,
    ⟨``disable_clears_and_idempotent, .impl, s, f, "L160-L187", [], "Disabling clears all layer state, disposes each picture once and is idempotent."⟩,
    ⟨``render_frame_spec, .impl, s, f, "L189-L304", [], "A layer frame renders only when every step succeeds; deferred disposals are always released."⟩,
    ⟨``mark_entries_all, .impl, s, f, "L189-L304", [], "Without a previous frame every layer entry is dirty."⟩,
    ⟨``draw_route_spec, .impl, s, f, "L339-L365", [], "Layers with non-scaling strokes always draw from the model, never a cached picture."⟩,
    ⟨``topology_unchanged, .impl, s, f, "L367-L467", [], "Unchanged keys, bounds and roots keep the topology."⟩,
    ⟨``released_changes_topology, .impl, s, f, "L367-L467", [], "Releasing an entry always marks the topology changed."⟩,
    ⟨``released_not_kept, .impl, s, f, "L367-L467", [], "Released entries are never part of the next entry set."⟩,
    ⟨``rebuild_static_spec, .impl, s, f, "L367-L467", [], "The static layer is kept only when the topology is unchanged and it exists."⟩,
    ⟨``mark_dirty_spec, .impl, s, f, "L469-L511", [], "Marking succeeds exactly when a non-blank target impacts some entry."⟩,
    ⟨``mark_dirty_inherited_monotone, .impl, s, f, "L469-L511", [], "Inherited attributes only widen the impacted entries."⟩,
    ⟨``replace_registered_spec, .impl, s, f, "L513-L526", [], "Replacing unregisters the old model and registers the new one."⟩,
    ⟨``dispose_registered_once, .impl, s, f, "L528-L548", [], "A picture is disposed now or deferred, never both."⟩,
    ⟨``dispose_deferred_spec, .impl, s, f, "L550-L558", [], "Every deferred picture is disposed and the list is emptied."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgAnimationLayersDepth

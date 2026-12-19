import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SkiaModel.Caching.Part01.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelCachingPart01Depth

/-- `AddValues`: the words fed to the revision hash. -/
def encodeValues (values : Option (List Nat)) : List Nat :=
  match values with
  | none => [0]
  | some vs => vs.length :: vs

/-- The length prefix makes array encodings self-delimiting inside a longer hash input. -/
theorem encode_values_prefix_free (vs ws r1 r2 : List Nat)
    (h : encodeValues (some vs) ++ r1 = encodeValues (some ws) ++ r2) : vs = ws ∧ r1 = r2 := by
  simp only [encodeValues, List.cons_append, List.cons.injEq] at h
  obtain ⟨hl, h⟩ := h
  have hv : vs = ws := by
    have := congrArg (List.take vs.length) h
    rw [List.take_left, hl, List.take_left] at this
    exact this
  subst hv
  exact ⟨rfl, List.append_cancel_left h⟩

/-- `RentRevisionVisitedSet`: hand out the pooled set (or a new one) and empty the pool. -/
def rent {α : Type} (pool : Option (List α)) : List α × Option (List α) :=
  match pool with
  | none => ([], none)
  | some s => (s, none)

theorem rent_spec {α : Type} (pool : Option (List α)) :
    (rent pool).2 = none ∧ (pool = none ∨ pool = some [] → (rent pool).1 = []) := by
  cases pool with
  | none => simp [rent]
  | some s => simp only [rent, true_and]; rintro (h | h) <;> simp_all

/-- Re-entrancy guard shared by the clip, path-clip and path-effect revisions: a null resource
    hashes to 0; a resource already on the traversal stack aborts. -/
def guard {α : Type} [DecidableEq α] (visited : List α) (node : Option α) (body : List α → Option Nat) : Option Nat :=
  match node with
  | none => some 0
  | some n => if n ∈ visited then none else body (n :: visited)

/-- `TryGetClipPathRevision`: a clip that (transitively) clips itself has no revision. -/
theorem clip_self_cycle_fails {α : Type} [DecidableEq α] (visited : List α) (n : α) (b : List α → Option Nat) :
    guard visited (some n) (fun v => guard v (some n) b) = none := by
  by_cases h : n ∈ visited <;> simp [guard, h]

theorem clip_null_and_revisit {α : Type} [DecidableEq α] (visited : List α) (n : α) (b : List α → Option Nat) :
    guard visited none b = some 0 ∧ (n ∈ visited → guard visited (some n) b = none) := by
  refine ⟨rfl, fun h => by simp [guard, h]⟩

/-- `TryGetPathClipRevision`: the revision exists exactly when the nested clip has one. -/
def pathClipRevision (nested : Option Nat) (combine : Nat → Nat) : Option Nat := nested.map combine

theorem path_clip_revision_spec (nested : Option Nat) (combine : Nat → Nat) :
    (pathClipRevision nested combine).isSome = nested.isSome := by
  cases nested <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel.Caching.Part01"
  let f := "src/Svg.Skia/SkiaModel.Caching.Part01.cs"
  [ ⟨``encode_values_prefix_free, .impl, s, f, "L14-L27", [], "Length-prefixed arrays are self-delimiting in the revision hash input."⟩,
    ⟨``rent_spec, .impl, s, f, "L240-L250", [], "Renting empties the pool and hands out an empty set."⟩,
    ⟨``clip_self_cycle_fails, .impl, s, f, "L358-L412", [], "Self-referencing clip paths have no cacheable revision."⟩,
    ⟨``clip_null_and_revisit, .impl, s, f, "L358-L412", [], "Null clips hash to 0; revisited clips abort."⟩,
    ⟨``path_clip_revision_spec, .impl, s, f, "L414-L448", [], "A path clip has a revision exactly when its nested clip does."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelCachingPart01Depth

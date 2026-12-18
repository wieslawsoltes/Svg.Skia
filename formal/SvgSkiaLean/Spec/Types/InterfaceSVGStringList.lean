import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §4.5.10 `SVGStringList.initialize` (shared list-store model)

  `initialize(newItem)` clears the list and re-initialises it to hold `newItem` as its only
  member. List items are objects, not copies: an item already in another list is removed from
  that list first. A read-only list raises `NO_MODIFICATION_ALLOWED_ERR`. The same store model
  is reused by every `SVGxxxList.initialize` formalisation.
-/

namespace SvgSkiaLean.Spec.Types.InterfaceSVGStringList

/-- A store of DOM lists, each holding item identities. -/
abbrev Store (L : Type) := L → List Nat

inductive DomError | noModificationAllowed
  deriving DecidableEq, Repr

/-- State after `target.initialize(item)`. -/
def initStore {L : Type} [DecidableEq L] (s : Store L) (target : L) (item : Nat) : Store L :=
  fun l => if l = target then [item] else (s l).filter (· != item)

/-- `initialize` with its exception and return value. -/
def initializeOp {L : Type} [DecidableEq L] (s : Store L) (readOnly : L → Bool) (target : L)
    (item : Nat) : Except DomError (Store L × Nat) :=
  if readOnly target then .error .noModificationAllowed else .ok (initStore s target item, item)

theorem init_store_spec {L : Type} [DecidableEq L] (s : Store L) (target : L) (item : Nat) :
    initStore s target item target = [item] ∧
    (∀ x, x ∈ initStore s target item target ↔ x = item) ∧
    (∀ l, l ≠ target → item ∉ initStore s target item l) ∧
    (∀ l, l ≠ target → ∀ j, j ≠ item → (j ∈ initStore s target item l ↔ j ∈ s l)) := by
  refine ⟨by simp [initStore], by simp [initStore], fun l hl => ?_, fun l hl j hj => ?_⟩
  · simp [initStore, hl]
  · simp [initStore, hl, hj]

theorem initialize_result {L : Type} [DecidableEq L] (s : Store L) (ro : L → Bool) (target : L)
    (item : Nat) :
    (ro target = false → initializeOp s ro target item = .ok (initStore s target item, item)) ∧
    (ro target = true → initializeOp s ro target item = .error .noModificationAllowed) := by
  constructor <;> intro h <;> simp [initializeOp, h]

/-- `SVGStringList` instance: two string lists (e.g. `requiredFeatures`, `systemLanguage`). -/
theorem string_list_initialize (s : Store Bool) (val : Nat → String) (item : Nat) :
    ((initStore s true item true).map val = [val item]) ∧
    ((initStore s true item false).map val = ((s false).filter (· != item)).map val) := by
  simp [initStore]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Types"
  let a := "spec:types.html#InterfaceSVGStringList"
  [ ⟨``init_store_spec, .spec, s, a, "-", ["types.InterfaceSVGStringList#1"],
      "initialize leaves newItem as the only member, removing it from any previous list."⟩,
    ⟨``initialize_result, .spec, s, a, "-", ["types.InterfaceSVGStringList#1"],
      "initialize returns the inserted item, or NO_MODIFICATION_ALLOWED_ERR for read-only lists."⟩,
    ⟨``string_list_initialize, .spec, s, a, "-", ["types.InterfaceSVGStringList#1"],
      "For string lists the list's strings become exactly [newItem]."⟩ ]

end SvgSkiaLean.Spec.Types.InterfaceSVGStringList

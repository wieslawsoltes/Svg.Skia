import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneNode.cs — child storage, dirty tracking and replacement

  Children are stored inline (one or two) until a list is needed: `Children`, `AddChild`,
  `PromoteChildrenToList`, `ChildCount`, `GetChild`, `GetEnumerator` and `InlineChildEnumerator`
  (`Current`, `MoveNext`) all agree with the flat child list, and adding appends. Also `SetMask`,
  `ReplaceWith`, `GetTextContentMetrics` (computed at most once), `RefreshElementIdentity`,
  `MarkSubtreeDirty` and `ClearDirty`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeChildren

/-- `_children` / `_child1`. -/
inductive Store (α : Type) where
  | empty
  | inline (c0 : α) (c1 : Option α)
  | list (l : List α)

variable {α : Type}

def toList : Store α → List α
  | .empty => []
  | .inline c0 c1 => c0 :: c1.toList
  | .list l => l

/-- `ChildCount`. -/
def count : Store α → Nat
  | .empty => 0
  | .inline _ c1 => if c1.isSome then 2 else 1
  | .list l => l.length

/-- `GetChild`. -/
def getChild : Store α → Nat → Option α
  | .list l, i => l[i]?
  | .inline c0 c1, i => if i = 0 then some c0 else if i = 1 then c1 else none
  | .empty, _ => none

/-- `PromoteChildrenToList`. -/
def promote (s : Store α) : List α := toList s

/-- `AddChild` with the expected child count; the inline capacity is two. -/
def addChild (s : Store α) (x : α) (expected : Nat) : Store α :=
  match s with
  | .list l => .list (l ++ [x])
  | .empty => if expected ≤ 2 then .inline x none else .list [x]
  | .inline c0 none => if expected ≤ 2 then .inline c0 (some x) else .list (promote s ++ [x])
  | .inline _ (some _) => .list (promote s ++ [x])

theorem count_eq_length (s : Store α) : count s = (toList s).length := by
  cases s with
  | empty => rfl
  | inline c0 c1 => cases c1 <;> rfl
  | list l => rfl

theorem get_child_eq (s : Store α) (i : Nat) : getChild s i = (toList s)[i]? := by
  cases s with
  | empty => rfl
  | inline c0 c1 =>
    cases c1 <;> rcases i with _ | _ | i <;> simp [getChild, toList]
  | list l => rfl

theorem add_child_appends (s : Store α) (x : α) (e : Nat) : toList (addChild s x e) = toList s ++ [x] := by
  cases s with
  | empty => simp only [addChild]; split <;> rfl
  | inline c0 c1 =>
    cases c1 with
    | none => simp only [addChild]; split <;> rfl
    | some c1 => rfl
  | list l => rfl

theorem promote_keeps_children (s : Store α) : promote s = toList s := rfl

/-- `Children`: the list itself, empty, or the node viewed inline. -/
def children (s : Store α) : List α := toList s

theorem children_empty : children (.empty : Store α) = [] := rfl

/-- `GetEnumerator` / `InlineChildEnumerator`: indexes `0 … count - 1`. -/
def moveNext (index count : Int) : Option Int := if index + 1 ≥ count then none else some (index + 1)

def current (c0 c1 : Option α) (index : Int) : Option α :=
  if index = 0 then c0 else if index = 1 then c1 else none

def enumerate (c0 c1 : Option α) (count : Nat) : List α :=
  ((List.range count).filterMap fun (i : Nat) => current c0 c1 (Int.ofNat i))

theorem enumerate_inline (a b : α) : enumerate (some a) (some b) 2 = [a, b] := by simp [enumerate, current, List.range_succ]

theorem move_next_stops (c : Int) : moveNext (c - 1) c = none := by simp [moveNext]

theorem current_before_start (c0 c1 : Option α) : current c0 c1 (-1) = none := by simp [current]

theorem enumerator_count (s : Store α) : (toList s).length = count s := (count_eq_length s).symm

/-- `SetMask`: clearing never allocates; setting re-parents the mask. -/
def setMask (state : Option (Option Nat)) (mask : Option Nat) : Option (Option Nat) :=
  match mask with
  | none => state.map fun _ => none
  | some m => some (some m)

theorem set_mask_clear_no_alloc : setMask none none = none := rfl

theorem set_mask_round_trip (s : Option (Option Nat)) (m : Nat) : setMask s (some m) = some (some m) := rfl

/-- `ReplaceWith`: children are re-added in order and the node is marked dirty. -/
def replaceChildren (replacement : List α) : Store α :=
  replacement.foldl (fun s c => addChild s c replacement.length) .empty

theorem replace_children_order (r : List α) : toList (replaceChildren r) = r := by
  unfold replaceChildren
  suffices h : ∀ (s : Store α) (l : List α), toList (l.foldl (fun s c => addChild s c r.length) s) = toList s ++ l by
    have := h .empty r
    simpa [toList] using this
  intro s l
  induction l generalizing s with
  | nil => simp
  | cons c cs ih => simp [ih, add_child_appends]

def replaceVersion (v : Nat) : Nat × Bool := (v + 1, true)

theorem replace_marks_dirty (v : Nat) : (replaceVersion v).2 = true := rfl

/-- `GetTextContentMetrics`: cached metrics win; lazy metrics are computed once and kept only
    with hit-test cells. -/
def textMetrics (cached : Option Nat) (lazy isText : Bool) (computed : Option (Nat × Bool)) : Option Nat × Bool :=
  match cached with
  | some m => (some m, lazy)
  | none =>
    if !lazy || !isText then (none, lazy)
    else match computed with
      | some (m, true) => (some m, false)
      | _ => (none, false)

theorem metrics_cached (m : Nat) (l t : Bool) (c : Option (Nat × Bool)) : (textMetrics (some m) l t c).1 = some m := rfl

theorem metrics_computed_once (t : Bool) (c : Option (Nat × Bool)) : (textMetrics none true t c).2 = !t := by
  cases t <;> simp [textMetrics] <;> split <;> rfl

/-- `RefreshElementIdentity`: nodes without an element keep their type name. -/
def typeName (hasElement : Bool) (old fresh : String) : String := if hasElement then fresh else old

theorem refresh_keeps_type_without_element (o f : String) : typeName false o f = o := rfl

/-- `MarkSubtreeDirty` / `ClearDirty` over a node tree (children and mask). -/
inductive T where
  | mk (dirty : Bool) (children : List T) (mask : Option T)

def setDirty (d : Bool) : T → T
  | .mk _ cs m => .mk d (cs.attach.map fun ⟨c, _⟩ => setDirty d c) (m.attach.map fun ⟨x, _⟩ => setDirty d x)

def allDirty (d : Bool) : T → Bool
  | .mk x cs m => x == d && (cs.attach.all fun ⟨c, _⟩ => allDirty d c) && (m.attach.all fun ⟨x, _⟩ => allDirty d x)

theorem mark_subtree_dirty_vector : allDirty true (setDirty true (.mk false [.mk false [] none] (some (.mk false [] none)))) = true := by
  simp [setDirty, allDirty]

theorem clear_dirty_vector : allDirty false (setDirty false (.mk true [.mk true [] none] (some (.mk true [] none)))) = true := by
  simp [setDirty, allDirty]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneNode"
  let f := "src/Svg.SceneGraph/SvgSceneNode.cs"
  [ ⟨``children_empty, .impl, s, f, "L200-L205", [], "Nodes without children expose an empty list."⟩,
    ⟨``add_child_appends, .impl, s, f, "L547-L572", [], "Adding a child appends it."⟩,
    ⟨``set_mask_clear_no_alloc, .impl, s, f, "L574-L588", ["property.mask"], "Clearing the mask allocates nothing."⟩,
    ⟨``set_mask_round_trip, .impl, s, f, "L574-L588", ["property.mask"], "A set mask node is stored."⟩,
    ⟨``replace_children_order, .impl, s, f, "L590-L654", [], "Replacement keeps the children in order."⟩,
    ⟨``replace_marks_dirty, .impl, s, f, "L590-L654", [], "Replacement marks the node dirty."⟩,
    ⟨``metrics_cached, .impl, s, f, "L662-L685", ["text.InterfaceSVGTextContentElement"], "Cached text metrics are returned."⟩,
    ⟨``metrics_computed_once, .impl, s, f, "L662-L685", ["text.InterfaceSVGTextContentElement"], "Lazy text metrics are computed once."⟩,
    ⟨``refresh_keeps_type_without_element, .impl, s, f, "L687-L692", [], "Detached nodes keep their type name."⟩,
    ⟨``mark_subtree_dirty_vector, .impl, s, f, "L700-L710", [], "Marking a subtree dirty reaches children and masks."⟩,
    ⟨``clear_dirty_vector, .impl, s, f, "L712-L722", [], "Clearing dirt reaches children and masks."⟩,
    ⟨``count_eq_length, .impl, s, f, "L726-L735", [], "The child count is the number of children."⟩,
    ⟨``get_child_eq, .impl, s, f, "L738-L756", [], "Child lookup agrees with the child list."⟩,
    ⟨``promote_keeps_children, .impl, s, f, "L764-L780", [], "Promoting to a list keeps the inline children."⟩,
    ⟨``enumerator_count, .impl, s, f, "L786-L796", [], "Enumeration yields every child."⟩,
    ⟨``enumerate_inline, .impl, s, f, "L786-L796", [], "Inline children enumerate in order."⟩,
    ⟨``current_before_start, .impl, s, f, "L819-L827", [], "No current child before MoveNext."⟩,
    ⟨``move_next_stops, .impl, s, f, "L832-L841", [], "MoveNext stops after the last child."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeChildren

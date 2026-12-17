import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §4.5 Basic DOM interfaces — list and animated-value semantics

  One generic model shared by every `SVGxxxList` (`SVGStringList`, `SVGNumberList`,
  `SVGLengthList`, `SVGPointList`, `SVGTransformList`, `SVGPathSegList`) and every
  `SVGAnimatedXxx` (`baseVal` / `animVal`). Operations that raise `INDEX_SIZE_ERR` return
  `none`. `insertItemBefore` appends when `index ≥ numberOfItems`.
-/

namespace SvgSkiaLean.Spec.Types.DomLists

variable {α : Type}

/-- `initialize(newItem)`: clears the list and makes `newItem` its only member. -/
def initList (x : α) : List α := [x]

/-- `getItem(index)`; `INDEX_SIZE_ERR` when out of range. -/
def getItem (l : List α) (i : Nat) : Option α := l[i]?

/-- `insertItemBefore(newItem, index)`; appends when `index ≥ numberOfItems`. -/
def insertItemBefore (l : List α) (x : α) (i : Nat) : List α :=
  if i < l.length then l.insertIdx i x else l ++ [x]

/-- `replaceItem(newItem, index)`. -/
def replaceItem (l : List α) (x : α) (i : Nat) : Option (List α) :=
  if i < l.length then some (l.set i x) else none

/-- `removeItem(index)`: returns the new list and the removed item. -/
def removeItem (l : List α) (i : Nat) : Option (List α × α) :=
  match l[i]? with
  | some y => some (l.eraseIdx i, y)
  | none => none

/-- `appendItem(newItem)`. -/
def appendItem (l : List α) (x : α) : List α := l ++ [x]

theorem initialize_spec (x : α) :
    (initList x).length = 1 ∧ getItem (initList x) 0 = some x := by
  simp [initList, getItem]

theorem get_item_range (l : List α) (i : Nat) : (getItem l i).isSome ↔ i < l.length := by
  simp [getItem]

theorem insert_item_before_spec (l : List α) (x : α) (i : Nat) :
    (insertItemBefore l x i).length = l.length + 1 ∧
    getItem (insertItemBefore l x i) (min i l.length) = some x := by
  unfold insertItemBefore getItem
  split
  · rename_i h
    refine ⟨List.length_insertIdx_of_le_length (Nat.le_of_lt h) x, ?_⟩
    rw [Nat.min_eq_left (Nat.le_of_lt h)]
    simp [List.getElem?_insertIdx_self, Nat.le_of_lt h]
  · rename_i h
    rw [Nat.min_eq_right (by omega)]
    simp

/-- `appendItem` is `insertItemBefore` at `numberOfItems`. -/
theorem append_is_insert_at_end (l : List α) (x : α) :
    appendItem l x = insertItemBefore l x l.length := by
  simp [appendItem, insertItemBefore]

theorem replace_item_spec (l l' : List α) (x : α) (i : Nat) (h : replaceItem l x i = some l') :
    l'.length = l.length ∧ getItem l' i = some x := by
  unfold replaceItem at h
  split at h
  · rename_i hi; cases h; simp [getItem, hi]
  · cases h

theorem replace_item_out_of_range (l : List α) (x : α) (i : Nat) (h : l.length ≤ i) :
    replaceItem l x i = none := by
  simp [replaceItem]; omega

theorem remove_item_spec (l l' : List α) (y : α) (i : Nat) (h : removeItem l i = some (l', y)) :
    l'.length + 1 = l.length ∧ getItem l i = some y := by
  unfold removeItem at h
  split at h
  · rename_i z hz
    cases h
    have hi : i < l.length := by
      rcases Nat.lt_or_ge i l.length with hi | hi
      · exact hi
      · simp [List.getElem?_eq_none hi] at hz
    refine ⟨?_, hz⟩
    rw [List.length_eraseIdx_of_lt hi]; omega
  · cases h

/-- `SVGAnimatedXxx`: a base value and an optional current animated value. -/
structure Animated (α : Type) where
  baseVal : α
  anim : Option α

/-- `animVal`: equals `baseVal` when the attribute is not being animated. -/
def Animated.animVal (a : Animated α) : α := a.anim.getD a.baseVal

/-- Setting `baseVal` (the only writable side). -/
def Animated.setBase (a : Animated α) (x : α) : Animated α := { a with baseVal := x }

theorem anim_val_not_animated (x : α) : (Animated.mk x none).animVal = x := rfl

/-- While animated, writing `baseVal` does not change `animVal`; when not animated it does. -/
theorem set_base_anim_val (a : Animated α) (x : α) :
    (a.anim.isSome → (a.setBase x).animVal = a.animVal) ∧
    (a.anim = none → (a.setBase x).animVal = x) := by
  obtain ⟨b, an⟩ := a
  cases an <;> simp [Animated.setBase, Animated.animVal]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Types"
  let lists := ["types.BasicDOMInterfaces", "types.InterfaceSVGStringList",
    "types.InterfaceSVGNumberList", "types.InterfaceSVGLengthList", "coords.InterfaceSVGPointList",
    "coords.InterfaceSVGTransformList", "paths.InterfaceSVGPathSegList"]
  let anims := ["types.BasicDOMInterfaces", "types.InterfaceSVGAnimatedBoolean",
    "types.InterfaceSVGAnimatedString", "types.InterfaceSVGAnimatedEnumeration",
    "types.InterfaceSVGAnimatedInteger", "types.InterfaceSVGAnimatedNumber",
    "types.InterfaceSVGAnimatedNumberList", "types.InterfaceSVGAnimatedLengthList",
    "types.InterfaceSVGAnimatedLength", "types.InterfaceSVGAnimatedAngle",
    "types.InterfaceSVGAnimatedRect", "coords.InterfaceSVGAnimatedTransformList",
    "coords.InterfaceSVGAnimatedPreserveAspectRatio", "paths.InterfaceSVGAnimatedPathData",
    "shapes.InterfaceSVGAnimatedPoints"]
  [ ⟨``initialize_spec, .spec, s, "spec:types.html#InterfaceSVGNumberList", "-", lists,
      "List.initialize leaves exactly the new item."⟩,
    ⟨``get_item_range, .spec, s, "spec:types.html#InterfaceSVGNumberList", "-", lists,
      "getItem succeeds iff index < numberOfItems (else INDEX_SIZE_ERR)."⟩,
    ⟨``insert_item_before_spec, .spec, s, "spec:types.html#InterfaceSVGNumberList", "-", lists,
      "insertItemBefore grows by one and appends when index >= numberOfItems."⟩,
    ⟨``append_is_insert_at_end, .spec, s, "spec:types.html#InterfaceSVGNumberList", "-", lists,
      "appendItem equals insertItemBefore at numberOfItems."⟩,
    ⟨``replace_item_spec, .spec, s, "spec:types.html#InterfaceSVGNumberList", "-", lists,
      "replaceItem keeps the length and stores the new item at index."⟩,
    ⟨``replace_item_out_of_range, .spec, s, "spec:types.html#InterfaceSVGNumberList", "-", lists,
      "replaceItem raises INDEX_SIZE_ERR out of range."⟩,
    ⟨``remove_item_spec, .spec, s, "spec:types.html#InterfaceSVGNumberList", "-", lists,
      "removeItem shrinks by one and returns the removed item."⟩,
    ⟨``anim_val_not_animated, .spec, s, "spec:types.html#InterfaceSVGAnimatedNumber", "-", anims,
      "animVal equals baseVal when the attribute is not animated."⟩,
    ⟨``set_base_anim_val, .spec, s, "spec:types.html#InterfaceSVGAnimatedNumber", "-", anims,
      "Writing baseVal is invisible in animVal while an animation is active."⟩ ]

end SvgSkiaLean.Spec.Types.DomLists

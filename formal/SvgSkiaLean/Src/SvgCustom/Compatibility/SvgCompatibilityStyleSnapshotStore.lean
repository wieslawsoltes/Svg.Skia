import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgDocument.DynamicStyles.cs — style snapshots

  `SvgCompatibilityStyleSnapshot` records an element's inline `style` text and its preserved
  presentation attributes (SVG 1.1 §6.4 presentation attributes, §6.5 `style`), so that CSS can
  be re-applied after DOM mutations. Attribute names compare case-insensitively; the store keeps
  one attribute in a slot and switches to a list for more. The use-instance style scope
  restores the saved snapshots once, however often it is disposed.

  Names and values are character lists; the slot/list representation is kept.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityStyleSnapshotStore

abbrev Name := List Char

def lower (s : Name) : Name := s.map Char.toLower

def eqCI (a b : Name) : Bool := lower a == lower b

def blank (s : Name) : Bool := s.all Char.isWhitespace

/-- `_presentationAttributeName/Value` (slot) or `_presentationAttributes` (list). -/
inductive Store where
  | empty
  | single (n v : Name)
  | many (l : List (Name × Name))
  deriving DecidableEq

def entries : Store → List (Name × Name)
  | .empty => []
  | .single n v => [(n, v)]
  | .many l => l

/-- `IndexOfPresentationAttribute` (L841-L857): first case-insensitive match in list mode. -/
def indexOf (s : Store) (n : Name) : Option Nat :=
  match s with
  | .many l => l.findIdx? (fun e => eqCI e.1 n)
  | _ => none

theorem index_of_case_insensitive :
    indexOf (.many [("fill".toList, "red".toList), ("Stroke".toList, "blue".toList)]) "STROKE".toList = some 1 ∧
    indexOf (.single "fill".toList "red".toList) "fill".toList = none := by decide

/-- `AddPresentationAttributeIfAbsent` (L719-L755): blank values and present names are ignored. -/
def addIfAbsent (s : Store) (n v : Name) : Store :=
  if blank v then s
  else match s with
    | .many l => if l.any (fun e => eqCI e.1 n) then .many l else .many (l ++ [(n, v)])
    | .empty => .single n v
    | .single n' v' => if eqCI n' n then s else .many [(n', v'), (n, v)]

theorem add_if_absent_blank (s : Store) (n : Name) : addIfAbsent s n [] = s := by simp [addIfAbsent, blank]

theorem add_if_absent_first_wins :
    addIfAbsent (.single "fill".toList "red".toList) "FILL".toList "blue".toList = .single "fill".toList "red".toList ∧
    entries (addIfAbsent (.single "fill".toList "red".toList) "stroke".toList "blue".toList) =
      [("fill".toList, "red".toList), ("stroke".toList, "blue".toList)] := by decide

def setIn (l : List (Name × Name)) (n v : Name) : List (Name × Name) :=
  match l.findIdx? (fun e => eqCI e.1 n) with
  | some i => l.modify i (fun e => (e.1, v))
  | none => l ++ [(n, v)]

/-- `SetPresentationAttribute` (L757-L789): replaces the value of a present name (keeping the
    stored name in list mode), otherwise adds it. -/
def setAttr (s : Store) (n v : Name) : Store :=
  match s with
  | .many l => .many (setIn l n v)
  | .empty => .single n v
  | .single n' v' => if eqCI n' n then .single n v else .many [(n', v'), (n, v)]

theorem set_attr_replaces :
    setAttr (.many [("Fill".toList, "red".toList)]) "fill".toList "blue".toList = .many [("Fill".toList, "blue".toList)] ∧
    setAttr (.single "fill".toList "red".toList) "FILL".toList "blue".toList = .single "FILL".toList "blue".toList ∧
    setAttr .empty "fill".toList "red".toList = .single "fill".toList "red".toList := by decide

/-- `RemovePresentationAttribute` (L791-L809). -/
def removeAttr (s : Store) (n : Name) : Store :=
  match s with
  | .many l =>
    match l.findIdx? (fun e => eqCI e.1 n) with
    | some i => .many (l.eraseIdx i)
    | none => .many l
  | .single n' _ => if eqCI n' n then .empty else s
  | .empty => .empty

theorem remove_attr_examples :
    removeAttr (.single "fill".toList "red".toList) "FILL".toList = .empty ∧
    removeAttr (.many [("a".toList, "1".toList), ("b".toList, "2".toList)]) "A".toList = .many [("b".toList, "2".toList)] ∧
    removeAttr .empty "fill".toList = .empty := by decide

/-- `HasState` (L709-L712). An emptied list no longer counts. -/
def hasState (inlineText : Name) (s : Store) : Bool :=
  !inlineText.isEmpty ||
    match s with
    | .empty => false
    | .single _ _ => true
    | .many l => !l.isEmpty

theorem has_state_examples (n v : Name) :
    hasState [] .empty = false ∧ hasState [] (.many []) = false ∧ hasState [] (.single n v) = true ∧
    hasState ['x'] .empty = true := ⟨rfl, rfl, rfl, rfl⟩

/-- `ApplyPresentationAttributesTo` (L811-L828) adds every stored attribute, in order, at
    presentation-attribute specificity. -/
def applied (s : Store) : List (Name × Name) := entries s

theorem apply_single (n v : Name) : applied (.single n v) = [(n, v)] := rfl

theorem apply_empty : applied .empty = [] := rfl

/-- `Clone` (L830-L839) copies the inline text and the attributes (a fresh list). -/
def clone (inlineText : Name) (s : Store) : Name × Store :=
  (inlineText, match s with
    | .many l => .many (l.map id)
    | other => other)

theorem clone_same_entries (t : Name) (s : Store) : (clone t s).1 = t ∧ entries (clone t s).2 = entries s := by
  cases s <;> simp [clone, entries]

/-! ## SvgUseInstanceStyleScope.Dispose (L659-L675) -/

/-- Dispose restores the saved snapshots (`count` elements) only the first time. -/
def dispose (disposed : Bool) (count : Nat) : Bool × Nat := if disposed then (true, 0) else (true, count)

theorem dispose_twice (n : Nat) : dispose (dispose false n).1 n = (true, 0) ∧ (dispose false n).2 = n := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDocument.DynamicStyles"
  let f := "src/Svg.Custom/Compatibility/SvgDocument.DynamicStyles.cs"
  [ ⟨``dispose_twice, .impl, s, f, "L659-L675", ["styling.StyleAttribute"], "The use style scope restores once."⟩,
    ⟨``has_state_examples, .impl, s, f, "L709-L712", ["styling.StyleAttribute"], "Snapshots have state with text or attributes."⟩,
    ⟨``add_if_absent_blank, .impl, s, f, "L719-L755", ["styling.UsingPresentationAttributes"], "Blank values are not preserved."⟩,
    ⟨``add_if_absent_first_wins, .impl, s, f, "L719-L755", ["styling.UsingPresentationAttributes"], "The first value per name is kept."⟩,
    ⟨``set_attr_replaces, .impl, s, f, "L757-L789", ["styling.UsingPresentationAttributes"], "Setting replaces or adds."⟩,
    ⟨``remove_attr_examples, .impl, s, f, "L791-L809", ["styling.UsingPresentationAttributes"], "Removal is case-insensitive."⟩,
    ⟨``apply_single, .impl, s, f, "L811-L828", ["styling.UsingPresentationAttributes"], "Stored attributes are re-applied."⟩,
    ⟨``apply_empty, .impl, s, f, "L811-L828", ["styling.UsingPresentationAttributes"], "Nothing stored, nothing applied."⟩,
    ⟨``clone_same_entries, .impl, s, f, "L830-L839", ["styling.StyleAttribute"], "Clones keep text and attributes."⟩,
    ⟨``index_of_case_insensitive, .impl, s, f, "L841-L857", ["styling.CaseSensitivity"], "Names match case-insensitively."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCompatibilityStyleSnapshotStore

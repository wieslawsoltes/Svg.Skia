import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneDocument.Part02.cs / Part03.cs — inline small sets

  `NodeAddressSet` (Part02) and `CompilationRootKeySet` (Part03) keep their first two entries
  inline and spill further entries into an array. Their `Count`, indexer, `Add` and
  `GetEnumerator` agree with the flat list `first ++ second ++ additional` as long as the slots are
  filled in order; the key set additionally refuses duplicates. `RegisterNodeAddress` and
  `RegisterDependentAddress` (Part02) store the updated sets.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentKeySets

structure Slots (α : Type) where
  first : Option α
  second : Option α
  extra : List α

variable {α : Type}

/-- `GetEnumerator`. -/
def toList (s : Slots α) : List α := s.first.toList ++ s.second.toList ++ s.extra

/-- `Count`. -/
def count (s : Slots α) : Nat := (if s.first.isSome then 1 else 0) + (if s.second.isSome then 1 else 0) + s.extra.length

/-- Slots are filled in order. -/
def Wf (s : Slots α) : Prop := (s.second.isSome → s.first.isSome) ∧ (s.extra ≠ [] → s.second.isSome)

/-- The indexer. -/
def get (s : Slots α) (i : Nat) : Option α :=
  if i = 0 ∧ s.first.isSome then s.first
  else if i = 1 ∧ s.second.isSome then s.second
  else if 2 ≤ i then s.extra[i - 2]? else none

theorem count_eq_length (s : Slots α) : count s = (toList s).length := by
  obtain ⟨f, g, e⟩ := s
  cases f <;> cases g <;> simp [count, toList] <;> omega

theorem get_eq_list (s : Slots α) (hw : Wf s) (i : Nat) : get s i = (toList s)[i]? := by
  obtain ⟨f, g, e⟩ := s
  obtain ⟨h1, h2⟩ := hw
  cases f with
  | none =>
    cases g with
    | none =>
      have he : e = [] := by
        cases e with
        | nil => rfl
        | cons _ _ => simp at h2
      subst he; simp [get, toList]
    | some b => simp at h1
  | some a =>
    cases g with
    | none =>
      have he : e = [] := by
        cases e with
        | nil => rfl
        | cons _ _ => simp at h2
      subst he
      rcases i with _ | _ | i <;> simp [get, toList]
    | some b =>
      rcases i with _ | _ | i <;> simp [get, toList]

/-- `NodeAddressSet.Add`: fill the first free slot. -/
def add (s : Slots α) (x : α) : Slots α :=
  match s.first, s.second with
  | none, _ => { s with first := some x }
  | some _, none => { s with second := some x }
  | some _, some _ => { s with extra := s.extra ++ [x] }

theorem add_appends (s : Slots α) (hw : Wf s) (x : α) : toList (add s x) = toList s ++ [x] := by
  obtain ⟨f, g, e⟩ := s
  obtain ⟨h1, h2⟩ := hw
  cases f with
  | none =>
    cases g with
    | none =>
      have he : e = [] := by
        cases e with
        | nil => rfl
        | cons _ _ => simp at h2
      subst he; simp [add, toList]
    | some b => simp at h1
  | some a =>
    cases g with
    | none =>
      have he : e = [] := by
        cases e with
        | nil => rfl
        | cons _ _ => simp at h2
      subst he; simp [add, toList]
    | some b => simp [add, toList]

theorem add_wf (s : Slots α) (hw : Wf s) (x : α) : Wf (add s x) := by
  obtain ⟨f, g, e⟩ := s
  obtain ⟨h1, h2⟩ := hw
  cases f <;> cases g <;> simp_all [add, Wf]

theorem add_count (s : Slots α) (hw : Wf s) (x : α) : count (add s x) = count s + 1 := by
  rw [count_eq_length, count_eq_length, add_appends s hw]; simp

/-- `CompilationRootKeySet.Add`: refuses keys already present. -/
def addKey [DecidableEq α] (s : Slots α) (k : α) : Bool × Slots α :=
  match s.first with
  | none => (true, { s with first := some k })
  | some f =>
    if f = k then (false, s) else
    match s.second with
    | none => (true, { s with second := some k })
    | some g => if g = k then (false, s) else if k ∈ s.extra then (false, s) else (true, { s with extra := s.extra ++ [k] })

theorem add_key_present [DecidableEq α] (s : Slots α) (hw : Wf s) (k : α) (h : k ∈ toList s) : addKey s k = (false, s) := by
  obtain ⟨f, g, e⟩ := s
  obtain ⟨h1, h2⟩ := hw
  cases f with
  | none =>
    cases g with
    | none =>
      have he : e = [] := by
        cases e with
        | nil => rfl
        | cons _ _ => simp at h2
      subst he; simp [toList] at h
    | some b => simp at h1
  | some a =>
    cases g with
    | none =>
      have he : e = [] := by
        cases e with
        | nil => rfl
        | cons _ _ => simp at h2
      subst he; simp [toList] at h; subst h; simp [addKey]
    | some b =>
      simp only [toList, Option.toList_some, List.cons_append, List.nil_append, List.mem_cons] at h
      unfold addKey
      by_cases ha : a = k
      · simp [ha]
      · by_cases hb : b = k
        · simp [ha, hb]
        · have he : k ∈ e := by rcases h with h | h | h <;> simp_all
          simp [ha, hb, he]

theorem add_key_fresh [DecidableEq α] (s : Slots α) (hw : Wf s) (k : α) (h : k ∉ toList s) :
    (addKey s k).1 = true ∧ toList (addKey s k).2 = toList s ++ [k] := by
  obtain ⟨f, g, e⟩ := s
  obtain ⟨h1, h2⟩ := hw
  cases f with
  | none =>
    cases g with
    | none =>
      have he : e = [] := by
        cases e with
        | nil => rfl
        | cons _ _ => simp at h2
      subst he; simp [addKey, toList]
    | some b => simp at h1
  | some a =>
    cases g with
    | none =>
      have he : e = [] := by
        cases e with
        | nil => rfl
        | cons _ _ => simp at h2
      subst he
      have ha : a ≠ k := by intro e; simp [toList, e] at h
      simp [addKey, toList, ha]
    | some b =>
      have ha : a ≠ k := by intro e; simp [toList, e] at h
      have hb : b ≠ k := by intro e; simp [toList, e] at h
      have he : k ∉ e := by intro e'; simp [toList, e'] at h
      simp [addKey, toList, ha, hb, he]

/-- `RegisterNodeAddress`: the address keeps every node in registration order. -/
def registerNode (sets : List (String × Slots α)) (k : String) (x : α) : List (String × Slots α) :=
  match sets.find? (·.1 == k) with
  | some (_, s) => sets.map fun p => if p.1 == k then (p.1, add s x) else p
  | none => sets ++ [(k, add ⟨none, none, []⟩ x)]

theorem register_node_new (k : String) (x : α) :
    (registerNode ([] : List (String × Slots α)) k x).map (fun p => toList p.2) = [[x]] := by
  simp [registerNode, add, toList]

/-- `RegisterDependentAddress`: duplicate compilation roots are not stored twice. -/
theorem register_dependent_no_dup [DecidableEq α] (s : Slots α) (hw : Wf s) (k : α) (hn : (toList s).Nodup) :
    (toList (addKey s k).2).Nodup := by
  by_cases h : k ∈ toList s
  · rw [add_key_present s hw k h]; exact hn
  · rw [(add_key_fresh s hw k h).2]
    exact List.nodup_append.mpr ⟨hn, by simp, by simp; exact fun a ha e => h (e ▸ ha)⟩

/-- The key set shares the slot layout: count, indexer and enumeration agree. -/
theorem key_set_count (s : Slots String) : count s = (toList s).length := count_eq_length s

theorem key_set_get (s : Slots String) (hw : Wf s) (i : Nat) : get s i = (toList s)[i]? := get_eq_list s hw i

theorem key_set_enumerates_last (s : Slots String) (hw : Wf s) (k : String) (h : k ∉ toList s) :
    (toList (addKey s k).2).getLast? = some k := by
  rw [(add_key_fresh s hw k h).2]; simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneDocument"
  let f2 := "src/Svg.SceneGraph/SvgSceneDocument.Part02.cs"
  let f3 := "src/Svg.SceneGraph/SvgSceneDocument.Part03.cs"
  [ ⟨``count_eq_length, .impl, s, f2, "L460-L463", [], "The node set count is the number of enumerated nodes."⟩,
    ⟨``get_eq_list, .impl, s, f2, "L467-L488", [], "The node set indexer agrees with enumeration."⟩,
    ⟨``add_appends, .impl, s, f2, "L491-L515", [], "Adding a node appends it."⟩,
    ⟨``add_wf, .impl, s, f2, "L491-L515", [], "Adding a node keeps slots filled in order."⟩,
    ⟨``add_count, .impl, s, f2, "L517-L536", [], "Each added node is enumerated once more."⟩,
    ⟨``register_node_new, .impl, s, f2, "L375-L387", [], "A new address starts with its node."⟩,
    ⟨``register_dependent_no_dup, .impl, s, f2, "L359-L373", [], "Dependent addresses keep distinct compilation roots."⟩,
    ⟨``add_key_present, .impl, s, f3, "L55-L101", [], "Known compilation root keys are not added again."⟩,
    ⟨``add_key_fresh, .impl, s, f3, "L55-L101", [], "New compilation root keys are appended."⟩,
    ⟨``key_set_count, .impl, s, f3, "L24-L27", [], "The key set count is the number of enumerated keys."⟩,
    ⟨``key_set_get, .impl, s, f3, "L31-L52", [], "The key set indexer agrees with enumeration."⟩,
    ⟨``key_set_enumerates_last, .impl, s, f3, "L103-L122", [], "A fresh key is enumerated last."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneDocumentKeySets

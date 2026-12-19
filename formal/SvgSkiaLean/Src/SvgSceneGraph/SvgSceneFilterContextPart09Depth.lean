import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs — quantified laws

  Detecting self-references of a filter by its id.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart09Depth

/-- `TryGetReferenceFragment` after unwrapping `url(...)`: the text after the last `#`,
    rejected when absent or empty. -/
def notHash (c : Char) : Bool := c != '#'

def fragmentOf (v : List Char) : Option (List Char) :=
  if '#' ∈ v then
    if (v.reverse.takeWhile notHash).reverse = [] then none else some (v.reverse.takeWhile notHash).reverse
  else none

/-- `ReferencesFilterId`: ordinal comparison of the fragment with the filter id. -/
def referencesFilterId (v id : List Char) : Bool :=
  match fragmentOf v with
  | some f => f == id
  | none => false

/-- A reference names a filter id exactly when the id is the non-empty text after the last
    `#`: any prefix followed by `#id` matches, and a match implies a non-empty id without `#`. -/
theorem references_filter_id_fragment (pre id : List Char) (hid : '#' ∉ id) (hne : id ≠ []) :
    referencesFilterId (pre ++ '#' :: id) id = true ∧
    (∀ v i, referencesFilterId v i = true → i ≠ [] ∧ '#' ∉ i) := by
  constructor
  · have ht : (pre ++ '#' :: id).reverse.takeWhile notHash = id.reverse := by
      have hall : ∀ a ∈ id.reverse, notHash a = true := by
        intro a ha; simp only [notHash, bne_iff_ne, ne_eq]; rintro rfl; exact hid (List.mem_reverse.mp ha)
      rw [List.reverse_append, List.reverse_cons, List.append_assoc, List.takeWhile_append_of_pos hall]
      simp [notHash]
    have hm : '#' ∈ pre ++ '#' :: id := by simp
    simp only [referencesFilterId, fragmentOf, hm, ↓reduceIte, ht, List.reverse_reverse, hne]
    simp
  · intro v i h
    unfold referencesFilterId fragmentOf at h
    split at h
    · rename_i f hf
      simp only [beq_iff_eq] at h
      subst h
      split at hf
      · split at hf
        · simp at hf
        · rename_i hn
          simp only [Option.some.injEq] at hf
          subst hf
          refine ⟨hn, fun hm => ?_⟩
          have := List.mem_reverse.mp hm
          have h2 := List.all_eq_true.mp (List.all_takeWhile (p := notHash) (l := v.reverse)) '#' this
          simp [notHash] at h2
      · simp at hf
    · simp at h

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext.Part09"
  let f := "src/Svg.SceneGraph/SvgSceneFilterContext.Part09.cs"
  [ ⟨``references_filter_id_fragment, .impl, s, f, "L144-L154", [], "A filter reference names an id exactly when it is the non-empty text after the last '#'."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart09Depth

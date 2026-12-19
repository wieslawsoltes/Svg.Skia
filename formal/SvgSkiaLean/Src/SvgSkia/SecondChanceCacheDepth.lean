import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SecondChanceCache.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SecondChanceCacheDepth

/-- Second-chance sweep: unused entries go, survivors lose their used bit. -/
def sweep {K : Type} (es : List (K × Bool)) : List (K × Bool) :=
  (es.filter (·.2)).map fun e => (e.1, false)

/-- `TrimIfOver`. -/
def trim {K : Type} (limit : Nat) (es : List (K × Bool)) : List (K × Bool) :=
  if es.length ≤ limit then es
  else
    let s := sweep es
    if s.length ≤ limit then s else s.drop (s.length - limit / 2)

theorem trim_within_limit {K : Type} (limit : Nat) (es : List (K × Bool)) :
    (trim limit es).length ≤ max limit es.length ∧ (limit < es.length → (trim limit es).length ≤ limit) := by
  unfold trim
  split
  · constructor
    · exact Nat.le_max_right _ _
    · intro h; omega
  · simp only
    split
    · rename_i _ h; exact ⟨Nat.le_trans h (Nat.le_max_left _ _), fun _ => h⟩
    · simp only [List.length_drop]
      have := Nat.le_max_left limit es.length
      constructor
      · omega
      · intro _; omega

theorem trim_keys_subset {K : Type} (limit : Nat) (es : List (K × Bool)) :
    ∀ k ∈ (trim limit es).map Prod.fst, k ∈ es.map Prod.fst := by
  intro k hk
  unfold trim at hk
  split at hk
  · exact hk
  · simp only at hk
    have hs : ∀ k ∈ (sweep es).map Prod.fst, k ∈ es.map Prod.fst := by
      intro j hj
      simp only [sweep, List.map_map, List.mem_map, List.mem_filter, Function.comp] at hj ⊢
      obtain ⟨e, ⟨he, _⟩, rfl⟩ := hj
      exact ⟨e, he, rfl⟩
    split at hk
    · exact hs k hk
    · apply hs
      simp only [List.mem_map] at hk ⊢
      obtain ⟨e, he, rfl⟩ := hk
      exact ⟨e, List.mem_of_mem_drop he, rfl⟩

/-- A cache at or under its limit is untouched. -/
theorem trim_noop {K : Type} (limit : Nat) (es : List (K × Bool)) (h : es.length ≤ limit) :
    trim limit es = es := by
  simp [trim, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SecondChanceCache"
  let f := "src/Svg.Skia/SecondChanceCache.cs"
  [ ⟨``trim_within_limit, .impl, s, f, "L71-L109", [], "Trimming an over-limit cache always ends at or under the limit."⟩,
    ⟨``trim_keys_subset, .impl, s, f, "L71-L109", [], "Trimming only removes entries."⟩,
    ⟨``trim_noop, .impl, s, f, "L71-L109", [], "A cache within its limit is untouched."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SecondChanceCacheDepth

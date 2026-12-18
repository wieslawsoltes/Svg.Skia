import SvgSkiaLean.Core.LawEntry

/-!
  # Performance/memory: bounded caches with clear-all eviction

  Used by `SkiaModel.Caching` (`_shapedTextLayoutCache` ≤ 1024, `_smallPolyNativePathCache` ≤ 128),
  `SkiaModel` typeface caches (512, checked with `>` before insert), `SkiaModel.TextShaping`
  (`s_textAdvanceCache` ≤ 4096, trimmed with `>` *after* insert), and asset-loader caches.

  * MEMORY: sequentially the cache never exceeds `limit` (check `≥` before insert) or `limit + 1`
    (check `>`), so memory is bounded.
  * Fixed (#603): the caches use `SecondChanceCache`: an overflow sweep drops the entries not used
    since the previous sweep, so a working set within the limit survives; if everything was used it
    falls back to half the limit, so the memory bound still holds. The former clear-all eviction
    (one entry survives) stays as a witness.
-/

namespace SvgSkiaLean.Performance.SvgSkia.BoundedCaches

/-- Insert with `if (count >= limit) Clear();` before adding a new key. -/
def insertGe (limit : Nat) (keys : List Nat) (k : Nat) : List Nat :=
  if k ∈ keys then keys else if keys.length ≥ limit then [k] else k :: keys

/-- Insert with `if (count > limit) Clear();` before adding (typeface / text-advance caches). -/
def insertGt (limit : Nat) (keys : List Nat) (k : Nat) : List Nat :=
  if k ∈ keys then keys else if keys.length > limit then [k] else k :: keys

theorem insert_ge_bounded (limit : Nat) (h : 1 ≤ limit) (keys : List Nat) (hk : keys.length ≤ limit) (k : Nat) :
    (insertGe limit keys k).length ≤ limit := by
  unfold insertGe; split
  · exact hk
  · split
    · simp; omega
    · simp; omega

theorem insert_gt_bounded (limit : Nat) (keys : List Nat) (hk : keys.length ≤ limit + 1) (k : Nat) :
    (insertGt limit keys k).length ≤ limit + 1 := by
  unfold insertGt; split
  · exact hk
  · split
    · simp
    · simp; omega

/-- Any insertion sequence keeps the cache within its limit (memory bound). -/
theorem fold_insert_ge_bounded (limit : Nat) (h : 1 ≤ limit) (ks : List Nat) :
    (ks.foldl (insertGe limit) []).length ≤ limit := by
  suffices H : ∀ acc : List Nat, acc.length ≤ limit → (ks.foldl (insertGe limit) acc).length ≤ limit by
    exact H [] (by simp)
  induction ks with
  | nil => intro acc ha; simpa using ha
  | cons k ks ih => intro acc ha; exact ih _ (insert_ge_bounded limit h acc ha k)

/-- Witness (before #603, PERF): an overflow retained exactly one entry (the new key) — the hot set is lost. -/
theorem overflow_discards_working_set (limit : Nat) (keys : List Nat) (k : Nat)
    (hnew : k ∉ keys) (hfull : keys.length ≥ limit) : (insertGe limit keys k).length = 1 := by
  simp [insertGe, hnew, hfull]

/-- `SecondChanceCache` entries: key and the "used since the last sweep" mark. -/
abbrev Entries := List (Nat × Bool)

/-- Sweep: drop unused entries, clear the marks of the survivors. -/
def sweep (es : Entries) : Entries := (es.filter (·.2)).map (fun e => (e.1, false))

/-- `TrimIfOver(limit)`: sweep when over the limit; if still over, keep half the limit. -/
def trimIfOver (limit : Nat) (es : Entries) : Entries :=
  if es.length ≤ limit then es
  else if (sweep es).length ≤ limit then sweep es
  else (sweep es).take (limit / 2)

/-- MEMORY: after a trim the cache holds at most `limit` entries. -/
theorem trim_bounded (limit : Nat) (es : Entries) : (trimIfOver limit es).length ≤ limit := by
  unfold trimIfOver
  split
  · assumption
  · split
    · assumption
    · simp only [List.length_take]; omega

/-- PERF: when the working set (entries used since the last sweep) fits the limit, every used entry
    survives the trim. -/
theorem working_set_survives (limit : Nat) (es : Entries) (hfit : (es.filter (·.2)).length ≤ limit)
    (k : Nat) (hk : (k, true) ∈ es) : k ∈ (trimIfOver limit es).map (·.1) := by
  have hs : (sweep es).length ≤ limit := by simpa [sweep] using hfit
  have hmem : k ∈ (sweep es).map (·.1) := by
    simp only [sweep, List.map_map, List.mem_map, List.mem_filter, Function.comp_def]
    exact ⟨(k, true), ⟨hk, rfl⟩, rfl⟩
  unfold trimIfOver
  by_cases h0 : es.length ≤ limit
  · simp only [h0, ↓reduceIte]; exact List.mem_map.mpr ⟨(k, true), hk, rfl⟩
  · simp only [h0, hs, ↓reduceIte]; exact hmem

/-- A sweep never invents entries: survivors were in the cache. -/
theorem sweep_subset (es : Entries) (k : Nat) (h : k ∈ (sweep es).map (·.1)) : k ∈ es.map (·.1) := by
  simp only [sweep, List.map_map, List.mem_map, List.mem_filter, Function.comp_def] at h
  obtain ⟨e, ⟨he, _⟩, rfl⟩ := h
  exact List.mem_map.mpr ⟨e, he, rfl⟩

/-- `TryRemove`: the key is gone afterwards and every other entry is kept. -/
def removeKey (k : Nat) (es : Entries) : Entries := es.filter (·.1 != k)

theorem remove_key_drops (k : Nat) (es : Entries) :
    k ∉ (removeKey k es).map (·.1) ∧ ∀ e ∈ es, e.1 ≠ k → e ∈ removeKey k es := by
  refine ⟨?_, ?_⟩
  · simp [removeKey]
  · intro e he hne; simp [removeKey, he, hne]

/-- Concrete limits used in the code (entries). -/
theorem configured_limits :
    (1024 : Nat) + 128 + 512 + 512 + 4096 = 6272 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Performance/Svg.Skia/BoundedCaches"
  [ ⟨``insert_ge_bounded, .memory, s, "src/Svg.Skia/SkiaModel.Caching.cs", "L546-L568", [],
      "Clear-on-full caches never exceed their limit."⟩,
    ⟨``insert_gt_bounded, .memory, s, "src/Svg.Skia/SkiaModel.TextShaping.cs", "L202-L205", [],
      "Clear-when-over-limit caches hold at most limit+1 entries."⟩,
    ⟨``fold_insert_ge_bounded, .memory, s, "src/Svg.Skia/SkiaModel.Caching.Part01.cs", "L210-L215", [],
      "Any insertion sequence keeps bounded caches within the limit."⟩,
    ⟨``overflow_discards_working_set, .perf, s, "src/Svg.Skia/SkiaSvgAssetLoader.Caching.cs", "L1-L200", [],
      "Witness: before #603 clear-all eviction kept 1 entry after overflow."⟩,
    ⟨``trim_bounded, .memory, s, "src/Svg.Skia/SecondChanceCache.cs", "L71-L109", [],
      "Second-chance trimming keeps the cache within its limit."⟩,
    ⟨``working_set_survives, .perf, s, "src/Svg.Skia/SecondChanceCache.cs", "L71-L109", [],
      "Entries used since the last sweep survive an overflow when they fit the limit."⟩,
    ⟨``sweep_subset, .impl, s, "src/Svg.Skia/SecondChanceCache.cs", "L37-L48", [],
      "A sweep only keeps entries that were cached."⟩,
    ⟨``remove_key_drops, .impl, s, "src/Svg.Skia/SecondChanceCache.cs", "L54-L64", [],
      "TryRemove drops exactly the removed key."⟩,
    ⟨``configured_limits, .memory, s, "src/Svg.Skia/SkiaModel.cs", "L479-L493", [],
      "Configured cache limits total 6272 entries."⟩ ]

end SvgSkiaLean.Performance.SvgSkia.BoundedCaches

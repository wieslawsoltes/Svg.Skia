import SvgSkiaLean.Core.LawEntry

/-!
  # Performance/memory: bounded caches with clear-all eviction

  Used by `SkiaModel.Caching` (`_shapedTextLayoutCache` ≤ 1024, `_smallPolyNativePathCache` ≤ 128),
  `SkiaModel` typeface caches (512, checked with `>` before insert), `SkiaModel.TextShaping`
  (`s_textAdvanceCache` ≤ 4096, trimmed with `>` *after* insert), and asset-loader caches.

  * MEMORY: sequentially the cache never exceeds `limit` (check `≥` before insert) or `limit + 1`
    (check `>`), so memory is bounded.
  * PERF: overflow discards the whole working set: after the clear only 1 entry survives, so a hot
    set of `h` entries pays `h` misses after each overflow (LRU would keep `limit - 1`).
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

/-- PERF: an overflow retains exactly one entry (the new key) — the hot set is lost. -/
theorem overflow_discards_working_set (limit : Nat) (keys : List Nat) (k : Nat)
    (hnew : k ∉ keys) (hfull : keys.length ≥ limit) : (insertGe limit keys k).length = 1 := by
  simp [insertGe, hnew, hfull]

/-- Concrete limits used in the code (entries). -/
theorem configured_limits :
    (1024 : Nat) + 128 + 512 + 512 + 4096 = 6272 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Performance/Svg.Skia/BoundedCaches"
  [ ⟨``insert_ge_bounded, .memory, s, "src/Svg.Skia/SkiaModel.Caching.cs", "L525-L546", [],
      "Clear-on-full caches never exceed their limit."⟩,
    ⟨``insert_gt_bounded, .memory, s, "src/Svg.Skia/SkiaModel.TextShaping.cs", "L202-L208", [],
      "Clear-when-over-limit caches hold at most limit+1 entries."⟩,
    ⟨``fold_insert_ge_bounded, .memory, s, "src/Svg.Skia/SkiaModel.Caching.Part01.cs", "L198-L206", [],
      "Any insertion sequence keeps bounded caches within the limit."⟩,
    ⟨``overflow_discards_working_set, .perf, s, "src/Svg.Skia/SkiaSvgAssetLoader.Caching.cs", "L1-L200", [],
      "PERF: clear-all eviction keeps 1 entry after overflow (hot set lost; LRU would keep limit-1)."⟩,
    ⟨``configured_limits, .memory, s, "src/Svg.Skia/SkiaModel.cs", "L477-L497", [],
      "Configured cache limits total 6272 entries."⟩ ]

end SvgSkiaLean.Performance.SvgSkia.BoundedCaches

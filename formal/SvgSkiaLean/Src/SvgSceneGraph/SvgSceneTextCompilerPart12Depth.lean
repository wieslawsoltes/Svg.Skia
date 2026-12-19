import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part12.cs — quantified laws

  The rendered-text local-bounds cache: only non-empty bounds are stored, existing entries are
  never overwritten, and the cache is cleared when it grows past its limit.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart12Depth

/-- `TrimRenderedTextLocalBoundsCacheIfNeeded`. -/
def trimCache {E : Type} (limit : Nat) (cache : List E) : List E :=
  if cache.length > limit then [] else cache

theorem trim_cache_bounded {E : Type} (limit : Nat) (cache : List E) :
    (trimCache limit cache).length ≤ limit ∧ (cache.length ≤ limit → trimCache limit cache = cache) := by
  unfold trimCache
  split
  · rename_i h; exact ⟨by simp, fun h' => absurd h' (by omega)⟩
  · rename_i h; exact ⟨by omega, fun _ => rfl⟩

/-- `CacheRenderedTextLocalBoundsIfNeeded`: `(result, cache)`; `TryAdd` keeps an existing entry. -/
def cacheBounds {K B : Type} [DecidableEq K] (limit : Nat) (canCache : Bool) (empty : Bool)
    (cache : List (K × B)) (k : K) (b : B) : Bool × List (K × B) :=
  if empty then (false, cache)
  else if canCache then
    (true, trimCache limit (if cache.any (·.1 == k) then cache else cache ++ [(k, b)]))
  else (true, cache)

/-- Empty bounds are reported as uncacheable and leave the cache alone; otherwise the call
    succeeds, the cache stays within its limit, and an existing entry for the key is kept. -/
theorem cache_bounds_laws {K B : Type} [DecidableEq K] (limit : Nat) (canCache empty : Bool)
    (cache : List (K × B)) (k : K) (b : B) (hl : cache.length ≤ limit) :
    ((cacheBounds limit canCache empty cache k b).1 = !empty) ∧
    ((empty = true ∨ canCache = false) → (cacheBounds limit canCache empty cache k b).2 = cache) ∧
    (cacheBounds limit canCache empty cache k b).2.length ≤ limit ∧
    (cache.any (·.1 == k) = true → (cacheBounds limit canCache empty cache k b).2 = cache) := by
  cases empty
  · cases canCache
    · exact ⟨rfl, fun _ => rfl, hl, fun _ => rfl⟩
    · refine ⟨rfl, fun h => by simp at h, (trim_cache_bounded limit _).1, fun h => ?_⟩
      simp only [cacheBounds, Bool.false_eq_true, ↓reduceIte, h]
      exact (trim_cache_bounded limit cache).2 hl
  · exact ⟨rfl, fun _ => rfl, hl, fun _ => rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part12"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part12.cs"
  [ ⟨``cache_bounds_laws, .impl, s, f, "L43-L60", [], "Only non-empty text bounds are cached, existing entries are kept and the cache stays bounded."⟩,
    ⟨``trim_cache_bounded, .impl, s, f, "L62-L68", [], "Trimming clears the bounds cache only when it exceeds its limit."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart12Depth

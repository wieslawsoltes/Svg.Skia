import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgSkia.SkiaModelRevisionSipHash
import SvgSkiaLean.Performance.SvgSkia.RevisionHashing

/-!
  # src/Svg.Skia/SkiaModel.Caching.cs — quantified laws (#612)

  General versions of the revision-builder and cache laws: every statement holds for all inputs,
  not only for the reference vectors checked by the kernel in `SkiaModelRevisionSipHash`.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelCachingDepth
open SvgSkiaLean.Src.SvgSkia.SkiaModelRevisionSipHash

/-- `RevisionBuilder.Add` for `double`/`long`/`ulong`: the low and high 32-bit words rebuild every
    64-bit value, so no bit is folded away. -/
theorem split_words_round_trip_all (x : Nat) :
    packWords (x % 2 ^ 32) (x >>> 32) = x := by
  apply Nat.eq_of_testBit_eq
  intro i
  simp only [packWords, Nat.testBit_or, Nat.testBit_mod_two_pow, Nat.testBit_shiftLeft,
    Nat.testBit_shiftRight]
  by_cases h : i < 32
  · have : ¬ i ≥ 32 := by omega
    simp [h, this]
  · have h' : i ≥ 32 := by omega
    have e : 32 + (i - 32) = i := by omega
    simp [h, h', e]

/-- `RevisionBuilder.AddWord`: the two words of a block are recovered exactly from it. -/
theorem pack_words_recover_all (lo hi : Nat) (hlo : lo < 2 ^ 32) :
    packWords lo hi % 2 ^ 32 = lo ∧ packWords lo hi >>> 32 = hi := by
  constructor
  · apply Nat.eq_of_testBit_eq
    intro i
    simp only [packWords, Nat.testBit_mod_two_pow, Nat.testBit_or, Nat.testBit_shiftLeft]
    by_cases h : i < 32
    · have : ¬ i ≥ 32 := by omega
      simp [h, this]
    · have hb : lo.testBit i = false :=
        Nat.testBit_lt_two_pow (Nat.lt_of_lt_of_le hlo (Nat.pow_le_pow_right (by omega) (by omega)))
      simp [h, hb]
  · apply Nat.eq_of_testBit_eq
    intro i
    simp only [packWords, Nat.testBit_shiftRight, Nat.testBit_or, Nat.testBit_shiftLeft]
    have hb : lo.testBit (32 + i) = false :=
      Nat.testBit_lt_two_pow (Nat.lt_of_lt_of_le hlo (Nat.pow_le_pow_right (by omega) (by omega)))
    have e : 32 + i - 32 = i := by omega
    simp [hb, e]

/-- `RevisionBuilder.ToRevision`: the length placed in the top byte is read back unchanged. -/
theorem length_byte_round_trip_all (n : Nat) : (n <<< 56) >>> 56 = n :=
  Nat.shiftLeft_shiftRight n 56

/-- `RevisionBuilder.EnsureInitialized`: the initial state determines the key (each word is the key
    XOR a fixed constant), so different keys start from different states. -/
theorem init_recovers_key_all (k0 k1 : Nat) :
    (init k0 k1).1 ^^^ 0x736f6d6570736575 = k0 ∧ (init k0 k1).2.1 ^^^ 0x646f72616e646f6d = k1 := by
  simp only [init]
  constructor <;> rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

/-- `RevisionVisitedSetLease.Dispose`: the visited set is always cleared, and it is retained for
    reuse exactly when it is no larger than the retain limit. -/
def dispose (limit count : Nat) : Nat × Bool := (0, decide (count ≤ limit))

theorem dispose_clears_and_bounds_all (limit count : Nat) :
    (dispose limit count).1 = 0 ∧ ((dispose limit count).2 = true ↔ count ≤ limit) := by
  simp [dispose]

/-- The pool holds no set or an empty one; `Dispose` returns a set to the pool only cleared. -/
def poolOk {α : Type} (pool : Option (List α)) : Prop := pool = none ∨ pool = some []

def disposeLease {α : Type} (limit : Nat) (pool : Option (List α)) (set : List α) : Option (List α) :=
  if set.length > limit then pool else some []

theorem dispose_lease_pool_ok {α : Type} (limit : Nat) (pool : Option (List α)) (set : List α)
    (h : poolOk pool) : poolOk (disposeLease limit pool set) := by
  unfold disposeLease
  split
  · exact h
  · exact Or.inr rfl

/-- The shaped-text layout cache as an association list keyed by text and signature. -/
def get (cache : List (Nat × Nat)) (k : Nat) : Option Nat := (cache.find? (·.1 == k)).map (·.2)

/-- `CacheShapedTextLayout`: an existing entry for the key is replaced; new entries go first. -/
def put (cacheable : Bool) (cache : List (Nat × Nat)) (k v : Nat) : List (Nat × Nat) :=
  if cacheable then (k, v) :: cache.filter (·.1 != k) else cache

/-- `TryGetCachedShapedTextLayout` after `CacheShapedTextLayout`: a cacheable layout is returned for
    its key, whatever the cache held before. -/
theorem cache_then_get_all (cache : List (Nat × Nat)) (k v : Nat) :
    get (put true cache k v) k = some v := by
  simp [get, put]

/-- A layout that may not be cached (text too long, no code points) leaves the cache unchanged. -/
theorem uncacheable_leaves_cache_all (cache : List (Nat × Nat)) (k v : Nat) :
    put false cache k v = cache := by
  simp [put]

/-- Removing key `k` does not affect lookups of a different key. -/
theorem find_filter_other (l : List (Nat × Nat)) (k k' : Nat) (h : k' ≠ k) :
    (l.filter (fun x => x.1 != k)).find? (fun x => x.1 == k') = l.find? (fun x => x.1 == k') := by
  induction l with
  | nil => rfl
  | cons e es ih =>
      by_cases he : e.1 = k
      · have hf : (e.1 != k) = false := by simp [he]
        have hk : (e.1 == k') = false := by simp; omega
        rw [List.filter_cons_of_neg (by simp [hf]), List.find?_cons_of_neg (by simp [hk])]
        exact ih
      · have hf : (e.1 != k) = true := by simp [he]
        rw [List.filter_cons_of_pos (p := fun x => x.1 != k) (l := es) hf]
        simp only [List.find?_cons]
        split
        · rfl
        · exact ih

/-- Caching a key never changes another key's entry. -/
theorem put_other_key_all (cache : List (Nat × Nat)) (k k' v : Nat) (h : k' ≠ k) :
    get (put true cache k v) k' = get cache k' := by
  have hk : ((k, v).1 == k') = false := by simp; omega
  simp only [get, put, ite_true]
  rw [List.find?_cons_of_neg (by simp [hk]), find_filter_other cache k k' h]

/-- `NativeImageCacheEntry`: an entry made from an image matches that image for every version and
    byte content until it is changed. -/
theorem fresh_entry_matches_all (version : Nat) (bytes : List Nat) :
    SvgSkiaLean.Performance.SvgSkia.RevisionHashing.entryMatches version version true bytes bytes = true := by
  simp [SvgSkiaLean.Performance.SvgSkia.RevisionHashing.entryMatches]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel.Caching"
  let f := "src/Svg.Skia/SkiaModel.Caching.cs"
  [ ⟨``split_words_round_trip_all, .impl, s, f, "L72-L97", [], "64-bit values are added losslessly as two 32-bit words."⟩,
    ⟨``pack_words_recover_all, .impl, s, f, "L117-L133", [], "Both words of a SipHash block are recovered from it."⟩,
    ⟨``length_byte_round_trip_all, .impl, s, f, "L99-L115", [], "The message length in the final block is read back unchanged."⟩,
    ⟨``init_recovers_key_all, .impl, s, f, "L135-L147", [], "The initial SipHash state determines the key."⟩,
    ⟨``dispose_clears_and_bounds_all, .memory, s, f, "L182-L192", [], "The revision visited set is cleared and retained only within its limit."⟩,
    ⟨``dispose_lease_pool_ok, .impl, s, f, "L182-L192", [], "Only cleared visited sets return to the pool."⟩,
    ⟨``cache_then_get_all, .impl, s, f, "L634-L656", [], "A cached shaped-text layout is returned for its key."⟩,
    ⟨``put_other_key_all, .impl, s, f, "L658-L683", [], "Caching a layout leaves other keys' entries unchanged."⟩,
    ⟨``uncacheable_leaves_cache_all, .impl, s, f, "L658-L683", [], "Uncacheable layouts leave the cache unchanged."⟩,
    ⟨``fresh_entry_matches_all, .impl, s, f, "L504-L510", [], "A fresh native image entry matches its source image."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelCachingDepth

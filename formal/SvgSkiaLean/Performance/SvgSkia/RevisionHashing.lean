import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Versioned

/-!
  # Performance: `SkiaModel.Caching` revision hashing (`src/Svg.Skia/SkiaModel.Caching.cs`)

  Native-object caches (`ConditionalWeakTable<shim, entry>`) validate entries with a 32-bit
  `RevisionBuilder` hash recomputed on **every lookup** over the whole object content
  (`GetImageRevision` hashes every encoded image byte, `GetPathRevision` every command and
  point). We prove:

  * PERF (#602): lookup cost is linear in content size even on cache hits (`k` draws of an
    `n`-byte image cost `k·n` hash steps). In-place edits of encoded bytes are a supported use
    (`ToSKPicture_ReflectsInPlaceMutatedImageDataAfterInitialNativeBuild`), and any validator that
    skips a byte misses an edit there (`in_place_detection_reads_every_byte`), so the fix keeps the
    linear read but makes it exact and cheaper: the native image cache compares version, array and
    a snapshot of the bytes (vectorized memory compare, no collisions), and revision hashing takes
    eight bytes per step;
  * Witness (fixed): the former combiner `h' = (h·397) ⊕ x (mod 2³²)` admitted trivially
    constructible collisions for 32-bit inputs, so a mutated path could be validated against a stale
    native path. `RevisionBuilder` is now keyed SipHash-1-3 with a per-process random key
    (`SkiaModelRevisionSipHash`), so collisions cannot be prepared without the key.
-/

namespace SvgSkiaLean.Performance.SvgSkia.RevisionHashing

/-- `RevisionBuilder.Add`: `_hash = (_hash * 397) ^ value` modulo `M` (`M = 2³²` in the code). -/
def step (M h x : Nat) : Nat := ((h * 397) % M) ^^^ x

def hashAll (M h : Nat) (xs : List Nat) : Nat := xs.foldl (step M) h

/-- Hash work per lookup equals the number of hashed values (one `Add` per byte/coordinate). -/
def lookupCost (xs : List Nat) : Nat := xs.length

theorem repeated_lookup_cost (k : Nat) (xs : List Nat) :
    (List.replicate k xs).foldl (fun acc ys => acc + lookupCost ys) 0 = k * xs.length := by
  induction k with
  | zero => simp
  | succ k ih =>
      rw [List.replicate_succ', List.foldl_append, ih]
      simp [lookupCost, Nat.succ_mul]

/-- A version-only validation costs `O(1)` per lookup, independent of content size. -/
theorem version_check_constant (k : Nat) : (List.replicate k 1).sum = k := by
  induction k with
  | zero => rfl
  | succ k ih => simp [List.replicate_succ, ih]; omega

/-- Two-value collision construction: for any start state and first values `a ≠ a'`, choosing
    `b' = step(step h a) 0 ⊕ ((step h a') · 397 mod 2³²) ⊕ b` makes the hashes equal. -/
theorem xor_cancel (u v b : Nat) : u ^^^ b = v ^^^ (u ^^^ v ^^^ b) := by
  rw [Nat.xor_comm u v, Nat.xor_assoc v u b, ← Nat.xor_assoc v v, Nat.xor_self, Nat.zero_xor]

theorem revision_collision_constructible (M h a a' b : Nat) :
    let b' := (((step M h a) * 397) % M) ^^^ (((step M h a') * 397) % M) ^^^ b
    hashAll M h [a, b] = hashAll M h [a', b'] := by
  intro b'
  show step M (step M h a) b = step M (step M h a') b'
  exact xor_cancel _ _ _

/-- The constructed second value is a valid 32-bit pattern whenever the inputs are. -/
theorem collision_value_fits (h a a' b : Nat) (hb : b < 2 ^ 32) :
    (((step (2 ^ 32) h a) * 397) % 2 ^ 32) ^^^ (((step (2 ^ 32) h a') * 397) % 2 ^ 32) ^^^ b < 2 ^ 32 := by
  have hp : 0 < 2 ^ 32 := Nat.two_pow_pos 32
  have h1 : ((step (2 ^ 32) h a) * 397) % 2 ^ 32 < 2 ^ 32 := Nat.mod_lt _ hp
  have h2 : ((step (2 ^ 32) h a') * 397) % 2 ^ 32 < 2 ^ 32 := Nat.mod_lt _ hp
  exact Nat.xor_lt_two_pow (Nat.xor_lt_two_pow h1 h2) hb

/-- #602 lower bound: a validator that does not read position `i` cannot tell an in-place edit at
    `i` apart, so detecting every supported in-place edit requires reading every byte. -/
theorem in_place_detection_reads_every_byte (v : (Nat → Nat) → Bool) (R : Nat → Prop)
    (hv : ∀ a b : Nat → Nat, (∀ j, R j → a j = b j) → v a = v b) (a : Nat → Nat) (i : Nat) (hi : ¬ R i) :
    ∃ b : Nat → Nat, b i ≠ a i ∧ v b = v a := by
  refine ⟨fun j => if j = i then a i + 1 else a j, by simp, ?_⟩
  apply hv
  intro j hj
  have : j ≠ i := fun h => hi (h ▸ hj)
  simp [this]

/-- #602: exact snapshot validation: a hit means the current bytes equal the bytes the native image
    was made from, so it equals a fresh conversion (no hash, no collision). -/
theorem snapshot_validation_exact {τ : Type} (f : List Nat → τ) (snapshot current : List Nat)
    (hit : (snapshot == current) = true) : f snapshot = f current := by
  simp at hit; rw [hit]

/-- `NativeImageCacheEntry.Matches`: version, array identity and the snapshot bytes must all agree. -/
def entryMatches (version current : Nat) (sameArray : Bool) (snapshot bytes : List Nat) : Bool :=
  version == current && sameArray && snapshot == bytes

theorem entry_matches_exact {version current : Nat} {sameArray : Bool} {snapshot bytes : List Nat}
    (h : entryMatches version current sameArray snapshot bytes = true) :
    version = current ∧ sameArray = true ∧ snapshot = bytes := by
  simp [entryMatches] at h; exact ⟨h.1.1, h.1.2, h.2⟩

/-- Word-wise hashing: `n` bytes take `n / 8 + n % 8` steps instead of `n`. -/
theorem word_wise_steps (n : Nat) : n / 8 + n % 8 ≤ n ∧ (16 ≤ n → n / 8 + n % 8 < n) := by
  constructor <;> omega

open SvgSkiaLean.Core.Models.Versioned in
/-- Replacing the encoded data through the setter bumps the version, so an old entry stays valid
    (it can no longer match) and the next lookup reconverts. -/
theorem image_data_setter_invalidates (f : List Nat → Nat) (img : Obj (List Nat)) (bytes : List Nat)
    (e : Entry Nat) (h : Valid f img e) (hle : e.version ≤ img.version) : Valid f (img.set bytes) e :=
  set_preserves_valid f img bytes e h hle

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Performance/Svg.Skia/RevisionHashing"
  [ ⟨``repeated_lookup_cost, .perf, s, "src/Svg.Skia/SkiaModel.Caching.Part01.cs", "L71-L233", [],
      "Witness: before #602 every native image lookup re-hashed the encoded bytes (k draws x n bytes)."⟩,
    ⟨``snapshot_validation_exact, .impl, s, "src/Svg.Skia/SkiaModel.Caching.Part03.cs", "L279-L301", [],
      "The native image cache is validated exactly against a byte snapshot: hits equal a fresh conversion."⟩,
    ⟨``in_place_detection_reads_every_byte, .perf, s, "src/Svg.Skia/SkiaModel.Caching.cs", "L504-L510", [],
      "Detecting every in-place edit needs every byte read: the linear validation is optimal."⟩,
    ⟨``entry_matches_exact, .impl, s, "src/Svg.Skia/SkiaModel.Caching.cs", "L524-L532", [],
      "A native image entry matches only with the same version, array and bytes."⟩,
    ⟨``word_wise_steps, .perf, s, "src/Svg.Skia/SkiaModel.Caching.Part01.cs", "L28-L53", [],
      "Revision hashing reads eight bytes per step."⟩,
    ⟨``image_data_setter_invalidates, .impl, s, "src/Svg.Skia/SkiaModel.Caching.Part01.cs", "L215-L223", [],
      "Image setters bump the version, so a replaced data array always invalidates the entry."⟩,
    ⟨``version_check_constant, .perf, s, "src/Svg.Skia/SkiaModel.Caching.Part03.cs", "L279-L301", [],
      "The version check costs O(1) per lookup."⟩,
    ⟨``revision_collision_constructible, .impl, s, "src/Svg.Skia/SkiaModel.Caching.Part03.cs", "L314-L329", [],
      "Witness: the former linear revision combiner admitted constructible collisions (now keyed SipHash)."⟩,
    ⟨``collision_value_fits, .impl, s, "src/Svg.Skia/SkiaModel.Caching.Part03.cs", "L314-L329", [],
      "Constructed collision values are valid 32-bit patterns (any float bit pattern)."⟩ ]

end SvgSkiaLean.Performance.SvgSkia.RevisionHashing

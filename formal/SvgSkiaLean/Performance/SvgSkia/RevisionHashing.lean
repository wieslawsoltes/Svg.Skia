import SvgSkiaLean.Core.LawEntry

/-!
  # Performance: `SkiaModel.Caching` revision hashing (`src/Svg.Skia/SkiaModel.Caching.cs`)

  Native-object caches (`ConditionalWeakTable<shim, entry>`) validate entries with a 32-bit
  `RevisionBuilder` hash recomputed on **every lookup** over the whole object content
  (`GetImageRevision` hashes every encoded image byte, `GetPathRevision` every command and
  point). We prove:

  * PERF: lookup cost is linear in content size even on cache hits (`k` draws of an `n`-byte
    image cost `k·n` hash steps vs `k` with a version-only check);
  * CORRECTNESS HAZARD: the combiner `h' = (h·397) ⊕ x (mod 2³²)` admits trivially constructible
    collisions for 32-bit inputs (floats are hashed by bit pattern), so a mutated path can be
    validated against a stale native path.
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

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Performance/Svg.Skia/RevisionHashing"
  [ ⟨``repeated_lookup_cost, .perf, s, "src/Svg.Skia/SkiaModel.Caching.Part01.cs", "L59-L224", [],
      "PERF DEFECT: every native cache lookup re-hashes the full object content (k draws x n bytes)."⟩,
    ⟨``version_check_constant, .perf, s, "src/Svg.Skia/SkiaModel.Caching.Part03.cs", "L279-L302", [],
      "A version-only validation would cost O(1) per lookup."⟩,
    ⟨``revision_collision_constructible, .impl, s, "src/Svg.Skia/SkiaModel.Caching.Part03.cs", "L315-L330", [],
      "HAZARD: 32-bit revision hashes admit constructible collisions (stale native objects)."⟩,
    ⟨``collision_value_fits, .impl, s, "src/Svg.Skia/SkiaModel.Caching.Part03.cs", "L315-L330", [],
      "Constructed collision values are valid 32-bit patterns (any float bit pattern)."⟩ ]

end SvgSkiaLean.Performance.SvgSkia.RevisionHashing

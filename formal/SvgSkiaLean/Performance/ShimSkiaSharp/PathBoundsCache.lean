import SvgSkiaLean.Core.LawEntry

/-!
  # Performance: `SKPath.Bounds` version cache (`src/ShimSkiaSharp/SKPath.cs`)

  Without caching, `k` bounds queries on an `n`-command path cost `k·n`; with the version cache the
  first query costs `n` and every later query on an unchanged path costs `O(1)` — except for paths
  containing `AddPolyPathCommand` (`canCache = false`), which recompute every time.
-/

namespace SvgSkiaLean.Performance.ShimSkiaSharp.PathBoundsCache

def uncachedCost (k n : Nat) : Nat := k * n
def cachedCost (k n : Nat) : Nat := if k = 0 then 0 else n + (k - 1)

theorem cache_amortizes (k n : Nat) (hk : 1 ≤ k) (hn : 1 ≤ n) : cachedCost k n ≤ uncachedCost k n := by
  unfold cachedCost uncachedCost
  obtain ⟨j, rfl⟩ : ∃ j, k = j + 1 := ⟨k - 1, by omega⟩
  simp only [Nat.add_one_ne_zero, ite_false, Nat.add_sub_cancel, Nat.add_mul, Nat.one_mul]
  have := Nat.le_mul_of_pos_right j hn
  omega

/-- PERF: poly paths disable caching (`canCache = false`), so every query pays the full scan. -/
def polyCost (k n : Nat) : Nat := k * n
theorem poly_paths_never_amortize (k n : Nat) : polyCost k n = uncachedCost k n := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Performance/ShimSkiaSharp/PathBoundsCache"
  let f := "src/ShimSkiaSharp/SKPath.cs"
  [ ⟨``cache_amortizes, .perf, s, f, "L486-L506", [], "Version-cached path bounds amortise k queries to n + k - 1 work."⟩,
    ⟨``poly_paths_never_amortize, .perf, s, f, "L641-L657", [], "AddPoly paths recompute bounds: their point lists can be edited in place without a version bump, so any valid cache would read every point (RevisionHashing.in_place_detection_reads_every_byte); recomputing costs the same."⟩ ]

end SvgSkiaLean.Performance.ShimSkiaSharp.PathBoundsCache

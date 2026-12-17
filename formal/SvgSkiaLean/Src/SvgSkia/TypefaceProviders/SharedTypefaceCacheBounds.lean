import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/TypefaceProviders/SharedTypefaceCache.cs — process-wide cache bounds.

  Each of the three static caches is trimmed after every insert by `TrimCacheIfNeeded`, which
  clears the whole dictionary once `Count > limit` (limits 1024 / 1024 / 4096).
-/

namespace SvgSkiaLean.Src.SvgSkia.TypefaceProviders.SharedTypefaceCacheBounds

def providerLimit : Nat := 1024
def resolvedLimit : Nat := 1024
def matchCharacterLimit : Nat := 4096

/-- `TrimCacheIfNeeded`: clear-all eviction. -/
def trim (count limit : Nat) : Nat := if count > limit then 0 else count

/-- One insert followed by a trim (`GetOrAdd` + `TrimCacheIfNeeded`). -/
def insertThenTrim (count limit : Nat) : Nat := trim (count + 1) limit

theorem trim_bounded (count limit : Nat) : trim count limit ≤ limit := by
  unfold trim; split <;> omega

/-- The entry count never exceeds the limit after any sequence of inserts. -/
theorem inserts_bounded (n limit : Nat) :
    (List.replicate n ()).foldl (fun c _ => insertThenTrim c limit) 0 ≤ limit := by
  have key : ∀ (k c : Nat), c ≤ limit →
      (List.replicate k ()).foldl (fun c _ => insertThenTrim c limit) c ≤ limit := by
    intro k
    induction k with
    | zero => intro c h; simpa using h
    | succ k ih =>
        intro c _
        simp only [List.replicate_succ, List.foldl_cons]
        exact ih _ (trim_bounded _ _)
  exact key n 0 (Nat.zero_le _)

/-- Trimming never drops entries while under the limit. -/
theorem trim_keeps_under_limit (count limit : Nat) (h : count ≤ limit) : trim count limit = count := by
  unfold trim; split <;> omega

/-- Total resident entries across the three caches. -/
theorem total_entries_bounded (a b c : Nat) :
    trim a providerLimit + trim b resolvedLimit + trim c matchCharacterLimit ≤ 6144 := by
  have h1 := trim_bounded a providerLimit
  have h2 := trim_bounded b resolvedLimit
  have h3 := trim_bounded c matchCharacterLimit
  simp only [providerLimit, resolvedLimit, matchCharacterLimit] at h1 h2 h3 ⊢
  omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/TypefaceProviders/SharedTypefaceCache"
  let f := "src/Svg.Skia/TypefaceProviders/SharedTypefaceCache.cs"
  [
    ⟨``trim_bounded, .memory, s, f, "L324-L334", [],
      "A trimmed typeface cache never exceeds its limit."⟩,
    ⟨``inserts_bounded, .memory, s, f, "L205-L265", [],
      "Any number of inserts keeps each typeface cache within its limit."⟩,
    ⟨``trim_keeps_under_limit, .impl, s, f, "L324-L334", [],
      "Trimming is a no-op below the limit."⟩,
    ⟨``total_entries_bounded, .memory, s, f, "L10-L12", [],
      "The three shared typeface caches hold at most 6144 entries."⟩ ]

end SvgSkiaLean.Src.SvgSkia.TypefaceProviders.SharedTypefaceCacheBounds

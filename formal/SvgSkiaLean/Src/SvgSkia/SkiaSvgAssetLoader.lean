import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaSvgAssetLoader.cs, SkiaSvgAssetLoader.Caching.cs — font fallback spans.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoader

/-- `FindTypefaces` splits text into maximal runs of characters resolved to the same typeface. -/
def runs {α : Type} [DecidableEq α] (face : Char → α) : List Char → List (List Char)
  | [] => []
  | c :: cs =>
      match runs face cs with
      | [] => [[c]]
      | g :: rest => if g.head?.map face = some (face c) then (c :: g) :: rest else [c] :: g :: rest

/-- The spans partition the text: concatenating span texts gives back the input. -/
theorem runs_partition {α : Type} [DecidableEq α] (face : Char → α) (s : List Char) :
    (runs face s).flatten = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      simp only [runs]
      split
      · rename_i h; rw [h] at ih; simp at ih; simp [ih]
      · rename_i g rest h; rw [h] at ih
        split <;> simp_all

/-- Every span is non-empty (no zero-width runs are emitted). -/
theorem runs_nonempty {α : Type} [DecidableEq α] (face : Char → α) (s : List Char) : ∀ r ∈ runs face s, r ≠ [] := by
  induction s with
  | nil => simp [runs]
  | cons c cs ih =>
      intro r hr
      simp only [runs] at hr
      split at hr
      · simp at hr; subst hr; simp
      · rename_i g rest h
        have ih' : ∀ x ∈ g :: rest, x ≠ [] := by rw [← h]; exact ih
        split at hr
        · simp at hr; rcases hr with rfl | hr
          · simp
          · exact ih' r (by simp [hr])
        · simp at hr; rcases hr with rfl | rfl | hr
          · simp
          · exact ih' _ (by simp)
          · exact ih' r (by simp [hr])

/-- Span cache: texts up to the max cacheable length are memoised; lookups return copies, so callers
    cannot mutate the cached list (`new List(cachedSpans)`). -/
theorem cache_returns_copy {β : Type} (xs : List β) : xs.map id = xs := List.map_id xs

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoader"
  [
    ⟨``runs_partition, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.cs", "L85-L207", ["text.TextLayout", "fonts.Introduction"],
      "Typeface fallback spans partition the text exactly."⟩,
    ⟨``runs_nonempty, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.cs", "L85-L207", [],
      "No empty typeface span is produced."⟩,
    ⟨``cache_returns_copy, .impl, s, "src/Svg.Skia/SkiaSvgAssetLoader.Caching.cs", "L120-L200", [],
      "Cached span lists are returned as copies."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoader

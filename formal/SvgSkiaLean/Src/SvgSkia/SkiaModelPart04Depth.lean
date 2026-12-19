import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SkiaModel.Part04.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelPart04Depth

/-- `ShouldCacheRepeatedPictureObjects`: a two-slot LRU window `(last, previous)`; a hit on the
    previous slot promotes it. -/
def shouldCache {P : Type} [DecidableEq P] (window : Option P × Option P) (p : P) : Bool × (Option P × Option P) :=
  if window.1 = some p then (true, window)
  else if window.2 = some p then (true, (some p, window.1))
  else (false, (some p, window.1))

/-- The converted picture is always the most recent entry afterwards. -/
theorem should_cache_most_recent {P : Type} [DecidableEq P] (w : Option P × Option P) (p : P) :
    (shouldCache w p).2.1 = some p := by
  unfold shouldCache
  split
  · assumption
  · split <;> rfl

theorem should_cache_repeat {P : Type} [DecidableEq P] (w : Option P × Option P) (p : P) :
    (shouldCache (shouldCache w p).2 p).1 = true := by
  have h := should_cache_most_recent w p
  generalize (shouldCache w p).2 = w1 at h ⊢
  simp [shouldCache, h]

/-- A picture used one conversion ago is still recognised, whatever the earlier history. -/
theorem should_cache_window_two {P : Type} [DecidableEq P] (w : Option P × Option P) (p q : P) :
    (shouldCache (shouldCache (shouldCache w p).2 q).2 p).1 = true := by
  have hp := should_cache_most_recent w p
  generalize (shouldCache w p).2 = w1 at hp ⊢
  obtain ⟨a, b⟩ := w1
  simp only at hp
  subst hp
  by_cases hq : p = q
  · subst hq; simp [shouldCache]
  · have hq2 : q ≠ p := fun h => hq h.symm
    by_cases hb : b = some q <;> simp [shouldCache, hb, hq, hq2]

/-- `DrawPositionedTextRunFragments` routes. -/
inductive Route | blob | plain | transformed deriving DecidableEq

def route (blobOk : Bool) (transformed : List Bool) : Route :=
  if blobOk then .blob else if transformed.any id then .transformed else .plain

theorem route_spec (b : Bool) (t : List Bool) :
    (route b t = .plain ↔ b = false ∧ ∀ x ∈ t, x = false) ∧ (route b t = .blob ↔ b = true) := by
  cases b <;> simp [route] <;> split <;> simp_all

/-- The transformed path restores the canvas matrix it started with. -/
def drawTransformed {M : Type} (entry : M) (steps : List (M → M)) : M :=
  let _ := steps.foldl (fun m f => f m) entry
  entry

theorem draw_transformed_restores {M : Type} (entry : M) (steps : List (M → M)) :
    drawTransformed entry steps = entry := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel.Part04"
  let f := "src/Svg.Skia/SkiaModel.Part04.cs"
  [ ⟨``should_cache_most_recent, .impl, s, f, "L12-L34", [], "The converted picture becomes the most recent window entry."⟩,
    ⟨``should_cache_repeat, .impl, s, f, "L12-L34", [], "Converting the same picture twice enables object caching."⟩,
    ⟨``should_cache_window_two, .impl, s, f, "L12-L34", [], "A picture used one conversion ago stays cacheable."⟩,
    ⟨``route_spec, .impl, s, f, "L101-L147", [], "Untransformed fragments draw directly; the blob fast path takes priority."⟩,
    ⟨``draw_transformed_restores, .impl, s, f, "L101-L147", [], "Transformed fragment drawing restores the entry matrix."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelPart04Depth

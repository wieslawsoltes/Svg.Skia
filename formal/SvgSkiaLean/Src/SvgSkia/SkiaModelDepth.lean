import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SkiaModel.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelDepth

/-- `ToSKImage`: colour-managed decode first, encoded-data decode as fallback. -/
theorem to_image_spec {I : Type} (managed : Option I) (fallback : I) :
    managed.getD fallback = (match managed with | some i => i | none => fallback) := by
  cases managed <;> rfl

/-- `ClearPositionedTextCache`: `(disposed, refs')`. -/
def clearCache {B : Type} (alive : B → Bool) (refs : List B) : List B × List B := (refs.filter alive, [])

theorem clear_cache_spec {B : Type} (alive : B → Bool) (refs : List B) :
    (clearCache alive refs).2 = [] ∧ ∀ b ∈ (clearCache alive refs).1, alive b = true ∧ b ∈ refs := by
  simp only [clearCache, List.mem_filter, true_and]
  intro b hb; exact ⟨hb.2, hb.1⟩

/-- `TrimPositionedTextCacheRefsIfNeeded`. -/
def trimRefs {B : Type} (threshold : Nat) (alive : B → Bool) (refs : List B) : List B :=
  if refs.length ≤ threshold then refs else refs.filter alive

theorem trim_refs_spec {B : Type} (t : Nat) (alive : B → Bool) (refs : List B) :
    (trimRefs t alive refs).length ≤ refs.length ∧
    (t < refs.length → ∀ b ∈ trimRefs t alive refs, alive b = true) ∧
    (refs.length ≤ t → trimRefs t alive refs = refs) := by
  unfold trimRefs
  split
  · rename_i h; exact ⟨Nat.le_refl _, fun h' => absurd h (by omega), fun _ => rfl⟩
  · rename_i h
    refine ⟨List.length_filter_le _ _, fun _ b hb => (List.mem_filter.1 hb).2, fun h' => absurd h' h⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let f := "src/Svg.Skia/SkiaModel.cs"
  [ ⟨``to_image_spec, .impl, s, f, "L154-L157", [], "Images use the colour-managed decode, else the encoded-data decode."⟩,
    ⟨``clear_cache_spec, .impl, s, f, "L451-L469", [], "Clearing disposes exactly the live cached blobs and drops every reference."⟩,
    ⟨``trim_refs_spec, .impl, s, f, "L471-L486", [], "Over the threshold, trimming keeps only live blob references."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelDepth

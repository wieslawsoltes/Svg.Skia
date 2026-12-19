/-!
  # SvgSkiaLean.Core.Models.Versioned

  Version-stamped mutable objects and version-validated caches, the pattern used by
  `SKPath`, `SKPaint`, `SKImage` (`_version++` in setters) and the native caches in
  `SkiaModel.Caching` (`ConditionalWeakTable<shim, entry{revision}>`).

  * Soundness: if every observable mutation bumps the version, a version-validated cache
    hit always equals a fresh conversion.
  * Hazard: a mutation that bypasses the setter (in-place array write) leaves the version
    unchanged, so a cache hit returns a stale conversion.
-/

namespace SvgSkiaLean.Core.Models.Versioned

/-- An object with observable content `σ` and a version counter. -/
structure Obj (σ : Type) where
  content : σ
  version : Nat

/-- Setter that bumps the version whenever it changes content (`if (x == value) return; ...; _version++`). -/
def Obj.set {σ : Type} [DecidableEq σ] (o : Obj σ) (v : σ) : Obj σ :=
  if o.content = v then o else ⟨v, o.version + 1⟩

/-- A version-validated cache entry for conversion `f`. -/
structure Entry (τ : Type) where
  version : Nat
  value : τ

def lookup {σ τ : Type} (f : σ → τ) (o : Obj σ) : Option (Entry τ) → τ × Entry τ
  | some e => if e.version = o.version then (e.value, e) else (f o.content, ⟨o.version, f o.content⟩)
  | none => (f o.content, ⟨o.version, f o.content⟩)

/-- The cache entry was filled from the content that had this version. -/
def Valid {σ τ : Type} (f : σ → τ) (o : Obj σ) (e : Entry τ) : Prop :=
  e.version = o.version → e.value = f o.content

theorem lookup_sound {σ τ : Type} (f : σ → τ) (o : Obj σ) (e : Option (Entry τ))
    (h : ∀ x, e = some x → Valid f o x) :
    (lookup f o e).1 = f o.content ∧ Valid f o (lookup f o e).2 := by
  cases e with
  | none => exact ⟨rfl, fun _ => rfl⟩
  | some x =>
      simp only [lookup]
      split
      · rename_i hv; exact ⟨h x rfl hv, h x rfl⟩
      · exact ⟨rfl, fun _ => rfl⟩

/-- Setters preserve validity of any entry: content changes always bump the version. -/
theorem set_preserves_valid {σ τ : Type} [DecidableEq σ] (f : σ → τ) (o : Obj σ) (v : σ)
    (e : Entry τ) (h : Valid f o e) (hle : e.version ≤ o.version) : Valid f (o.set v) e := by
  unfold Obj.set; split
  · exact h
  · intro hv; simp at hv; omega

/-- Hazard: an in-place mutation (content changes, version does not) makes a valid entry stale. -/
theorem in_place_mutation_stale {σ τ : Type} (f : σ → τ) (o : Obj σ) (v : σ) (hf : f v ≠ f o.content) :
    let o' : Obj σ := ⟨v, o.version⟩
    let e : Entry τ := ⟨o.version, f o.content⟩
    (lookup f o' (some e)).1 ≠ f o'.content := by
  simp [lookup]; exact fun h => hf h.symm

end SvgSkiaLean.Core.Models.Versioned

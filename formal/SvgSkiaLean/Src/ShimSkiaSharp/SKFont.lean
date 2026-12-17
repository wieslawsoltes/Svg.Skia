import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Versioned

/-!
  # src/ShimSkiaSharp/SKFont.cs — version-stamped mutable object (`_version++` on change).
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKFont

open SvgSkiaLean.Core.Models.Versioned

/-- Every property setter of `SKFont` compares with the current value and bumps `_version`
    only on change, so version-validated native caches stay sound. -/
theorem setter_cache_sound {σ τ : Type} [DecidableEq σ] (f : σ → τ) (o : Obj σ) (v : σ)
    (e : Entry τ) (h : Valid f o e) (hle : e.version ≤ o.version) : Valid f (o.set v) e :=
  set_preserves_valid f o v e h hle

/-- Setting an equal value is a no-op (no spurious cache invalidation). -/
theorem setter_same_value_noop {σ : Type} [DecidableEq σ] (o : Obj σ) : o.set o.content = o := by
  simp [Obj.set]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKFont"
  [
    ⟨``setter_cache_sound, .impl, s, "src/ShimSkiaSharp/SKFont.cs", "L16-L120", [],
      "SKFont setters bump _version on every content change."⟩,
    ⟨``setter_same_value_noop, .perf, s, "src/ShimSkiaSharp/SKFont.cs", "L16-L120", [],
      "SKFont setters skip version bumps for unchanged values."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKFont

import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SkiaSvgAssetLoader.Caching.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderCachingDepth

/-- `PaintSignature`: optional values are captured with a presence flag and a default. -/
def optSig {C : Type} (v : Option C) (dflt : C) : Bool × C :=
  match v with
  | some x => (true, x)
  | none => (false, dflt)

/-- The paint cache key never conflates "no colour/typeface" with the default value, nor two
    different values. -/
theorem opt_sig_injective {C : Type} (a b : Option C) (d : C) (h : optSig a d = optSig b d) : a = b := by
  cases a <;> cases b <;> simp_all [optSig]

theorem opt_sig_flag {C : Type} (a : Option C) (d : C) : (optSig a d).1 = a.isSome := by
  cases a <;> rfl

/-- `CachedSkPaint.Dispose`: only a live native paint is disposed; a second call is a no-op. -/
def disposePaint (alive : Bool) : Bool × Bool := (alive, false)

theorem dispose_paint_once (alive : Bool) :
    (disposePaint alive).1 = alive ∧ (disposePaint (disposePaint alive).2).1 = false := by
  simp [disposePaint]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoader.Caching"
  let f := "src/Svg.Skia/SkiaSvgAssetLoader.Caching.cs"
  [ ⟨``opt_sig_injective, .impl, s, f, "L213-L259", [], "Paint signatures distinguish missing colours/typefaces from defaults and from each other."⟩,
    ⟨``opt_sig_flag, .impl, s, f, "L213-L259", [], "HasColor/HasTypeface record presence exactly."⟩,
    ⟨``dispose_paint_once, .impl, s, f, "L373-L379", [], "Cached native paints are disposed at most once."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderCachingDepth

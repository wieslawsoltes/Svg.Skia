import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SkiaSvgAssetLoader.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderDepth

/-- `ClearPaintCache`: `(disposed, refs')`. -/
def clearPaints {P : Type} (alive : P → Bool) (refs : List P) : List P × List P := (refs.filter alive, [])

theorem clear_paints_spec {P : Type} (alive : P → Bool) (refs : List P) :
    (clearPaints alive refs).2 = [] ∧ ∀ p ∈ (clearPaints alive refs).1, alive p = true := by
  simp only [clearPaints, List.mem_filter, true_and]
  intro p hp; exact hp.2

/-- `NormalizeFontLanguage` on the trimmed value. -/
def normalizeLanguage (trimmed : List Char) (blank : Bool) : Option (List Char) :=
  if blank then none else some (trimmed.map fun c => if c = '_' then '-' else c)

theorem normalize_language_spec (t : List Char) (blank : Bool) :
    (normalizeLanguage t blank = none ↔ blank = true) ∧
    ∀ r, normalizeLanguage t blank = some r → '_' ∉ r := by
  refine ⟨by cases blank <;> simp [normalizeLanguage], ?_⟩
  intro r h
  cases blank <;> simp [normalizeLanguage] at h
  subst h
  simp only [List.mem_map, not_exists, not_and]
  intro c _ hc
  by_cases h : c = '_' <;> simp [h] at hc <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoader"
  let f := "src/Svg.Skia/SkiaSvgAssetLoader.cs"
  [ ⟨``clear_paints_spec, .impl, s, f, "L480-L495", [], "Clearing the paint cache disposes live paints and drops every reference."⟩,
    ⟨``normalize_language_spec, .impl, s, f, "L618-L623", [], "Blank languages normalize to null; others use '-' separators only."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderDepth

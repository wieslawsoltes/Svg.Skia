import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SkiaModel.Caching.Part02.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelCachingPart02Depth

inductive Effect | dash (intervals : Option (List Nat)) (phase : Nat) | other

/-- `TryGetPathEffectRevision` hash input (`none` = not cacheable). -/
def effectWords (e : Option Effect) (onStack : Bool) : Option (List Nat) :=
  match e with
  | none => some []
  | some (.dash iv ph) =>
    if onStack then none
    else some ((match iv with | none => [0] | some vs => vs.length :: vs) ++ [ph])
  | some .other => none

theorem effect_words_spec (s : Bool) :
    (effectWords none s = some []) ∧ (effectWords (some .other) s = none) ∧
    (∀ iv ph, effectWords (some (.dash iv ph)) true = none) := by
  simp [effectWords]

/-- Distinct dash phases give distinct revision inputs. -/
theorem effect_words_phase_sensitive (iv : Option (List Nat)) (p q : Nat) (h : p ≠ q) :
    effectWords (some (.dash iv p)) false ≠ effectWords (some (.dash iv q)) false := by
  simp [effectWords, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel.Caching.Part02"
  let f := "src/Svg.Skia/SkiaModel.Caching.Part02.cs"
  [ ⟨``effect_words_spec, .impl, s, f, "L13-L50", [], "Only dash effects are cacheable; null hashes to nothing; cycles abort."⟩,
    ⟨``effect_words_phase_sensitive, .impl, s, f, "L13-L50", [], "The dash phase is part of the revision input."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelCachingPart02Depth

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs — quantified laws

  Simple natural advance cache lookup and trimming.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart39Depth

def find {K V : Type} [DecidableEq K] : List (K × V) → K → Option V
  | [], _ => none
  | (k, v) :: rest, q => if k = q then some v else find rest q

/-- `TryGetCachedSimpleNaturalCodepointAdvances`. -/
def cachedSimpleAdvances {K : Type} [DecidableEq K] (cache : List (K × List Int)) (k : K) : Bool × List Int :=
  match find cache k with
  | some a => (true, a)
  | none => (false, [])

theorem cached_simple_advances_lookup {K : Type} [DecidableEq K] (cache : List (K × List Int)) (k : K) :
    ((cachedSimpleAdvances cache k).1 = true ↔ (find cache k).isSome = true) ∧
    ((cachedSimpleAdvances cache k).2 = (find cache k).getD []) := by
  unfold cachedSimpleAdvances; split <;> simp_all

def trim {E : Type} (limit : Nat) (cache : List E) : List E := if cache.length > limit then [] else cache

/-- `TrimSimpleNaturalTextAdvanceCacheIfNeeded` (`SimpleNaturalTextAdvanceCacheLimit = 4096`). -/
theorem trim_simple_natural_text_cache_bounded {E : Type} (cache : List E) :
    (trim 4096 cache).length ≤ 4096 ∧ (cache.length ≤ 4096 → trim 4096 cache = cache) := by
  unfold trim; split <;> simp_all <;> omega

/-- `TrimSimpleNaturalCodepointAdvanceCacheIfNeeded` (`SimpleNaturalCodepointAdvanceCacheLimit = 2048`). -/
theorem trim_simple_natural_codepoint_cache_bounded {E : Type} (cache : List E) :
    (trim 2048 cache).length ≤ 2048 ∧ (cache.length ≤ 2048 → trim 2048 cache = cache) ∧
    (2048 < cache.length → trim 2048 cache = []) := by
  unfold trim; split <;> simp_all <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part39"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part39.cs"
  [ ⟨``cached_simple_advances_lookup, .impl, s, f, "L334-L346", [], "Simple natural advance lookups hit exactly for cached keys and return their advances."⟩,
    ⟨``trim_simple_natural_text_cache_bounded, .impl, s, f, "L559-L565", [], "The simple natural text advance cache stays within 4096 entries."⟩,
    ⟨``trim_simple_natural_codepoint_cache_bounded, .impl, s, f, "L567-L573", [], "The simple natural codepoint advance cache is cleared only past 2048 entries."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart39Depth

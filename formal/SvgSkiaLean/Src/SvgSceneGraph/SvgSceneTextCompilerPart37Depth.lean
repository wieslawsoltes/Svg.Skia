import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part37.cs — quantified laws

  Natural codepoint advance cache lookup.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart37Depth

def find {K V : Type} [DecidableEq K] : List (K × V) → K → Option V
  | [], _ => none
  | (k, v) :: rest, q => if k = q then some v else find rest q

/-- `TryGetCachedNaturalCodepointAdvances`: `(hit, advances)`; a miss yields no advances. -/
def cachedNaturalAdvances {K : Type} [DecidableEq K] (cache : List (K × List Int)) (k : K) : Bool × List Int :=
  match find cache k with
  | some a => (true, a)
  | none => (false, [])

/-- A hit returns exactly the cached advances; a miss returns an empty array; and the most
    recently stored entry for a key is the one returned. -/
theorem cached_natural_advances_lookup {K : Type} [DecidableEq K] (cache : List (K × List Int)) (k : K)
    (a : List Int) :
    ((cachedNaturalAdvances cache k).1 = false → (cachedNaturalAdvances cache k).2 = []) ∧
    (find cache k = some a → cachedNaturalAdvances cache k = (true, a)) ∧
    cachedNaturalAdvances ((k, a) :: cache) k = (true, a) := by
  refine ⟨?_, fun h => by simp [cachedNaturalAdvances, h], by simp [cachedNaturalAdvances, find]⟩
  unfold cachedNaturalAdvances; split <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part37"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part37.cs"
  [ ⟨``cached_natural_advances_lookup, .impl, s, f, "L336-L348", [], "Natural codepoint advance lookups return the cached advances or an empty array."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart37Depth

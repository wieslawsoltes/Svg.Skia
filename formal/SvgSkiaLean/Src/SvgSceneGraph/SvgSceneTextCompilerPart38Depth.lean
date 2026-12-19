import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part38.cs — quantified laws

  Sampled prefix validation and bounded advance caches.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart38Depth

/-- `ShouldValidatePrefixAtIndex`. -/
def shouldValidate (index count firstWs lastWs : Nat) : Bool :=
  if count ≤ 8 then true
  else index == 0 || index == 1 || index == count / 2 || index == count - 2 || index == count - 1 ||
    index == firstWs || index == lastWs

/-- Short texts validate every prefix; longer texts validate only the two ends, the middle,
    and the first/last whitespace positions (at most seven sample points), always including
    the first and the last index. -/
theorem should_validate_samples (index count firstWs lastWs : Nat) :
    (count ≤ 8 → shouldValidate index count firstWs lastWs = true) ∧
    (8 < count → shouldValidate index count firstWs lastWs = true →
      index ∈ [0, 1, count / 2, count - 2, count - 1, firstWs, lastWs]) ∧
    shouldValidate 0 count firstWs lastWs = true ∧ shouldValidate (count - 1) count firstWs lastWs = true := by
  refine ⟨fun h => by simp [shouldValidate, h], fun h1 h2 => ?_, ?_, ?_⟩
  · have : ¬ count ≤ 8 := by omega
    simp only [shouldValidate, this, ↓reduceIte, Bool.or_eq_true, beq_iff_eq] at h2
    simp only [List.mem_cons, List.not_mem_nil, or_false]
    omega
  · unfold shouldValidate; split <;> simp
  · unfold shouldValidate; split <;> simp

/-- Clear-on-overflow cache trimming. -/
def trim {E : Type} (limit : Nat) (cache : List E) : List E := if cache.length > limit then [] else cache

/-- `TrimSimpleCodepointAdvanceCacheIfNeeded` (`SimpleCodepointAdvanceCacheLimit = 4096`). -/
theorem trim_simple_codepoint_cache_bounded {E : Type} (cache : List E) :
    (trim 4096 cache).length ≤ 4096 ∧ (cache.length ≤ 4096 → trim 4096 cache = cache) ∧
    (4096 < cache.length → trim 4096 cache = []) := by
  unfold trim; split <;> simp_all <;> omega

/-- `TrimNaturalCodepointAdvanceCacheIfNeeded` (`NaturalCodepointAdvanceCacheLimit = 1024`). -/
theorem trim_natural_codepoint_cache_bounded {E : Type} (cache : List E) :
    (trim 1024 cache).length ≤ 1024 ∧ (cache.length ≤ 1024 → trim 1024 cache = cache) ∧
    (1024 < cache.length → trim 1024 cache = []) := by
  unfold trim; split <;> simp_all <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part38"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part38.cs"
  [ ⟨``should_validate_samples, .impl, s, f, "L185-L203", [], "Long texts validate only sampled prefixes, always including both ends."⟩,
    ⟨``trim_simple_codepoint_cache_bounded, .impl, s, f, "L411-L417", [], "The simple codepoint advance cache is cleared only past 4096 entries."⟩,
    ⟨``trim_natural_codepoint_cache_bounded, .impl, s, f, "L419-L425", [], "The natural codepoint advance cache is cleared only past 1024 entries."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart38Depth

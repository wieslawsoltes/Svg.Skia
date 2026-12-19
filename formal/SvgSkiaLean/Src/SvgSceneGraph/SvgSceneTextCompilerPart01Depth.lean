import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part01.cs — quantified laws

  The bounded fallback-codepoint cache.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart01Depth

def find {K V : Type} [DecidableEq K] : List (K × V) → K → Option V
  | [], _ => none
  | (k, v) :: rest, q => if k = q then some v else find rest q

def Consistent {K V : Type} (f : K → V) (cache : List (K × V)) : Prop := ∀ p ∈ cache, p.2 = f p.1

theorem find_consistent {K V : Type} [DecidableEq K] (f : K → V) (cache : List (K × V)) (k : K) (v : V)
    (hc : Consistent f cache) (h : find cache k = some v) : v = f k := by
  induction cache with
  | nil => simp [find] at h
  | cons p rest ih =>
    obtain ⟨k', v'⟩ := p
    simp only [find] at h
    split at h
    · rename_i he; subst he
      simp only [Option.some.injEq] at h; subst h
      exact hc (k', v') (by simp)
    · exact ih (fun q hq => hc q (by simp [hq])) h

/-- `FallbackCodepointResolver.Resolve`: a miss stores the result; exceeding the limit clears the
    cache down to the new entry. -/
def resolve {K V : Type} [DecidableEq K] (f : K → V) (limit : Nat) (cache : List (K × V)) (k : K) :
    V × List (K × V) :=
  match find cache k with
  | some v => (v, cache)
  | none =>
    let c := (k, f k) :: cache.filter (fun p => p.1 ≠ k)
    if c.length > limit then (f k, [(k, f k)]) else (f k, c)

/-- With a consistent cache the resolver returns the uncached answer, keeps the cache
    consistent and within its limit, and the key is cached afterwards. -/
theorem resolve_bounded_transparent {K V : Type} [DecidableEq K] (f : K → V) (limit : Nat)
    (cache : List (K × V)) (k : K) (hc : Consistent f cache) (hl : cache.length ≤ limit) (h1 : 1 ≤ limit) :
    (resolve f limit cache k).1 = f k ∧ Consistent f (resolve f limit cache k).2 ∧
    (resolve f limit cache k).2.length ≤ limit ∧ find (resolve f limit cache k).2 k = some (f k) := by
  unfold resolve
  split
  · rename_i v hv
    have := find_consistent f cache k v hc hv
    subst this
    exact ⟨rfl, hc, hl, hv⟩
  · have hc' : Consistent f ((k, f k) :: cache.filter (fun p => p.1 ≠ k)) := by
      intro p hp
      rcases List.mem_cons.mp hp with rfl | hp
      · rfl
      · exact hc p (List.mem_filter.mp hp).1
    dsimp only
    split
    · refine ⟨rfl, ?_, by simpa using h1, by simp [find]⟩
      intro p hp; simp at hp; subst hp; rfl
    · rename_i hle
      simp only [gt_iff_lt, Nat.not_lt] at hle
      exact ⟨rfl, hc', hle, by simp [find]⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part01"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part01.cs"
  [ ⟨``resolve_bounded_transparent, .impl, s, f, "L514-L541", [], "The fallback codepoint cache returns uncached answers and stays within its limit."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart01Depth

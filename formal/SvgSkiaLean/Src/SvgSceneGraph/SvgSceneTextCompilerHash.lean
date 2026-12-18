import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — text-path cache key hashing.

  `CombineHash(hash, value) = unchecked((hash * 397) ^ value)` on 32-bit integers, seeded
  with 17 in `CreateHashCode`. Modelled on `BitVec 32`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerHash

def combine (h v : BitVec 32) : BitVec 32 := (h * 397) ^^^ v

def hashAll (vs : List (BitVec 32)) : BitVec 32 := vs.foldl combine 17

/-- For a fixed prefix hash, the next field is recovered exactly: no two values collide. -/
theorem combine_injective_in_value (h v1 v2 : BitVec 32) (e : combine h v1 = combine h v2) : v1 = v2 := by
  unfold combine at e
  have := congrArg (fun x => (h * 397) ^^^ x) e
  simpa [← BitVec.xor_assoc, BitVec.xor_self, BitVec.zero_xor] using this

theorem empty_hash_is_seed : hashAll [] = 17 := rfl

/-- Field order matters: swapping two fields changes the hash (witness). -/
theorem order_sensitive : hashAll [1, 2] ≠ hashAll [2, 1] := by decide

/-- Changing only the last field always changes the hash. -/
theorem last_field_changes_hash (vs : List (BitVec 32)) (a b : BitVec 32) (h : a ≠ b) :
    hashAll (vs ++ [a]) ≠ hashAll (vs ++ [b]) := by
  intro e
  simp only [hashAll, List.foldl_append, List.foldl_cons, List.foldl_nil] at e
  exact h (combine_injective_in_value _ _ _ e)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [
    ⟨``combine_injective_in_value, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part34.cs", "L299-L305", [],
      "CombineHash is injective in the combined value."⟩,
    ⟨``empty_hash_is_seed, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part01.cs", "L277-L300", [],
      "Hashing starts from the seed 17."⟩,
    ⟨``order_sensitive, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part34.cs", "L299-L305", [],
      "CombineHash is order sensitive."⟩,
    ⟨``last_field_changes_hash, .perf, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part01.cs", "L277-L300", [],
      "Keys differing only in their last field never collide."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerHash

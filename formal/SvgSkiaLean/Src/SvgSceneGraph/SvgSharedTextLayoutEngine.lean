import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSharedTextLayoutEngine.cs — run lookup by binary search.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSharedTextLayoutEngine

/-- The binary search only returns `mid` when `c < ends[mid] ∧ (mid = 0 ∨ ends[mid-1] ≤ c)`.
    For strictly increasing run ends that index is unique, so any returned index is correct. -/
def isRunOf (ends : List Nat) (c i : Nat) : Prop :=
  ∃ h : i < ends.length, c < ends[i] ∧ (i = 0 ∨ ∃ h' : i - 1 < ends.length, ends[i - 1] ≤ c)

theorem run_index_unique (ends : List Nat) (hs : ends.Pairwise (· < ·)) (c i j : Nat)
    (hi : isRunOf ends c i) (hj : isRunOf ends c j) : i = j := by
  obtain ⟨hil, hci, hi0⟩ := hi
  obtain ⟨hjl, hcj, hj0⟩ := hj
  have mono : ∀ a b (ha : a < ends.length) (hb : b < ends.length), a < b → ends[a] < ends[b] := by
    intro a b ha hb hab
    exact List.pairwise_iff_getElem.mp hs a b ha hb hab
  rcases Nat.lt_trichotomy i j with h | h | h
  · rcases hj0 with rfl | ⟨hl, hle⟩
    · omega
    · have : i ≤ j - 1 := by omega
      rcases Nat.lt_or_eq_of_le this with h2 | h2
      · have := mono i (j - 1) hil hl h2; omega
      · subst h2; omega
  · exact h
  · rcases hi0 with rfl | ⟨hl, hle⟩
    · omega
    · have : j ≤ i - 1 := by omega
      rcases Nat.lt_or_eq_of_le this with h2 | h2
      · have := mono j (i - 1) hjl hl h2; omega
      · subst h2; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSharedTextLayoutEngine"
  [
    ⟨``run_index_unique, .impl, s, "src/Svg.SceneGraph/SvgSharedTextLayoutEngine.cs", "L387-L409", ["text.TextLayout"],
      "Run lookup acceptance condition identifies a unique run for sorted run ends."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSharedTextLayoutEngine

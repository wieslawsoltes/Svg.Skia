import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.cs — `TryReadNextCodepoint` / `SplitCodepoints`

  SVG 1.1 §10.2: a "character" is an XML character, i.e. a Unicode scalar value. Per-character
  attributes (`x`, `y`, `dx`, `dy`, `rotate`) and layout index the text by
  `SplitCodepoints`, which reads one UTF-16 code unit, or a high surrogate followed by a low
  surrogate as one character (`TryReadNextCodepoint`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCodepoints

/-- UTF-16 code units, classified. -/
inductive Unit | high (n : Nat) | low (n : Nat) | other (n : Nat)
  deriving DecidableEq, Repr

/-- `SplitCodepointsUncached` via `TryReadNextCodepoint`. -/
def split : List Unit → List (List Unit)
  | [] => []
  | .high h :: .low l :: rest => [.high h, .low l] :: split rest
  | u :: rest => [u] :: split rest

/-- Characters are a partition of the code units: nothing is lost, duplicated or reordered. -/
theorem split_flatten (us : List Unit) : (split us).flatten = us := by
  induction us using split.induct <;> simp_all [split]

/-- Every character is one XML character: a single code unit or one surrogate pair. -/
theorem split_pieces (us : List Unit) :
    ∀ p ∈ split us, (∃ u, p = [u]) ∨ (∃ h l, p = [.high h, .low l]) := by
  induction us using split.induct with
  | case1 => simp [split]
  | case2 h l rest ih =>
    intro p hp; simp only [split, List.mem_cons] at hp
    rcases hp with rfl | hp
    · exact Or.inr ⟨h, l, rfl⟩
    · exact ih p hp
  | case3 u rest hne ih =>
    intro p hp
    rw [split.eq_3 u rest hne] at hp
    simp only [List.mem_cons] at hp
    rcases hp with rfl | hp
    · exact Or.inl ⟨u, rfl⟩
    · exact ih p hp

/-- A supplementary-plane character counts once, not as two characters. -/
theorem surrogate_pair_is_one_character (h l : Nat) :
    (split [.high h, .low l, .other 65]).length = 2 := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  [ ⟨``split_flatten, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part13.cs", "L513-L535", ["text.CharactersAndGlyphs#2"],
      "Splitting text into characters loses, duplicates or reorders no code unit."⟩,
    ⟨``split_pieces, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part13.cs", "L513-L535", ["text.CharactersAndGlyphs#2"],
      "Each character is one code unit or one surrogate pair (one Unicode scalar)."⟩,
    ⟨``surrogate_pair_is_one_character, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Part13.cs", "L528-L531", ["text.CharactersAndGlyphs"],
      "A surrogate pair is counted as a single character."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCodepoints

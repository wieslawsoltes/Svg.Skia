import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCodepointScalars

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part37.cs — code point predicates, general theorems

  `SvgSceneTextCompilerCodepointScalars.lean` models the code point tests with worked examples.
  These theorems hold for every input:

  * `IsCursiveTrackingCodepoint` / `IsEmojiPresentationCodepoint` hold exactly for a decoded scalar
    in their ranges, and never for the empty code point;
  * `IsRightToLeftWritingModeValue` holds exactly for `rl` and `rl-tb`;
  * `IsWhitespaceOnlyText` holds exactly for non-empty all-white-space text;
  * `TrimSplitCodepointCacheIfNeeded` keeps a cache within its limit and leaves a small one alone.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCodepointGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCodepointScalars

/-- `IsCursiveTrackingCodepoint` holds exactly for a decoded cursive scalar. -/
theorem cursive_codepoint_iff (sc : Option Nat) : cursiveCodepoint sc = true ↔ ∃ s, sc = some s ∧ cursive s = true := by
  cases sc <;> simp [cursiveCodepoint]

/-- `IsEmojiPresentationCodepoint` holds exactly for a decoded scalar in the emoji ranges. -/
theorem emoji_codepoint_iff (sc : Option Nat) :
    emojiCodepoint sc = true ↔ ∃ s, sc = some s ∧ ((0x1F000 ≤ s ∧ s ≤ 0x1FAFF) ∨ (0x2600 ≤ s ∧ s ≤ 0x27BF)) := by
  cases sc <;> simp [emojiCodepoint, emoji]

/-- A code point is never both an emoji and cursive. -/
theorem emoji_cursive_codepoint_disjoint (sc : Option Nat) :
    ¬ (emojiCodepoint sc = true ∧ cursiveCodepoint sc = true) := by
  cases sc with
  | none => simp [emojiCodepoint]
  | some s => exact emoji_cursive_disjoint s

/-- `IsRightToLeftWritingModeValue` holds exactly for `rl` and `rl-tb`. -/
theorem rtl_writing_mode_iff (v : Option String) : rtlWritingMode v = true ↔ v = some "rl" ∨ v = some "rl-tb" := by
  simp [rtlWritingMode]

/-- `IsWhitespaceOnlyText` holds exactly for non-empty all-white-space text. -/
theorem whitespace_only_iff (t : List Char) :
    whitespaceOnly t = true ↔ t ≠ [] ∧ ∀ c ∈ t, c.isWhitespace = true := by
  simp [whitespaceOnly, and_comm]

/-- Trimming leaves a cache within its limit untouched. -/
theorem trim_cache_small {E : Type} (c : List E) (n : Nat) (h : c.length ≤ n) : trimCache c n = c := by
  simp [trimCache]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part37.cs"
  [ ⟨``cursive_codepoint_iff, .impl, s, f, "L21-L30", ["property.letter-spacing"],
      "IsCursiveTrackingCodepoint holds exactly for a decoded cursive scalar."⟩,
    ⟨``emoji_codepoint_iff, .impl, s, f, "L49-L58", [], "IsEmojiPresentationCodepoint holds exactly in the emoji ranges."⟩,
    ⟨``emoji_cursive_codepoint_disjoint, .impl, s, f, "L49-L58", [], "No code point is both emoji and cursive."⟩,
    ⟨``rtl_writing_mode_iff, .impl, s, f, "L90-L100", ["property.writing-mode"], "Exactly rl and rl-tb are right-to-left writing modes."⟩,
    ⟨``whitespace_only_iff, .impl, s, f, "L107-L118", ["text.WhiteSpace"], "Whitespace-only text is non-empty and all white space."⟩,
    ⟨``trim_cache_small, .impl, s, f, "L164-L170", [], "A cache within its limit is not trimmed."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCodepointGeneral

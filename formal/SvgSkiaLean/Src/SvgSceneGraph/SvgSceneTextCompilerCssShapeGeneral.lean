import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCssShapeReferences
import SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextOverflow

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part25.cs — CSS position keywords and text-overflow markers,
  # general theorems

  The CSS shape and text-overflow models give worked examples. These theorems hold for every token
  and value:

  * position keywords: `top`/`bottom` are vertical, `left`/`right` horizontal, never both; every
    vertical or horizontal keyword is a position keyword, and lengths and percentages are not;
    a pair is swapped exactly when it starts vertical or ends horizontal (with keywords);
  * `text-overflow` markers: blank and `clip` give none, `ellipsis` gives U+2026, and every quoted
    string is unquoted to its content.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCssShapeGeneral

open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCssShapeReferences
open SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerTextOverflow

/-- No keyword is both vertical and horizontal. -/
theorem vertical_horizontal_disjoint (t : Tok) : ¬ (isVertical t = true ∧ isHorizontal t = true) := by
  cases t <;> simp [isVertical, isHorizontal]

/-- `top`/`bottom` are exactly the vertical keywords. -/
theorem is_vertical_iff (t : Tok) : isVertical t = true ↔ t = .top ∨ t = .bottom := by
  cases t <;> simp [isVertical]

/-- `left`/`right` are exactly the horizontal keywords. -/
theorem is_horizontal_iff (t : Tok) : isHorizontal t = true ↔ t = .left ∨ t = .right := by
  cases t <;> simp [isHorizontal]

/-- The position keywords are exactly `center` and the vertical and horizontal keywords; lengths
  and percentages are not keywords. -/
theorem is_keyword_iff (t : Tok) :
    isKeyword t = true ↔ t = .center ∨ isVertical t = true ∨ isHorizontal t = true := by
  cases t <;> simp [isKeyword, isVertical, isHorizontal]

/-- A pair is swapped exactly when it starts with a vertical keyword or ends with a horizontal one. -/
theorem swap_pair_iff (a b : Tok) :
    swapPair a b = true ↔ (isVertical a = true ∧ isKeyword b = true) ∨ (isHorizontal b = true ∧ isKeyword a = true) := by
  simp [swapPair]

/-- A length or percentage never makes a pair swap with it in second place. -/
theorem swap_pair_length (a : Tok) (v : Rat) : swapPair a (.length v) = false ∧ swapPair a (.percent v) = false := by
  cases a <;> simp [swapPair, isVertical, isHorizontal, isKeyword]

/-- A blank `text-overflow` value has no marker. -/
theorem marker_blank (t : List Char) (h : t.all Char.isWhitespace = true) : marker (some t) = none := by
  simp [marker, h]

/-- Every double-quoted string is used as the marker, unquoted. -/
theorem marker_quoted (s : List Char) : marker (some ('"' :: s ++ ['"'])) = some s := by
  unfold marker
  simp
  simpa using unquote_round_trip s

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part25.cs"
  [ ⟨``swap_pair_iff, .impl, s, f, "L236-L240", [],
      "A keyword pair is swapped exactly when it starts vertical or ends horizontal."⟩,
    ⟨``swap_pair_length, .impl, s, f, "L236-L240", [],
      "A length or percentage in second place never swaps the pair."⟩,
    ⟨``is_vertical_iff, .impl, s, f, "L242-L246", [], "top and bottom are exactly the vertical keywords."⟩,
    ⟨``vertical_horizontal_disjoint, .impl, s, f, "L242-L246", [], "No keyword is both vertical and horizontal."⟩,
    ⟨``is_horizontal_iff, .impl, s, f, "L248-L252", [], "left and right are exactly the horizontal keywords."⟩,
    ⟨``is_keyword_iff, .impl, s, f, "L254-L259", [], "Position keywords are center and the side keywords."⟩,
    ⟨``marker_blank, .impl, s, f, "L471-L489", [], "A blank text-overflow value has no marker."⟩,
    ⟨``marker_quoted, .impl, s, f, "L471-L489", [], "Every quoted text-overflow string becomes the marker."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerCssShapeGeneral

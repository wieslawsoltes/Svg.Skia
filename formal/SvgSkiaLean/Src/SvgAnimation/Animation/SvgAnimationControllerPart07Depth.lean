import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Animation/Animation/SvgAnimationController.Part07.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart07Depth

def isSpace (c : Char) : Bool := c == ' ' || c == '\t' || c == '\n' || c == '\r'

/-- `TryGetTrimmedString`. -/
def trim (cs : List Char) : List Char := ((cs.dropWhile isSpace).reverse.dropWhile isSpace).reverse

/-- `IsColorKeyword` on case-folded input: `currentColor` or `inherit` after trimming. -/
def isColorKeyword (folded : List Char) : Bool :=
  trim folded == "currentcolor".toList || trim folded == "inherit".toList

/-- Leading white space never changes the classification. -/
theorem color_keyword_ignores_leading_space (c : Char) (cs : List Char) (h : isSpace c = true) :
    isColorKeyword (c :: cs) = isColorKeyword cs := by
  simp [isColorKeyword, trim, h]

theorem color_keyword_iff (cs : List Char) :
    isColorKeyword cs = true ↔ trim cs = "currentcolor".toList ∨ trim cs = "inherit".toList := by
  simp [isColorKeyword]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part07.cs"
  [ ⟨``color_keyword_ignores_leading_space, .impl, s, f, "L384-L389", [], "Colour keywords are recognised after trimming white space."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart07Depth

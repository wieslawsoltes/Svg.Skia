import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/TransformsService.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.TransformsServiceDepth

/-- `TryGetTransformOriginKeywordUnit` on the case-folded token: a percentage, with `left`/`right`
    only on the horizontal axis and `top`/`bottom` only on the vertical axis. -/
def originKeyword (folded : String) (horizontal : Bool) : Option Nat :=
  if folded == "center" then some 50
  else if horizontal then
    (if folded == "left" then some 0 else if folded == "right" then some 100 else none)
  else
    (if folded == "top" then some 0 else if folded == "bottom" then some 100 else none)

theorem origin_keyword_axes (h : Bool) :
    originKeyword "center" h = some 50 ∧
    originKeyword "top" true = none ∧ originKeyword "bottom" true = none ∧
    originKeyword "left" false = none ∧ originKeyword "right" false = none := by
  cases h <;> decide

theorem origin_keyword_range (folded : String) (h : Bool) (p : Nat) (hp : originKeyword folded h = some p) :
    p = 0 ∨ p = 50 ∨ p = 100 := by
  unfold originKeyword at hp
  repeat' split at hp
  all_goals simp_all

/-- `IsVerticalOriginKeyword`. -/
def isVerticalKeyword (folded : String) : Bool := folded == "top" || folded == "bottom"

theorem vertical_keyword_iff (folded : String) :
    isVerticalKeyword folded = true ↔ folded = "top" ∨ folded = "bottom" := by
  simp [isVerticalKeyword]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/TransformsService"
  let f := "src/Svg.Model/Services/TransformsService.cs"
  [ ⟨``origin_keyword_range, .impl, s, f, "L371-L410", [], "Transform-origin keywords map to 0%, 50% or 100% on their own axis only."⟩,
    ⟨``vertical_keyword_iff, .impl, s, f, "L412-L416", [], "top and bottom are the vertical origin keywords."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.TransformsServiceDepth

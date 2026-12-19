import SvgSkiaLean.Core.LawEntry

/-! # src/ShimSkiaSharp/SKRect.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKRectDepth

/-- `SKRect.IsEmpty` compares with `default`: all four edges must be zero. A zero-area rectangle
    elsewhere is not "empty" in this sense. -/
def isEmpty (l t r b : Rat) : Bool := l == 0 && t == 0 && r == 0 && b == 0

theorem is_empty_iff (l t r b : Rat) :
    isEmpty l t r b = true ↔ l = 0 ∧ t = 0 ∧ r = 0 ∧ b = 0 := by
  simp [isEmpty, and_assoc]

theorem zero_area_elsewhere_not_empty (x y : Rat) (h : x ≠ 0) : isEmpty x y x y = false := by
  simp [isEmpty, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKRect"
  let f := "src/ShimSkiaSharp/SKRect.cs"
  [ ⟨``is_empty_iff, .impl, s, f, "L27-L27", [], "IsEmpty holds exactly for the all-zero rectangle (default)."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKRectDepth

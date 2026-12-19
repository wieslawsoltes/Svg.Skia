import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/SvgGeometryService.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgGeometryServiceDepth

inductive FillRule | nonZero | evenOdd | other deriving DecidableEq
inductive FillType | winding | evenOdd deriving DecidableEq

/-- `GetFillType`: only `evenodd` maps to the even-odd fill type. -/
def fillType (r : FillRule) : FillType := if r = .evenOdd then .evenOdd else .winding

theorem fill_type_spec (r : FillRule) : fillType r = .evenOdd ↔ r = .evenOdd := by
  unfold fillType; split <;> simp_all

def isQuote (c : Char) : Bool := c == '\'' || c == '"'

/-- `NormalizeCssPathData` (inner step): a string wrapped in matching quotes is unwrapped. -/
def unquote (cs : List Char) : List Char :=
  match cs with
  | q :: rest => if isQuote q && rest.getLast? == some q then rest.dropLast else cs
  | [] => []

theorem unquote_wrapped (q : Char) (s : List Char) (hq : isQuote q = true) :
    unquote (q :: (s ++ [q])) = s := by
  simp [unquote, hq]

theorem unquote_plain (c : Char) (s : List Char) (hc : isQuote c = false) :
    unquote (c :: s) = c :: s := by
  simp [unquote, hc]

/-- `NearlyEquals`: both coordinates within 0.001. -/
def absR (x : Rat) : Rat := if x < 0 then -x else x

def nearlyEquals (ax ay bx by_ : Rat) : Bool := decide (absR (ax - bx) ≤ 1/1000) && decide (absR (ay - by_) ≤ 1/1000)

theorem nearly_equals_symm_refl (ax ay bx by_ : Rat) :
    nearlyEquals ax ay bx by_ = nearlyEquals bx by_ ax ay ∧ nearlyEquals ax ay ax ay = true := by
  have h : ∀ x y : Rat, absR (x - y) = absR (y - x) := by
    intro x y; unfold absR; split <;> split <;> grind
  refine ⟨by simp [nearlyEquals, h], ?_⟩
  have z : ∀ x : Rat, absR (x - x) = 0 := by intro x; unfold absR; split <;> grind
  have t : (0 : Rat) ≤ 1 / 1000 := by grind
  simp only [nearlyEquals, z, Bool.and_eq_true, decide_eq_true_eq]
  exact ⟨t, t⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgGeometryService"
  let f := "src/Svg.Model/Services/SvgGeometryService.cs"
  [ ⟨``fill_type_spec, .impl, s, f, "L426-L427", [], "Only evenodd maps to the even-odd fill type."⟩,
    ⟨``unquote_wrapped, .impl, s, f, "L475-L493", [], "path('…') and path(\"…\") data is unwrapped from its quotes."⟩,
    ⟨``nearly_equals_symm_refl, .impl, s, f, "L864-L868", [], "NearlyEquals is symmetric and reflexive within 0.001."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgGeometryServiceDepth

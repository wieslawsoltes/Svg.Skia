import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssDeclarationPriority.cs, SvgElement.CascadeStyles.cs — `!important` and cascade order.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssDeclarationPriority

def importantOffset : Nat := 2 ^ 24

/-- Priority after `NormalizePriority`. -/
def priority (spec : Nat) (important : Bool) : Nat := if important then spec + importantOffset else spec

/-- Any `!important` declaration beats any normal declaration whose packed specificity fits below
    `2²⁴` (true for the packed `ids·2¹²|…` encoding with < 4096 ids). -/
theorem important_dominates (s1 s2 : Nat) (h : s2 < importantOffset) : priority s2 false < priority s1 true := by
  simp [priority, importantOffset] at *; omega

/-- Cascade store: `SortedDictionary<specificity, value>`; same specificity → later value replaces. -/
def store (rules : List (Nat × String)) (sp : Nat) (v : String) : List (Nat × String) :=
  (sp, v) :: rules.filter (·.1 != sp)

def winner (rules : List (Nat × String)) : Option String :=
  (rules.foldl (fun acc r => match acc with | none => some r | some a => if a.1 < r.1 then some r else some a) none).map Prod.snd

theorem later_equal_specificity_wins : winner (store [(5, "red")] 5 "blue") = some "blue" := by decide

theorem higher_specificity_wins : winner (store (store [] 9 "red") 5 "blue") = some "red" := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssDeclarationPriority"
  [
    ⟨``important_dominates, .impl, s, "src/Svg.Custom/Compatibility/SvgCssDeclarationPriority.cs", "L7-L22", ["styling.StylingWithCSS", "styling.StyleAttribute", "attribute.style", "styling.StyleAttribute#1", "styling.StylingWithCSS#3"],
      "!important declarations dominate all normal declarations."⟩,
    ⟨``later_equal_specificity_wins, .impl, s, "src/Svg.Custom/Compatibility/SvgElement.CascadeStyles.cs", "L9-L23", ["styling.StylingWithCSS"],
      "Later declarations with equal specificity win."⟩,
    ⟨``higher_specificity_wins, .impl, s, "src/Svg.Custom/Compatibility/SvgElement.CascadeStyles.cs", "L9-L23", ["styling.UsingPresentationAttributes"],
      "Higher specificity wins regardless of order."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssDeclarationPriority

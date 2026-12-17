import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssPaintDeclarationValidator.cs — invalid paint declarations.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssPaintDeclarationValidator

/-- A paint declaration is ignored (CSS error recovery) only when it is a paint property, is not a
    CSS-wide keyword, has no `var()`, and fails to parse. -/
def ignored (isPaint hasVar isWide parses : Bool) : Bool := isPaint && !hasVar && !isWide && !parses

theorem css_wide_keywords_kept (p v q : Bool) : ignored p v true q = false := by cases p <;> cases v <;> rfl
theorem var_deferred (p w q : Bool) : ignored p true w q = false := by cases p <;> rfl
theorem invalid_paint_ignored : ignored true false false false = true := rfl

def cssWide : List String := ["initial", "inherit", "unset", "revert", "revert-layer"]
theorem css_wide_keywords_distinct : cssWide.Nodup := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssPaintDeclarationValidator"
  [
    ⟨``css_wide_keywords_kept, .impl, s, "src/Svg.Custom/Compatibility/SvgCssPaintDeclarationValidator.cs", "L9-L52", ["styling.Inheritance"],
      "CSS-wide keywords are never discarded as invalid paint."⟩,
    ⟨``var_deferred, .impl, s, "src/Svg.Custom/Compatibility/SvgCssPaintDeclarationValidator.cs", "L39-L42", [],
      "var() paint values are validated after substitution."⟩,
    ⟨``invalid_paint_ignored, .impl, s, "src/Svg.Custom/Compatibility/SvgCssPaintDeclarationValidator.cs", "L9-L27", ["painting.SpecifyingPaint"],
      "Unparseable paint declarations are ignored (CSS error recovery)."⟩,
    ⟨``css_wide_keywords_distinct, .impl, s, "src/Svg.Custom/Compatibility/SvgCssPaintDeclarationValidator.cs", "L44-L52", [],
      "CSS-wide keyword list is duplicate free."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssPaintDeclarationValidator

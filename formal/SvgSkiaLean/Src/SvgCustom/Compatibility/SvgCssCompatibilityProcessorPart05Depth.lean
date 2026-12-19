import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part05.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorPart05Depth

inductive Cmp | ordinal | ordinalIgnoreCase deriving DecidableEq

/-- `GetPathComparison`: case-insensitive exactly on backslash-separator platforms. -/
def pathComparison (sep : Char) : Cmp := if sep = '\\' then .ordinalIgnoreCase else .ordinal

theorem path_comparison_spec (sep : Char) : pathComparison sep = .ordinal ↔ sep ≠ '\\' := by
  by_cases h : sep = '\\' <;> simp [pathComparison, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``path_comparison_spec, .impl, "Svg.Custom/SvgCssCompatibilityProcessor.Part05",
      "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part05.cs", "L177-L182", [],
      "Stylesheet paths compare case-sensitively except on backslash-separator platforms."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssCompatibilityProcessorPart05Depth

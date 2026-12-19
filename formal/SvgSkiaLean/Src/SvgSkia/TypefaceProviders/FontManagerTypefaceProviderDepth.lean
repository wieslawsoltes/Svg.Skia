import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/TypefaceProviders/FontManagerTypefaceProvider.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.TypefaceProviders.FontManagerTypefaceProviderDepth

/-- `IsGenericFamilyName` on the lower-cased family. -/
def isGeneric (folded : String) : Bool :=
  folded == "serif" || folded == "sans-serif" || folded == "monospace" || folded == "cursive" || folded == "fantasy"

theorem is_generic_spec (s : String) :
    isGeneric s = false ↔ s ≠ "serif" ∧ s ≠ "sans-serif" ∧ s ≠ "monospace" ∧ s ≠ "cursive" ∧ s ≠ "fantasy" := by
  simp [isGeneric, and_assoc]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``is_generic_spec, .impl, "Svg.Skia/FontManagerTypefaceProvider",
      "src/Svg.Skia/TypefaceProviders/FontManagerTypefaceProvider.cs", "L14-L21", [],
      "Any family other than the five CSS generics is a named family."⟩ ]

end SvgSkiaLean.Src.SvgSkia.TypefaceProviders.FontManagerTypefaceProviderDepth

import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/TypefaceProviders/DocumentFontTypefaceProvider.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.TypefaceProviders.DocumentFontTypefaceProviderDepth

/-- `Dispose`: `(disposedTypefaces, (disposedFlag, entries'))`. -/
def dispose {T : Type} (state : Bool × List T) : List T × (Bool × List T) :=
  if state.1 then ([], state) else (state.2, (true, []))

theorem dispose_once {T : Type} (s : Bool × List T) :
    (dispose (dispose s).2).1 = [] ∧ (dispose s).2.1 = true ∧ (s.1 = false → (dispose s).1 = s.2 ∧ (dispose s).2.2 = []) := by
  obtain ⟨d, es⟩ := s
  cases d <;> simp [dispose]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``dispose_once, .impl, "Svg.Skia/DocumentFontTypefaceProvider",
      "src/Svg.Skia/TypefaceProviders/DocumentFontTypefaceProvider.cs", "L123-L137", [],
      "Disposing releases every document typeface exactly once."⟩ ]

end SvgSkiaLean.Src.SvgSkia.TypefaceProviders.DocumentFontTypefaceProviderDepth

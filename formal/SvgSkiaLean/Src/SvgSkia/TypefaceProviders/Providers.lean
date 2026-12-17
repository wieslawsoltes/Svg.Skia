import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/TypefaceProviders/*.cs — provider chain and family fallback acceptance.
-/

namespace SvgSkiaLean.Src.SvgSkia.TypefaceProviders.Providers

/-- Provider chain: the first provider returning a typeface wins (`ITypefaceProvider` list). -/
def chain {α : Type} : List (String → Option α) → String → Option α
  | [], _ => none
  | p :: ps, f => match p f with | some t => some t | none => chain ps f

theorem chain_first_wins {α : Type} (p : String → Option α) (ps : List (String → Option α)) (f : String) (t : α)
    (h : p f = some t) : chain (p :: ps) f = some t := by simp [chain, h]

theorem chain_skips_misses {α : Type} (p : String → Option α) (ps : List (String → Option α)) (f : String)
    (h : p f = none) : chain (p :: ps) f = chain ps f := by simp [chain, h]

/-- `DefaultTypefaceProvider` acceptance: keep a resolved typeface only if it is the requested
    family, or an explicitly requested default, or a generic family resolved to a non-default
    face; otherwise try the next family in the `font-family` list (CSS fallback). -/
def accept (resolvedIsRequested requestedIsDefault resolvedIsDefault requestedIsGeneric : Bool) : Bool :=
  resolvedIsRequested || (requestedIsDefault && resolvedIsDefault) || (requestedIsGeneric && !resolvedIsDefault)

/-- Silent fallback to the platform default for an unknown, non-generic family is rejected, so the
    next family in the list is tried. -/
theorem silent_default_fallback_rejected : accept false false true false = false := rfl

theorem exact_family_accepted (b c d : Bool) : accept true b c d = true := by simp [accept]

/-- `font-family` list splitting: families are tried in order. -/
def tryFamilies {α : Type} (resolve : String → Option α) : List String → Option α
  | [] => none
  | f :: fs => match resolve f with | some t => some t | none => tryFamilies resolve fs

theorem families_in_order {α : Type} (r : String → Option α) (f g : String) (t : α) (h : r f = some t) :
    tryFamilies r [f, g] = some t := by simp [tryFamilies, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/Providers"
  [
    ⟨``chain_first_wins, .impl, s, "src/Svg.Skia/TypefaceProviders/ITypefaceProvider.cs", "L1-L8", ["fonts.Introduction"],
      "The first typeface provider that resolves a family wins."⟩,
    ⟨``chain_skips_misses, .impl, s, "src/Svg.Skia/TypefaceProviders/CustomTypefaceProvider.cs", "L44-L68", [],
      "Providers that miss defer to the next provider."⟩,
    ⟨``silent_default_fallback_rejected, .impl, s, "src/Svg.Skia/TypefaceProviders/DefaultTypefaceProvider.cs", "L20-L50", ["property.font-family", "text.FontFamilyProperty"],
      "Platform silent fallback for unknown families is rejected so CSS fallback continues."⟩,
    ⟨``exact_family_accepted, .impl, s, "src/Svg.Skia/TypefaceProviders/FontManagerTypefaceProvider.cs", "L59-L96", [],
      "Exact family matches are always accepted."⟩,
    ⟨``families_in_order, .impl, s, "src/Svg.Skia/TypefaceProviders/DocumentFontTypefaceProvider.cs", "L70-L122", ["fonts.FontFaceElement"],
      "font-family entries are tried in document order."⟩ ]

end SvgSkiaLean.Src.SvgSkia.TypefaceProviders.Providers

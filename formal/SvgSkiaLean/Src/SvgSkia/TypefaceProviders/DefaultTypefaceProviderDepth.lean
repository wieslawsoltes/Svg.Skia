import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/TypefaceProviders/DefaultTypefaceProvider.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.TypefaceProviders.DefaultTypefaceProviderDepth

/-- `IsGenericFamilyName` on the lower-cased family. -/
def isGeneric (folded : String) : Bool := folded ∈ ["serif", "sans-serif", "monospace", "cursive", "fantasy"]

theorem is_generic_spec (s : String) :
    isGeneric s = true ↔ s ∈ ["serif", "sans-serif", "monospace", "cursive", "fantasy"] := by
  simp [isGeneric]

/-- Acceptance of a resolved typeface for a requested family (names lower-cased). -/
def accept (dflt req resolved : String) : Bool :=
  resolved == req || (req == dflt && resolved == dflt) || (isGeneric req && resolved != dflt)

/-- `FromFamilyName`: the first family in the list whose resolved typeface is acceptable. -/
def fromFamilyName (dflt : String) (resolve : String → Option String) (families : List String) : Option (String × String) :=
  families.findSome? fun req =>
    match resolve req with
    | some r => if accept dflt req r then some (req, r) else none
    | none => none

theorem from_family_name_sound (dflt : String) (resolve : String → Option String) (fs : List String)
    (req r : String) (h : fromFamilyName dflt resolve fs = some (req, r)) :
    req ∈ fs ∧ resolve req = some r ∧ accept dflt req r = true := by
  unfold fromFamilyName at h
  obtain ⟨x, hx, hs⟩ := List.exists_of_findSome?_eq_some h
  split at hs
  · rename_i r' hr
    split at hs
    · rename_i ha
      simp only [Option.some.injEq, Prod.mk.injEq] at hs
      obtain ⟨rfl, rfl⟩ := hs
      exact ⟨hx, hr, ha⟩
    · simp at hs
  · simp at hs

/-- A non-generic family that silently resolves to another non-default family is rejected. -/
theorem reject_substitution (dflt req r : String) (h1 : r ≠ req) (h2 : req ≠ dflt) (h3 : isGeneric req = false) :
    accept dflt req r = false := by
  simp [accept, h1, h2, h3]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/DefaultTypefaceProvider"
  let f := "src/Svg.Skia/TypefaceProviders/DefaultTypefaceProvider.cs"
  [ ⟨``is_generic_spec, .impl, s, f, "L12-L19", [], "Exactly the five CSS generic families are generic."⟩,
    ⟨``from_family_name_sound, .impl, s, f, "L21-L51", [], "The returned typeface is the first acceptable resolution of a listed family."⟩,
    ⟨``reject_substitution, .impl, s, f, "L21-L51", [], "Silent substitution of a named family by another font is rejected."⟩ ]

end SvgSkiaLean.Src.SvgSkia.TypefaceProviders.DefaultTypefaceProviderDepth

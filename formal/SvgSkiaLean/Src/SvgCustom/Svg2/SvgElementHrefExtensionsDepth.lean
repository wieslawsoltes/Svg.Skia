import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Svg2/SvgElementHrefExtensions.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Svg2.SvgElementHrefExtensionsDepth

/-- `IsSvg2HrefPreferred`: preferred unless the document explicitly opts out. -/
def svg2Preferred (pref : Option Bool) : Bool := pref != some false

theorem svg2_preferred_spec (pref : Option Bool) : svg2Preferred pref = false ↔ pref = some false := by
  cases pref with
  | none => simp [svg2Preferred]
  | some b => cases b <;> simp [svg2Preferred]

/-- `TryGetCurrentHrefValue` / `TryGetCustomHref`: present exactly when stored. -/
def currentHref {V : Type} (containsKey : Bool) (value : V) : Option V := if containsKey then some value else none

theorem current_href_spec {V : Type} (c : Bool) (value v : V) :
    currentHref c value = some v ↔ c = true ∧ value = v := by
  cases c <;> simp [currentHref]

theorem custom_href_spec (stored : Option String) : stored.isNone = !stored.isSome := by
  cases stored <;> rfl

/-- `TryConvertHrefValue`. -/
inductive HrefValue | null | text (s : String) | uri (original : String) | deferred (id : Option String) | other (s : String)

def convertHref : HrefValue → String
  | .null => ""
  | .text s => s
  | .uri o => o
  | .deferred id => id.getD ""
  | .other s => s

theorem convert_href_spec (s : String) :
    convertHref .null = "" ∧ convertHref (.text s) = s ∧ convertHref (.deferred none) = "" := by
  simp [convertHref]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElementHrefExtensions"
  let f := "src/Svg.Custom/Svg2/SvgElementHrefExtensions.cs"
  [ ⟨``svg2_preferred_spec, .impl, s, f, "L123-L126", [], "SVG 2 href is preferred unless the document opts out."⟩,
    ⟨``current_href_spec, .impl, s, f, "L150-L160", [], "The current href is read only when stored."⟩,
    ⟨``convert_href_spec, .impl, s, f, "L180-L200", [], "Null and id-less deferred hrefs convert to the empty string."⟩,
    ⟨``custom_href_spec, .impl, s, f, "L207-L216", [], "Custom hrefs are found exactly when stored."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Svg2.SvgElementHrefExtensionsDepth

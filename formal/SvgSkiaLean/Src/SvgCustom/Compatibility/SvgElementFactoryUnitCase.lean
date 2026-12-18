import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgElementFactory.cs — unit case in presentation attributes (Chrome-aligned)

  types.BasicDataTypes#7/#8 require lower-case unit identifiers in presentation attributes, so
  `stroke-width="10PX"` would be an error. Chrome parses presentation attributes with its CSS parser,
  where units are ASCII case-insensitive: checked over HTTP, `stroke-width="20PX"` and
  `font-size="40PX"` render exactly like `20px` and `40px` (the W3C `types-basic-02-f` circle with
  `stroke-width="10PX"` gets width 10; Chrome override captured). `SetAttributes` therefore adds every
  presentation attribute as a style without a case filter, and the unit converter lower-cases the
  suffix (#637).
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryUnitCase

def lower (s : List Char) : List Char := s.map Char.toLower

/-- Presentation attributes are always kept (no upper-case-unit filter). -/
def presentationKept (_name _value : List Char) : Bool := true

/-- The unit converter compares the lower-cased suffix. -/
def unitOf (suffix : List Char) : List Char := lower suffix

theorem presentation_attribute_kept (n v : List Char) : presentationKept n v = true := rfl

theorem units_case_insensitive : unitOf "PX".toList = unitOf "px".toList ∧ unitOf "Em".toList = unitOf "em".toList := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElementFactory"
  let f := "src/Svg.Custom/Compatibility/SvgElementFactory.cs"
  [ ⟨``presentation_attribute_kept, .impl, s, f, "L172-L185", ["types.BasicDataTypes#7", "types.BasicDataTypes#8"],
      "Presentation-attribute lengths with upper-case units are used, as in Chrome (Chrome-aligned, #637)."⟩,
    ⟨``units_case_insensitive, .impl, s, f, "L172-L185", ["types.BasicDataTypes#8"],
      "Unit identifiers compare case-insensitively, as in Chrome's CSS parser."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryUnitCase

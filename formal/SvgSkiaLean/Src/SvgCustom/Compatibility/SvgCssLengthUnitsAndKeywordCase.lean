import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part01.cs — CSS2 length units and keyword case

  SVG 1.1 4.2 (types.BasicDataTypes#5, #6): in a style sheet, a length for a property defined in
  CSS2 (`font-size`, `letter-spacing`, `word-spacing`) needs a unit identifier unless it is zero.
  Chrome, checked over HTTP, drops `font-size: 13` from a style sheet but keeps `font-size: 0`
  and the unitless SVG-specific `stroke-width: 7`. `IsUnitlessCss2Length` makes `ApplyDeclaration`
  drop such declarations in the same way.

  Two cases are Chrome-aligned deviations:
  - styling.StyleAttribute#2 and #6 inside a `style` attribute: Chrome accepts unitless
    `font-size:12` in the `style` attribute of an SVG element, and `SvgInlineStyleAttributeParser`
    does too.
  - styling.CaseSensitivity#3 and #4: Chrome matches keyword values case-insensitively
    (`fill-rule="EVENODD"`, `color-interpolation-filters="SRGB"`), and so does
    `EnumBaseConverter.ConvertFrom` (`Enum.TryParse` with `ignoreCase`).
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssLengthUnitsAndKeywordCase

inductive CssProp | fontSize | letterSpacing | wordSpacing | strokeWidth | baselineShift | fill
  deriving DecidableEq

def css2Length : CssProp → Bool
  | .fontSize | .letterSpacing | .wordSpacing => true
  | _ => false

/-- A declared value: a bare number (`some n`, in hundredths) or anything with a unit/keyword. -/
abbrev Value := Option Int

/-- `IsUnitlessCss2Length`. -/
def unitlessCss2 (p : CssProp) (v : Value) : Bool :=
  css2Length p && match v with | some n => n != 0 | none => false

inductive Origin | styleSheet | styleAttribute
  deriving DecidableEq

/-- Whether the declaration is applied: style sheets drop unitless CSS2 lengths; the inline
    parser (Chrome-aligned) keeps them. -/
def applied (o : Origin) (p : CssProp) (v : Value) : Bool :=
  match o with
  | .styleSheet => !unitlessCss2 p v
  | .styleAttribute => true

theorem sheet_drops_unitless_font_size (n : Int) (h : n ≠ 0) : applied .styleSheet .fontSize (some n) = false := by
  simp [applied, unitlessCss2, css2Length, h]

theorem sheet_keeps_zero (p : CssProp) : applied .styleSheet p (some 0) = true := by
  cases p <;> rfl

theorem sheet_keeps_units (p : CssProp) : applied .styleSheet p none = true := by
  cases p <;> rfl

theorem sheet_keeps_svg_property_numbers (n : Int) :
    applied .styleSheet .strokeWidth (some n) = true ∧ applied .styleSheet .baselineShift (some n) = true := ⟨rfl, rfl⟩

/-- Chrome-aligned: the `style` attribute keeps unitless `font-size:12`. -/
theorem style_attribute_keeps_unitless (p : CssProp) (v : Value) : applied .styleAttribute p v = true := rfl

/-! ### Keyword case (EnumBaseConverter, Chrome-aligned) -/

def lower (s : List Char) : List Char := s.map Char.toLower

/-- `Enum.TryParse(value, ignoreCase: true)` against the keyword list. -/
def keywordMatches (keywords : List (List Char)) (v : List Char) : Bool :=
  keywords.any (fun k => lower k == lower v)

/-- Values that differ only by letter case match exactly the same keywords. -/
theorem case_insensitive (ks : List (List Char)) (v w : List Char) (h : lower v = lower w) :
    keywordMatches ks v = keywordMatches ks w := by
  simp [keywordMatches, h]

theorem evenodd_upper : keywordMatches [['n','o','n','z','e','r','o'], ['e','v','e','n','o','d','d']] ['E','V','E','N','O','D','D'] = true := by decide

theorem srgb_variants : keywordMatches [['s','R','G','B'], ['l','i','n','e','a','r','R','G','B']] ['S','R','G','B'] = true ∧
    keywordMatches [['s','R','G','B'], ['l','i','n','e','a','r','R','G','B']] ['l','i','n','e','a','r','r','g','b'] = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Compatibility"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part01.cs"
  let r := ["types.BasicDataTypes#5", "types.BasicDataTypes#6"]
  [ ⟨``sheet_drops_unitless_font_size, .impl, s, f, "L302-L314", r, "Style sheets drop unitless non-zero CSS2 lengths (Chrome)."⟩,
    ⟨``sheet_keeps_zero, .impl, s, f, "L302-L314", r, "Zero needs no unit."⟩,
    ⟨``sheet_keeps_units, .impl, s, f, "L266-L293", r, "Lengths with units apply."⟩,
    ⟨``sheet_keeps_svg_property_numbers, .impl, s, f, "L302-L314", r, "SVG-specific properties take unitless lengths."⟩,
    ⟨``style_attribute_keeps_unitless, .impl, s, "src/Svg.Custom/Compatibility/SvgInlineStyleAttributeParser.cs", "L77-L98",
      ["styling.StyleAttribute#2", "types.BasicDataTypes#6"], "The style attribute accepts unitless font-size, as Chrome (Chrome-aligned, #637)."⟩,
    ⟨``case_insensitive, .impl, "Svg/DataTypes", "externals/SVG/Source/DataTypes/EnumConverters.cs", "L40-L52",
      ["styling.CaseSensitivity#3", "styling.CaseSensitivity#4"], "Keyword values match case-insensitively, as Chrome (Chrome-aligned, #637)."⟩,
    ⟨``evenodd_upper, .impl, "Svg/DataTypes", "externals/SVG/Source/DataTypes/EnumConverters.cs", "L40-L52",
      ["styling.CaseSensitivity#3"], "fill-rule=\"EVENODD\" is evenodd (Chrome)."⟩,
    ⟨``srgb_variants, .impl, "Svg/DataTypes", "externals/SVG/Source/DataTypes/EnumConverters.cs", "L40-L52",
      ["styling.CaseSensitivity#4"], "SRGB and linearrgb are accepted (Chrome)."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssLengthUnitsAndKeywordCase

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgElementFactory.cs — presentation attributes vs CSS names

  SVG 1.1 §6.5 (case sensitivity): presentation attributes are XML attributes and must match the
  exact (lower-case) name — `fill="…"`, not `Fill="…"`; property names in style sheets and the
  `style` attribute follow CSS rules (ASCII case-insensitive).

  A presentation attribute is staged with `element.AddStyle(localName, …)` under its exact local
  name and applied by `FlushStyles` → `SvgElementFactory.SetPropertyValue(this, "", s.Key, …)`,
  which looks the name up in the generated per-element `Properties` dictionary (ordinal,
  case-sensitive), so `Fill` is never applied as `fill`. Style-sheet declarations are applied with
  `elem.AddStyle(declaration.Name, …)`, where ExCSS has already lower-cased the property name, so
  `FILL: blue` applies as `fill`.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgPresentationAttributeCase

/-- The (lower-case) property names an element knows. -/
abbrev Known := String → Bool

/-- Applying a presentation attribute: exact-name lookup. -/
def appliesPresentation (known : Known) (name : String) : Bool := known name

/-- Applying a CSS declaration: the parser's lower-cased name is looked up. -/
def appliesCss (known : Known) (lower : String → String) (name : String) : Bool := known (lower name)

/-- `Fill="red"` is not the `fill` presentation attribute. -/
theorem presentation_attribute_case_sensitive (known : Known) (name : String)
    (h : known name = false) : appliesPresentation known name = false := h

/-- Case variants of a CSS property name all apply. -/
theorem css_property_case_insensitive (known : Known) (lower : String → String) (a b : String)
    (h : lower a = lower b) : appliesCss known lower a = appliesCss known lower b := by
  simp [appliesCss, h]

/-- Concretely: only the exact lower-case `fill` is a presentation attribute. -/
theorem fill_vectors :
    appliesPresentation (· == "fill") "fill" = true ∧
    appliesPresentation (· == "fill") "Fill" = false ∧
    appliesPresentation (· == "fill") "FILL" = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElementFactory"
  let file := "src/Svg.Custom/Compatibility/SvgElementFactory.cs"
  [ ⟨``presentation_attribute_case_sensitive, .impl, s, file, "L172-L185",
      ["styling.CaseSensitivity#1", "styling.CaseSensitivity#2"],
      "Presentation attributes apply only under their exact (case-sensitive) name."⟩,
    ⟨``fill_vectors, .impl, s, file, "L172-L185", ["styling.CaseSensitivity#2"],
      "fill is a presentation attribute; Fill and FILL are not."⟩,
    ⟨``css_property_case_insensitive, .impl, "Svg.Custom/SvgDocument",
      "src/Svg.Custom/Compatibility/SvgDocument.cs", "L408-L418", ["styling.CaseSensitivity#5"],
      "CSS property names are applied after the parser's case normalisation."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgPresentationAttributeCase

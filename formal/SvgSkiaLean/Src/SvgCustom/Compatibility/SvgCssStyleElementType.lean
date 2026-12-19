import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.cs — `ShouldApplyStyleElement`

  SVG 1.1 §6.4: a `style` element without `type` (in particular one outside the outermost `svg`)
  defaults to `type="text/css"`.

  `SvgDocumentCompatibilityLoader` collects every `style` element for which
  `ShouldApplyStyleElement` holds: no `type` attribute → `true`; otherwise the media type before
  any `;` parameter, trimmed, must equal `text/css` (case-insensitively). Elements are collected
  wherever they appear in the document.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssStyleElementType

/-- The media type of a `type` attribute after dropping parameters and trimming. -/
inductive MediaType | textCss | other
  deriving DecidableEq, Repr

/-- `ShouldApplyStyleElement` (`none` = no `type` attribute). -/
def shouldApply : Option MediaType → Bool
  | none => true
  | some .textCss => true
  | some .other => false

/-- A `style` element without `type` is processed as `text/css`. -/
theorem missing_type_is_css : shouldApply none = shouldApply (some .textCss) ∧ shouldApply none = true :=
  ⟨rfl, rfl⟩

/-- Other style languages are not fed to the CSS engine. -/
theorem non_css_ignored : shouldApply (some .other) = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor"
  [ ⟨``missing_type_is_css, .impl, s, "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part02.cs", "L305-L323",
      ["styling.StyleElement#2", "element.style"],
      "A style element without type is processed as text/css."⟩,
    ⟨``non_css_ignored, .impl, s, "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part02.cs", "L305-L323", ["styling.StyleElement"],
      "style elements with a non-CSS type are not applied as CSS."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssStyleElementType

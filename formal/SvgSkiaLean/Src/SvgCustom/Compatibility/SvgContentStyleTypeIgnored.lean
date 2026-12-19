import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part02.cs — `contentStyleType` is not consulted (Chrome-aligned)

  SVG 1.1 6.2 (styling.StyleElement#1, styling.DefaultStyleSheetLanguage#1) makes
  `contentStyleType` the language of untyped `style` elements and `style` attributes. Chrome
  ignores it, checked over HTTP: with `contentStyleType="text/foo"`, an untyped `<style>` and a
  `style` attribute still apply as CSS. `ShouldApplyStyleElement` treats a `style` element
  without `type` as CSS, and accepts `type="text/css"` (parameters and case ignored) but no other
  type.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgContentStyleTypeIgnored

/-- `ShouldApplyStyleElement` on the (lower-cased, parameter-stripped) type, if any. -/
def shouldApply (_contentStyleType : Option String) (type : Option String) : Bool :=
  match type with
  | none => true
  | some t => t == "text/css"

/-- `contentStyleType` never changes the decision (Chrome). -/
theorem content_style_type_irrelevant (a b : Option String) (t : Option String) : shouldApply a t = shouldApply b t := rfl

/-- An untyped style element is CSS even under `contentStyleType="text/foo"`. -/
theorem untyped_is_css : shouldApply (some "text/foo") none = true := rfl

/-- Explicit non-CSS types are not applied. -/
theorem non_css_type_skipped : shouldApply none (some "text/foo") = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Compatibility"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part02.cs"
  let r := ["styling.StyleElement#1", "styling.DefaultStyleSheetLanguage#1"]
  [ ⟨``content_style_type_irrelevant, .impl, s, f, "L305-L322", r, "contentStyleType is not consulted (Chrome-aligned, #638)."⟩,
    ⟨``untyped_is_css, .impl, s, f, "L305-L322", r, "Untyped style elements are CSS (Chrome)."⟩,
    ⟨``non_css_type_skipped, .impl, s, f, "L305-L322", ["styling.StyleElement"], "Explicit non-CSS style types are skipped."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgContentStyleTypeIgnored

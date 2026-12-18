import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §6.4 Alternative ways to specify properties: user agents without CSS

  User agents that do not support CSS must ignore CSS style rules from style sheets and
  `style` attributes; only presentation attributes (and inheritance) then determine property
  values. With CSS, style sheet and `style` declarations override presentation attributes.
-/

namespace SvgSkiaLean.Spec.Styling.UsingPresentationAttributes

def specified {V : Type} (cssSupported : Bool) (presAttr sheetRule styleAttr : Option V) : Option V :=
  if cssSupported then (styleAttr.orElse fun _ => sheetRule).orElse fun _ => presAttr else presAttr

theorem non_css_ignores_css {V : Type} (p s s' a a' : Option V) :
    specified false p s a = p ∧ specified false p s a = specified false p s' a' := by
  simp [specified]

theorem css_overrides_presentation {V : Type} (p : Option V) (v w : V) :
    specified true p (some v) none = some v ∧ specified true p none (some w) = some w ∧
    specified true p none none = p := by
  simp [specified]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:styling.html#UsingPresentationAttributes"
  [ ⟨``non_css_ignores_css, .spec, "Spec/Styling", a, "-", ["styling.UsingPresentationAttributes#3"],
      "Without CSS support, style sheet rules and style attributes have no effect."⟩,
    ⟨``css_overrides_presentation, .spec, "Spec/Styling", a, "-", ["styling.UsingPresentationAttributes#3"],
      "With CSS support, CSS declarations override presentation attributes."⟩ ]

end SvgSkiaLean.Spec.Styling.UsingPresentationAttributes

import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §4.5.22 `SVGStylable.style`

  `style` exposes the element's `style` attribute as a CSS declaration block; if the user agent
  does not support styling with CSS, the attribute must always be null.
-/

namespace SvgSkiaLean.Spec.Types.InterfaceSVGStylable

structure Elem where
  styleAttr : Option (List (String × String))
  deriving DecidableEq, Repr

/-- DOM `style` attribute value. -/
def styleDom (cssSupported : Bool) (e : Elem) : Option (List (String × String)) :=
  if cssSupported then some (e.styleAttr.getD []) else none

theorem style_null_without_css (e : Elem) :
    styleDom false e = none ∧ (∀ decls, styleDom true ⟨some decls⟩ = some decls) ∧
    styleDom true ⟨none⟩ = some [] := by
  simp [styleDom]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``style_null_without_css, .spec, "Spec/Types", "spec:types.html#InterfaceSVGStylable", "-",
      ["types.InterfaceSVGStylable#1"],
      "style is always null without CSS support, otherwise the element's declarations."⟩ ]

end SvgSkiaLean.Spec.Types.InterfaceSVGStylable

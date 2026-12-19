import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §6.10 The `style` element: `type`

  Without `type`, a `style` element uses the `contentStyleType` of its `svg` element, which
  defaults to `text/css`; outside the outermost `svg` it defaults to `text/css`.
-/

namespace SvgSkiaLean.Spec.Styling.StyleElement

def textCss : String := "text/css"

def styleType (type : Option String) (insideSvg : Bool) (contentStyleType : Option String) : String :=
  match type with
  | some t => t
  | none => if insideSvg then contentStyleType.getD textCss else textCss

theorem style_type_defaults (cst : Option String) (t : String) (inside : Bool) :
    styleType none true cst = cst.getD textCss ∧ styleType none true none = textCss ∧
    styleType none false cst = textCss ∧ styleType (some t) inside cst = t := ⟨rfl, rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``style_type_defaults, .spec, "Spec/Styling", "spec:styling.html#StyleElement", "-",
      ["styling.StyleElement#1", "element.style"],
      "Untyped style elements use contentStyleType, defaulting to text/css."⟩ ]

end SvgSkiaLean.Spec.Styling.StyleElement

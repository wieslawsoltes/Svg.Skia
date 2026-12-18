import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §6.13 Specifying the default style sheet language: `contentStyleType`

  The `contentStyleType` language must be used for every style without its own language, such
  as `style` attributes. Its default is `text/css`, the only widely deployed inline styling
  language; the attribute is deprecated and new content should omit it — for CSS content,
  omitting it changes nothing.
-/

namespace SvgSkiaLean.Spec.Styling.DefaultStyleSheetLanguage

def textCss : String := "text/css"

inductive StyleSource | styleAttribute | styleElement (type : Option String)
  deriving DecidableEq, Repr

def languageOf (contentStyleType : Option String) : StyleSource → String
  | .styleElement (some t) => t
  | _ => contentStyleType.getD textCss

theorem default_style_language (cst : Option String) :
    languageOf cst .styleAttribute = cst.getD textCss ∧
    languageOf cst (.styleElement none) = cst.getD textCss ∧
    languageOf (some "text/xsl") .styleAttribute = "text/xsl" := ⟨rfl, rfl, rfl⟩

/-- Lint for new content: `contentStyleType` is deprecated. -/
def newContentOk (contentStyleType : Option String) : Bool := contentStyleType.isNone

theorem content_style_type_redundant (src : StyleSource) :
    languageOf (some textCss) src = languageOf none src ∧ newContentOk none = true ∧
    newContentOk (some textCss) = false := by
  cases src <;> simp [languageOf, newContentOk] <;> split <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:styling.html#DefaultStyleSheetLanguage"
  [ ⟨``default_style_language, .spec, "Spec/Styling", a, "-",
      ["styling.DefaultStyleSheetLanguage#1", "attribute.contentStyleType"],
      "Style without its own language uses contentStyleType (default text/css)."⟩,
    ⟨``content_style_type_redundant, .spec, "Spec/Styling", a, "-", ["styling.DefaultStyleSheetLanguage#2"],
      "For CSS content contentStyleType is redundant; new content should omit it."⟩ ]

end SvgSkiaLean.Spec.Styling.DefaultStyleSheetLanguage

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgDocument*.cs, SvgElement.DynamicStyles.cs, SvgElement.JavaScriptDomState.cs, SvgInlineStyleAttributeParser.cs — style application and id lookup.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgDocumentStyles

/-- Cascade origins (lowest → highest): presentation attribute, author stylesheet, inline `style`. -/
inductive Origin | presentation | stylesheet | inlineStyle
  deriving DecidableEq

def Origin.rank : Origin → Nat | .presentation => 0 | .stylesheet => 1 | .inlineStyle => 2

def pick (a b : Origin × String) : Origin × String := if a.1.rank ≤ b.1.rank then b else a

/-- Inline style beats stylesheets, which beat presentation attributes (SVG 1.1 §6.4). -/
theorem inline_beats_stylesheet (x y : String) : (pick (.stylesheet, x) (.inlineStyle, y)).2 = y := rfl
theorem stylesheet_beats_presentation (x y : String) : (pick (.stylesheet, x) (.presentation, y)).2 = x := rfl

/-- Inline declarations `a:b;c:d` split on `;` outside strings/comments; later duplicates win. -/
def lastWins (decls : List (String × String)) (k : String) : Option String :=
  (decls.reverse.find? (·.1 == k)).map Prod.snd

theorem inline_later_duplicate_wins : lastWins [("fill", "red"), ("fill", "blue")] "fill" = some "blue" := by decide

/-- `GetElementById(uri)`: only fragment URIs resolve (no `#` ⇒ null). -/
def lookup (hasFragment : Bool) (found : Option Nat) : Option Nat := if hasFragment then found else none

theorem no_fragment_no_element (f : Option Nat) : lookup false f = none := rfl

/-- Dynamic style recomputation is idempotent: re-applying the same winning declaration is a no-op. -/
theorem restyle_idempotent (a b : Origin × String) : pick (pick a b) b = pick a b := by
  unfold pick; split <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDocumentStyles"
  [
    ⟨``inline_beats_stylesheet, .impl, s, "src/Svg.Custom/Compatibility/SvgInlineStyleAttributeParser.cs", "L16-L100", ["styling.StyleAttribute", "attribute.style", "styling.StylingWithCSS#2", "styling.AlternativesForStyling#2"],
      "Inline style declarations override stylesheet rules."⟩,
    ⟨``stylesheet_beats_presentation, .impl, s, "src/Svg.Custom/Compatibility/SvgElement.DynamicStyles.cs", "L1-L266", ["styling.UsingPresentationAttributes", "styling.UsingPresentationAttributes#2", "styling.AlternativesForStyling#2"],
      "Stylesheet rules override presentation attributes."⟩,
    ⟨``inline_later_duplicate_wins, .impl, s, "src/Svg.Custom/Compatibility/SvgDocument.DynamicStyles.cs", "L1-L858", ["styling.StyleAttribute", "styling.StyleAttribute#1", "styling.StylingWithCSS#3"],
      "Later duplicate inline declarations win."⟩,
    ⟨``no_fragment_no_element, .impl, s, "src/Svg.Custom/Compatibility/SvgDocument.ReferenceResolution.cs", "L1-L53", ["linking.IRIReference"],
      "Only fragment URIs resolve to elements."⟩,
    ⟨``restyle_idempotent, .impl, s, "src/Svg.Custom/Compatibility/SvgElement.JavaScriptDomState.cs", "L1-L122", [],
      "Dynamic restyling after DOM mutation is idempotent."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgDocumentStyles

import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §6.17 Aural style sheets: DOM requirement

  A user agent that supports aural style sheets and DOM Level 2 Core must support the DOM CSS
  interfaces (DOM Level 2 Style, chapter 2) corresponding to the aural properties. Aural
  properties apply to elements with character data (`desc`, `title`, `tspan`, …).
-/

namespace SvgSkiaLean.Spec.Styling.AuralStyleSheets

inductive Iface | css2PropertiesAural | cssStyleDeclaration | cssValue
  deriving DecidableEq, Repr

structure Caps where
  aural : Bool
  dom2Core : Bool
  deriving DecidableEq, Repr

def requiredIfaces (c : Caps) : List Iface :=
  if c.aural && c.dom2Core then [.css2PropertiesAural, .cssStyleDeclaration, .cssValue] else []

def auralApplicable (element : String) : Bool :=
  ["desc", "title", "tspan", "tref", "altGlyph", "textPath", "text"].contains element

theorem aural_dom_required (c : Caps) :
    (Iface.css2PropertiesAural ∈ requiredIfaces c ↔ (c.aural = true ∧ c.dom2Core = true)) ∧
    auralApplicable "title" = true ∧ auralApplicable "rect" = false := by
  refine ⟨?_, by decide, by decide⟩
  cases c with | mk a d => cases a <;> cases d <;> simp [requiredIfaces]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``aural_dom_required, .spec, "Spec/Styling", "spec:styling.html#AuralStyleSheets", "-",
      ["styling.AuralStyleSheets#1"],
      "DOM CSS aural interfaces are required exactly for aural + DOM2 Core user agents."⟩ ]

end SvgSkiaLean.Spec.Styling.AuralStyleSheets

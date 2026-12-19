import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §6.6 Styling with CSS: required facilities

  Implementations that support CSS must support external style sheets, internal style sheets
  (`style` element) and inline style (`style` attribute) — each source can determine a
  property value — and, from CSS2: selectors, `!important`, `@import`, `@media`, `@font-face`
  and the relevant pseudo-classes/elements.
-/

namespace SvgSkiaLean.Spec.Styling.StylingWithCSS

inductive Source | external | internal | inline
  deriving DecidableEq, Repr

inductive Css2Facility | selectors | important | atImport | atMedia | atFontFace | pseudoClasses
  deriving DecidableEq, Repr

def requiredFacilities : List Css2Facility :=
  [.selectors, .important, .atImport, .atMedia, .atFontFace, .pseudoClasses]

structure Agent where
  css : Bool
  sources : List Source
  facilities : List Css2Facility

def conforms (a : Agent) : Prop :=
  a.css = true → (∀ s : Source, s ∈ a.sources) ∧ ∀ f ∈ requiredFacilities, f ∈ a.facilities

/-- Cascade over the sources an agent supports (inline > internal > external). -/
def value {V : Type} (a : Agent) (decl : Source → Option V) : Option V :=
  [Source.inline, .internal, .external].findSome? fun s => if s ∈ a.sources then decl s else none

theorem every_source_effective {V : Type} (a : Agent) (h : conforms a) (hc : a.css = true)
    (s : Source) (v : V) :
    value a (fun t => if t = s then some v else none) = some v := by
  have hs := (h hc).1
  cases s <;> simp [value, hs]

theorem missing_facility_nonconforming (a : Agent) (hc : a.css = true)
    (hf : Css2Facility.selectors ∉ a.facilities) : ¬ conforms a := by
  intro h
  exact hf ((h hc).2 _ (by decide))

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:styling.html#StylingWithCSS"
  [ ⟨``every_source_effective, .spec, "Spec/Styling", a, "-", ["styling.StylingWithCSS#1"],
      "A conforming CSS agent applies external, internal and inline style declarations."⟩,
    ⟨``missing_facility_nonconforming, .spec, "Spec/Styling", a, "-", ["styling.StylingWithCSS#4"],
      "A CSS agent lacking a required CSS2 facility (e.g. selectors) does not conform."⟩ ]

end SvgSkiaLean.Spec.Styling.StylingWithCSS

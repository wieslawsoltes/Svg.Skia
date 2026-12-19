import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §G.2 Conforming SVG document fragments: `svg` root

  A Conforming SVG Document Fragment has an `svg` element as its root, so an individual
  non-`svg` element from the SVG namespace embedded in a parent XML grammar is disallowed.
  The parent document is modelled by its elements in document order, each with the namespace
  of its parent element (`none` at the document element).
-/

namespace SvgSkiaLean.Spec.Conform.ConformingSVGDocuments

def svgNs : String := "http://www.w3.org/2000/svg"

structure Elem where
  parentNs : Option String
  ns : String
  name : String
  deriving DecidableEq, Repr

/-- An SVG document fragment starts at an SVG-namespace element whose parent is not SVG. -/
def isFragmentRoot (e : Elem) : Bool := e.ns == svgNs && e.parentNs != some svgNs

def fragmentsConform (els : List Elem) : Bool :=
  els.all fun e => !isFragmentRoot e || e.name == "svg"

theorem fragment_root_is_svg (els : List Elem) (h : fragmentsConform els = true) :
    ∀ e ∈ els, e.ns = svgNs → e.parentNs ≠ some svgNs → e.name = "svg" := by
  intro e he hns hp
  simp only [fragmentsConform, List.all_eq_true] at h
  have := h e he
  simp_all [isFragmentRoot]

theorem lone_svg_element_disallowed (pre post : List Elem) (p : String) (hp : p ≠ svgNs)
    (name : String) (hn : name ≠ "svg") :
    fragmentsConform (pre ++ ⟨some p, svgNs, name⟩ :: post) = false := by
  rw [Bool.eq_false_iff]
  intro h
  exact hn (fragment_root_is_svg _ h ⟨some p, svgNs, name⟩ (by simp) rfl (by simpa using hp))

theorem spec_example :
    fragmentsConform [⟨none, "urn:parent", "ParentXML"⟩, ⟨some "urn:parent", svgNs, "rect"⟩] = false ∧
    fragmentsConform [⟨none, "urn:parent", "ParentXML"⟩, ⟨some "urn:parent", svgNs, "svg"⟩,
      ⟨some svgNs, svgNs, "rect"⟩] = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:conform.html#ConformingSVGDocuments"
  [ ⟨``fragment_root_is_svg, .spec, "Spec/Conform", a, "-", ["conform.ConformingSVGDocuments#1"],
      "Every SVG fragment root in a conforming parent document is an svg element."⟩,
    ⟨``lone_svg_element_disallowed, .spec, "Spec/Conform", a, "-", ["conform.ConformingSVGDocuments#1"],
      "An individual non-svg SVG-namespace element under a foreign parent is non-conforming."⟩,
    ⟨``spec_example, .spec, "Spec/Conform", a, "-", ["conform.ConformingSVGDocuments#1"],
      "The specification's z:rect example is non-conforming; wrapping it in svg conforms."⟩ ]

end SvgSkiaLean.Spec.Conform.ConformingSVGDocuments

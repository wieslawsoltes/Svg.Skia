import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §5.1.1 Overview: the SVG namespace declaration

  An SVG namespace declaration must be provided so that SVG elements are identified as being
  in the SVG namespace. When the namespace is bound to a prefix (`xmlns:svg="…"`) it is not
  the default namespace, so the elements must carry that prefix (`svg:rect`).
-/

namespace SvgSkiaLean.Spec.Struct.NewDocumentOverview

def svgNs : String := "http://www.w3.org/2000/svg"

structure Scope where
  defaultNs : Option String
  prefixes : List (String × String)
  deriving DecidableEq, Repr

structure QName where
  pfx : Option String
  localName : String
  deriving DecidableEq, Repr

def resolve (s : Scope) (n : QName) : Option String :=
  match n.pfx with
  | none => s.defaultNs
  | some p => s.prefixes.lookup p

def isSvgElement (s : Scope) (n : QName) : Bool := resolve s n == some svgNs

theorem declaration_required (n : QName) :
    isSvgElement ⟨none, []⟩ n = false ∧ isSvgElement ⟨some svgNs, []⟩ ⟨none, n.localName⟩ = true := by
  cases h : n.pfx <;> simp [isSvgElement, resolve, h]

theorem prefixed_namespace_needs_prefix (p l : String) :
    isSvgElement ⟨none, [(p, svgNs)]⟩ ⟨none, l⟩ = false ∧
    isSvgElement ⟨none, [(p, svgNs)]⟩ ⟨some p, l⟩ = true := by
  simp [isSvgElement, resolve]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:struct.html#NewDocumentOverview"
  [ ⟨``declaration_required, .spec, "Spec/Struct", a, "-", ["struct.NewDocumentOverview#1"],
      "Without an SVG namespace declaration no element is an SVG element."⟩,
    ⟨``prefixed_namespace_needs_prefix, .spec, "Spec/Struct", a, "-", ["struct.NewDocumentOverview#2"],
      "With xmlns:svg only, unprefixed names are not SVG; prefixed names are."⟩ ]

end SvgSkiaLean.Spec.Struct.NewDocumentOverview

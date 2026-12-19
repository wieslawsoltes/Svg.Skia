import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §5.11.13 `GetSVGDocument.getSVGDocument()`

  Implemented by embedding DOM objects (e.g. HTML `object`), which are often also required to
  implement the Window specification's `EmbeddingElement`. `getSVGDocument()` must return the
  embedded Document, or null when there is none; with `EmbeddingElement` it equals
  `contentDocument`. The returned document's root need not be an `svg` element.
-/

namespace SvgSkiaLean.Spec.Struct.InterfaceGetSVGDocument

structure Document where
  rootName : String
  deriving DecidableEq, Repr

inductive Iface | getSVGDocument | embeddingElement
  deriving DecidableEq, Repr

structure EmbeddingObject where
  interfaces : List Iface
  embedded : Option Document
  deriving DecidableEq, Repr

def getSVGDocument (o : EmbeddingObject) : Option Document := o.embedded

def contentDocument (o : EmbeddingObject) : Option Document :=
  if Iface.embeddingElement ∈ o.interfaces then o.embedded else none

/-- An HTML `object` element implements both interfaces. -/
def htmlObject (d : Option Document) : EmbeddingObject := ⟨[.getSVGDocument, .embeddingElement], d⟩

theorem get_svg_document_spec (o : EmbeddingObject) :
    (getSVGDocument o = none ↔ o.embedded = none) ∧
    (∀ d, o.embedded = some d → getSVGDocument o = some d) ∧
    (Iface.embeddingElement ∈ o.interfaces → getSVGDocument o = contentDocument o) := by
  refine ⟨Iff.rfl, fun d h => h, fun h => ?_⟩
  simp [getSVGDocument, contentDocument, h]

theorem html_object_both_interfaces (d : Option Document) :
    Iface.embeddingElement ∈ (htmlObject d).interfaces ∧
    getSVGDocument (htmlObject d) = contentDocument (htmlObject d) ∧
    getSVGDocument (htmlObject (some ⟨"html"⟩)) = some ⟨"html"⟩ := by
  simp [htmlObject, getSVGDocument, contentDocument]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:struct.html#InterfaceGetSVGDocument"
  [ ⟨``get_svg_document_spec, .spec, "Spec/Struct", a, "-", ["struct.InterfaceGetSVGDocument#2"],
      "getSVGDocument returns the embedded Document or null, matching contentDocument."⟩,
    ⟨``html_object_both_interfaces, .spec, "Spec/Struct", a, "-",
      ["struct.InterfaceGetSVGDocument#1", "struct.InterfaceGetSVGDocument#2"],
      "Embedding objects also implementing EmbeddingElement agree; the root may be non-svg."⟩ ]

end SvgSkiaLean.Spec.Struct.InterfaceGetSVGDocument

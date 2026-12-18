import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Struct.Grouping

/-!
  # SVG 1.1 Chapter 21 Metadata

  `metadata` holds arbitrary (typically RDF / Dublin Core) content from other namespaces; it is
  never rendered and does not affect rendering: removing it leaves the render list unchanged.
-/

namespace SvgSkiaLean.Spec.Metadata.MetadataElement
open SvgSkiaLean.Spec.Struct.Grouping

/-- Render list of a flat list of element chains. -/
def renderList (chains : List (List String)) : List (List String) := chains.filter directlyRendered

theorem metadata_not_rendered (chain : List String) (rest : List (List String)) :
    renderList ((chain ++ ["metadata", "svg"]) :: rest) = renderList rest := by
  simp [renderList, directlyRendered, List.all_append, neverRendered]

/-- Typical content: RDF statements as (subject, predicate, object) triples. -/
abbrev Triple := String × String × String

def dcTitle (ts : List Triple) : Option String :=
  (ts.find? (fun t => t.2.1 == "dc:title")).map (·.2.2)

theorem metadata_example :
    dcTitle [("", "dc:creator", "W3C"), ("", "dc:title", "Example")] = some "Example" := by decide

def svgNs : String := "http://www.w3.org/2000/svg"

/-- Children of the outermost `svg`: `metadata` (with the expanded names of its content),
  metadata expressed outside a `metadata` element, or ordinary content. -/
inductive Item
  | metadataEl (content : List (String × String))
  | looseMetadata (ns : String)
  | graphic
  deriving DecidableEq, Repr

def isMetadataEl : Item → Bool | .metadataEl _ => true | _ => false

/-- Authoring guidelines: metadata only inside `metadata` elements, whose contents come from
  other (non-SVG) namespaces, and at least one `metadata` child of the outermost `svg`. -/
def wellAuthored (items : List Item) : Bool :=
  items.any isMetadataEl && items.all fun
    | .metadataEl c => c.all (·.1 != svgNs)
    | .looseMetadata _ => false
    | .graphic => true

theorem well_authored_metadata (items : List Item) (h : wellAuthored items = true) :
    (∃ c, Item.metadataEl c ∈ items) ∧ (∀ ns, Item.looseMetadata ns ∉ items) ∧
    ∀ c, Item.metadataEl c ∈ items → ∀ e ∈ c, e.1 ≠ svgNs := by
  simp only [wellAuthored, Bool.and_eq_true, List.any_eq_true, List.all_eq_true] at h
  obtain ⟨⟨x, hx, hm⟩, hall⟩ := h
  refine ⟨?_, fun ns hn => ?_, fun c hc e he => ?_⟩
  · cases x <;> simp_all [isMetadataEl]; exact ⟨_, hx⟩
  · simpa using hall _ hn
  · have := hall _ hc; simp only [List.all_eq_true, bne_iff_ne] at this; exact this e he

/-- Metadata chosen by a processor: the content of the first `metadata` element. -/
def selectMetadata (items : List Item) : Option (List (String × String)) :=
  items.findSome? fun | .metadataEl c => some c | _ => none

theorem first_metadata_chosen (pre post : List Item) (c : List (String × String))
    (h : ∀ x ∈ pre, isMetadataEl x = false) :
    selectMetadata (pre ++ .metadataEl c :: post) = some c := by
  unfold selectMetadata
  rw [List.findSome?_append]
  have : pre.findSome? (fun | .metadataEl c => some c | _ => none) = none := by
    rw [List.findSome?_eq_none_iff]
    intro x hx; have := h x hx; cases x <;> simp_all [isMetadataEl]
  simp [this]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Metadata"
  [ ⟨``metadata_not_rendered, .spec, s, "spec:metadata.html#MetadataElement", "-",
      ["metadata.MetadataElement", "element.metadata", "metadata.Introduction", "metadata.Chapter",
       "metadata.InterfaceSVGMetadataElement", "metadata.DOMInterfaces", "coords.GeographicCoordinates"],
      "metadata content is never rendered and does not change the render list."⟩,
    ⟨``metadata_example, .spec, s, "spec:metadata.html#Example", "-", ["metadata.Example"],
      "Metadata carries RDF/Dublin Core statements such as dc:title."⟩,
    ⟨``well_authored_metadata, .spec, s, "spec:metadata.html#MetadataElement", "-",
      ["metadata.MetadataElement#1", "metadata.MetadataElement#2", "metadata.MetadataElement#3"],
      "Well-authored metadata sits in metadata elements, uses other namespaces, exists at the root."⟩,
    ⟨``first_metadata_chosen, .spec, s, "spec:metadata.html#MetadataElement", "-",
      ["metadata.MetadataElement#4"],
      "When choosing among metadata elements, the first one is used."⟩ ]

end SvgSkiaLean.Spec.Metadata.MetadataElement

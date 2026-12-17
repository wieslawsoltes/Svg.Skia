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

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Metadata"
  [ ⟨``metadata_not_rendered, .spec, s, "spec:metadata.html#MetadataElement", "-",
      ["metadata.MetadataElement", "element.metadata", "metadata.Introduction", "metadata.Chapter",
       "metadata.InterfaceSVGMetadataElement", "metadata.DOMInterfaces", "coords.GeographicCoordinates"],
      "metadata content is never rendered and does not change the render list."⟩,
    ⟨``metadata_example, .spec, s, "spec:metadata.html#Example", "-", ["metadata.Example"],
      "Metadata carries RDF/Dublin Core statements such as dc:title."⟩ ]

end SvgSkiaLean.Spec.Metadata.MetadataElement

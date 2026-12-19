import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Intro.Definitions

/-!
  # SVG 1.1 §1.1–1.5 About SVG, MIME type, identifiers, standards, terminology

  * MIME type `image/svg+xml`; extensions `.svg` / `.svgz` (all lowercase); HFS file types
    `"svg "` (space as fourth letter) and `"svgz"`;
  * namespace `http://www.w3.org/2000/svg`, the SVG 1.1 public identifier (`publicId`) and
    system identifier `http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd`;
  * SVG has three types of graphic objects: vector shapes, images and text;
  * RFC 2119 requirement keywords.
-/

namespace SvgSkiaLean.Spec.Intro.Identifiers
open SvgSkiaLean.Spec.Intro.Definitions

def mimeType : String := "image/svg+xml"
def svgNamespace : String := "http://www.w3.org/2000/svg"
def publicId : String := "-//W3C//DTD SVG 1.1//EN"
def systemId : String := "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd"
def macFileTypes : List String := ["svg ", "svgz"]

def doctype : String := "<!DOCTYPE svg PUBLIC \"" ++ publicId ++ "\" \"" ++ systemId ++ "\">"

/-- Recommended file name: lowercase `.svg` or `.svgz`. -/
def recommendedExtension (name : String) : Bool :=
  ".svg".toList.isSuffixOf name.toList || ".svgz".toList.isSuffixOf name.toList

theorem identifier_facts :
    doctype = "<!DOCTYPE svg PUBLIC \"-//W3C//DTD SVG 1.1//EN\" \"http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd\">" ∧
    macFileTypes.all (fun t => t.length == 4) = true ∧
    recommendedExtension "a.svg" = true ∧ recommendedExtension "a.svgz" = true ∧
    recommendedExtension "a.SVG" = false ∧ mimeType = "image/svg+xml" := by decide

/-- The three types of graphic objects and the kind of each graphics element. -/
inductive GraphicKind | shape | image | text
  deriving Repr, DecidableEq

def kindOf (e : String) : Option GraphicKind :=
  if shapes.contains e then some .shape
  else if e == "image" then some .image
  else if e == "text" then some .text
  else none

/-- Every graphics element except the generic `use` is a shape, an image or text. -/
theorem graphic_object_kinds :
    (graphicsElements.filter (fun e => (kindOf e).isNone)) = ["use"] ∧
    kindOf "rect" = some .shape ∧ kindOf "image" = some .image ∧ kindOf "text" = some .text := by
  decide

/-- RFC 2119 keywords by requirement level. -/
def absoluteKeywords : List String := ["MUST", "MUST NOT", "REQUIRED", "SHALL", "SHALL NOT"]
def recommendationKeywords : List String := ["SHOULD", "SHOULD NOT", "RECOMMENDED"]
def optionalKeywords : List String := ["MAY", "OPTIONAL"]

/-- Standards SVG builds on (§1.4). -/
def relatedStandards : List String :=
  ["XML 1.0", "Namespaces in XML", "XLink", "XML Base", "CSS2", "XSLT", "DOM2", "SMIL", "Unicode",
   "WAI"]

theorem terminology_and_standards :
    (absoluteKeywords ++ recommendationKeywords ++ optionalKeywords).length = 10 ∧
    (absoluteKeywords ++ recommendationKeywords ++ optionalKeywords).Nodup ∧
    relatedStandards.Nodup := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Intro"
  [ ⟨``identifier_facts, .spec, s, "spec:intro.html#MIMEType", "-",
      ["intro.MIMEType", "intro.NamespaceAndDTDIdentifiers", "intro.Chapter"],
      "MIME type, lowercase .svg/.svgz extensions, HFS types and the SVG 1.1 DOCTYPE."⟩,
    ⟨``graphic_object_kinds, .spec, s, "spec:intro.html#AboutSVG", "-",
      ["intro.AboutSVG", "concepts.Graphics", "concepts.Vector", "concepts.GraphicalObjects"],
      "SVG's three graphic object types: shapes, images and text."⟩,
    ⟨``terminology_and_standards, .spec, s, "spec:intro.html#Terminology", "-",
      ["intro.Terminology", "intro.W3CCompatibility"],
      "RFC 2119 requirement keywords and the W3C standards SVG builds on."⟩ ]

end SvgSkiaLean.Spec.Intro.Identifiers

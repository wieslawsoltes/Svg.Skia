import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §17.1 IRI references

  * local references (`#id`, `#xpointer(id('id'))`) vs non-local ones (with an absolute or
    relative IRI part); `<FuncIRI>` is `url(<IRI>)`;
  * processing: references to missing nodes, to inappropriate element types, or circular
    references are *invalid*; the table of valid targets per referencing property/element;
  * relative IRIs resolve against `xml:base`.
-/

namespace SvgSkiaLean.Spec.Linking.IriReferences

/-- Strip `url(` … `)` (FuncIRI). -/
def funcIri (cs : List Char) : Option (List Char) :=
  if "url(".toList.isPrefixOf cs && cs.getLast? == some ')' then
    some ((cs.drop 4).dropLast) else none

/-- Fragment of a local reference; `#xpointer(id('x'))` is equivalent to `#x`. -/
def localFragment (cs : List Char) : Option (List Char) :=
  match cs with
  | '#' :: rest =>
    let xp := "xpointer(id('".toList
    if xp.isPrefixOf rest && ("'))".toList).isSuffixOf rest then
      some (((rest.drop xp.length).reverse.drop 3).reverse)
    else some rest
  | _ => none

theorem iri_forms :
    funcIri "url(#grad)".toList = some "#grad".toList ∧ funcIri "#grad".toList = none ∧
    localFragment "#MyView".toList = some "MyView".toList ∧
    localFragment "#xpointer(id('MyView'))".toList = some "MyView".toList ∧
    localFragment "file.svg#MyView".toList = none := by decide

/-- Valid target element types for each referencing property / element. -/
def validTargets : List (String × List String) :=
  [("clip-path", ["clipPath"]), ("mask", ["mask"]), ("filter", ["filter"]),
   ("marker", ["marker"]), ("marker-start", ["marker"]), ("marker-mid", ["marker"]),
   ("marker-end", ["marker"]), ("fill", ["linearGradient", "radialGradient", "pattern"]),
   ("stroke", ["linearGradient", "radialGradient", "pattern"]),
   ("linearGradient", ["linearGradient", "radialGradient"]),
   ("radialGradient", ["linearGradient", "radialGradient"]), ("pattern", ["pattern"]),
   ("textPath", ["path"]), ("tref", ["*"]), ("use", ["*"]), ("a", ["*"]), ("image", ["*"]),
   ("feImage", ["*"]), ("altGlyph", ["altGlyphDef", "glyph"]), ("mpath", ["path"])]

inductive RefResult | valid | invalidMissing | invalidType | invalidCircular
  deriving Repr, DecidableEq

/-- Process a reference from `referrer` to the element `target` (`none` = missing node). -/
def processRef (referrer : String) (target : Option String) (circular : Bool) : RefResult :=
  match target with
  | none => .invalidMissing
  | some t =>
    if circular then .invalidCircular
    else match validTargets.lookup referrer with
      | some ts => if ts.contains "*" || ts.contains t then .valid else .invalidType
      | none => .invalidType

theorem processing_rules :
    processRef "clip-path" (some "clipPath") false = .valid ∧
    processRef "clip-path" (some "mask") false = .invalidType ∧
    processRef "fill" (some "pattern") false = .valid ∧
    processRef "fill" none false = .invalidMissing ∧
    processRef "use" (some "g") true = .invalidCircular ∧
    processRef "textPath" (some "rect") false = .invalidType := by decide

/-- Relative reference resolution against `xml:base` (directory part + relative path; an
    absolute reference or a pure fragment is unaffected by the base directory). -/
def resolveAgainst (base rel : String) : String :=
  if rel.toList.contains ':' then rel
  else
    let dir := (base.toList.reverse.dropWhile (· != '/')).reverse
    String.ofList (dir ++ rel.toList)

theorem xml_base_resolution :
    resolveAgainst "http://a/b/c.svg" "d.svg" = "http://a/b/d.svg" ∧
    resolveAgainst "http://a/b/c.svg" "http://x/y.svg" = "http://x/y.svg" := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Linking"
  [ ⟨``iri_forms, .spec, s, "spec:linking.html#IRIforms", "-",
      ["linking.IRIforms", "linking.IRIReference", "linking.IRIandURI", "linking.HeadOverview",
       "linking.Chapter", "types.BasicDataTypes"],
      "FuncIRI url(...) and local fragments (#id, #xpointer(id('id')))."⟩,
    ⟨``processing_rules, .spec, s, "spec:linking.html#processingIRI", "-",
      ["linking.processingIRI#1", "linking.processingIRI#2", "linking.processingIRI", "attribute.xlink:href", "types.InterfaceSVGURIReference"],
      "Missing, inappropriate or circular references are invalid."⟩,
    ⟨``xml_base_resolution, .spec, s, "spec:linking.html#xlinkRefAttrs", "-",
      ["linking.xlinkRefAttrs#2", "linking.xlinkRefAttrs", "attribute.xml:base"],
      "Relative IRIs resolve against xml:base."⟩ ]

end SvgSkiaLean.Spec.Linking.IriReferences

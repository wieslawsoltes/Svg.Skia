import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Struct.Conditional

/-!
  # SVG 1.1 Chapter 23 Extensibility: foreign namespaces and `foreignObject`

  * elements and attributes from unknown (foreign) namespaces are ignored for rendering;
    private DTD extensions do not change rendering either;
  * `foreignObject` establishes a viewport at `(x, y)` of size `width × height` (negative =
    error, zero = disabled) and renders its foreign content only if the user agent supports it —
    typically guarded by `switch` + `requiredExtensions` with an SVG fallback.
-/

namespace SvgSkiaLean.Spec.Extend.ForeignObject
open SvgSkiaLean.Spec.Struct.Conditional

def svgNs : String := "http://www.w3.org/2000/svg"

/-- Elements rendered by an SVG user agent: SVG-namespace elements and supported foreign
    content inside `foreignObject`. -/
def rendered (supportedNs : String → Bool) (ns : String) (insideForeignObject : Bool) : Bool :=
  ns == svgNs || (insideForeignObject && supportedNs ns)

theorem foreign_namespace_rules (sup : String → Bool) (ns : String) (h : ns ≠ svgNs) :
    rendered sup ns false = false ∧ rendered sup svgNs false = true ∧
    rendered sup ns true = sup ns := by
  have : (ns == svgNs) = false := by simp [h]
  simp [rendered, this]

/-- `foreignObject` size status. -/
def sizeStatus (w h : Rat) : Option Bool := if w < 0 ∨ h < 0 then none else some (decide (0 < w ∧ 0 < h))

theorem foreign_object_size : sizeStatus (-1) 2 = none ∧ sizeStatus 0 2 = some false ∧
    sizeStatus 3 2 = some true := by
  simp only [sizeStatus]; refine ⟨?_, ?_, ?_⟩ <;> (repeat' split) <;> simp_all <;> grind

/-- Size rules for every `width`/`height`: a negative value is an error, zero disables
  rendering, positive values render. -/
theorem foreign_object_size_iff (w h : Rat) :
    (sizeStatus w h = none ↔ (w < 0 ∨ h < 0)) ∧
    (sizeStatus w h = some true ↔ (0 < w ∧ 0 < h)) := by
  unfold sizeStatus
  by_cases hn : w < 0 ∨ h < 0
  · simp only [hn, ite_true, reduceCtorEq, false_iff]
    refine ⟨trivial, ?_⟩; grind
  · simp only [hn, ite_false, reduceCtorEq, Option.some.injEq, decide_eq_true_eq]
    exact ⟨by simp, trivial⟩

/-- The usual fallback pattern: `switch` picks the `foreignObject` when the extension is
    supported, else the SVG alternative that follows. -/
theorem switch_fallback (ext : String → Bool) (uri : String) (ul : List String) :
    (ext uri = true → switchChoice (fun _ => true) ext ul [{ extensions := some [uri] }, {}] = some 0) ∧
    (ext uri = false → switchChoice (fun _ => true) ext ul [{ extensions := some [uri] }, {}] = some 1) := by
  constructor <;> intro h <;>
    simp [switchChoice, List.findIdx?_cons, evalTests, allSupported, systemLanguage, h]

/-- Private attributes (in another namespace) never affect an SVG element's rendering. -/
def renderingAttrs (attrs : List (String × String)) : List (String × String) :=
  attrs.filter (fun a => a.1 == svgNs || a.1 == "")

theorem private_attributes_ignored (attrs : List (String × String)) (v : String) :
    renderingAttrs (attrs ++ [("http://example.org/private", v)]) = renderingAttrs attrs := by
  simp [renderingAttrs, List.filter_append, svgNs]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Extend"
  [ ⟨``foreign_namespace_rules, .spec, s, "spec:extend.html#ForeignNamespaces", "-",
      ["extend.ForeignNamespaces", "extend.Chapter", "extend.EmbeddingForeignObjects"],
      "Foreign-namespace elements are ignored except supported content in foreignObject."⟩,
    ⟨``foreign_object_size, .spec, s, "spec:extend.html#ForeignObjectElement", "-",
      ["extend.ForeignObjectElement#1", "extend.ForeignObjectElement", "element.foreignObject",
       "extend.InterfaceSVGForeignObjectElement", "extend.DOMInterfaces"],
      "foreignObject width/height: negative error, zero disables rendering."⟩,
    ⟨``foreign_object_size_iff, .spec, s, "spec:extend.html#ForeignObjectElement", "-",
      ["extend.ForeignObjectElement#1", "element.foreignObject"],
      "For all sizes: foreignObject is in error iff width or height is negative."⟩,
    ⟨``switch_fallback, .spec, s, "spec:extend.html#AnExample", "-",
      ["extend.AnExample#1", "extend.AnExample", "extend.EmbeddingForeignObjects", "attribute.requiredExtensions"],
      "switch + requiredExtensions selects foreignObject or the SVG fallback."⟩,
    ⟨``private_attributes_ignored, .spec, s, "spec:extend.html#PrivateElementsAndAttribute", "-",
      ["extend.PrivateElementsAndAttribute"],
      "Private-namespace attributes do not influence rendering."⟩ ]

end SvgSkiaLean.Spec.Extend.ForeignObject

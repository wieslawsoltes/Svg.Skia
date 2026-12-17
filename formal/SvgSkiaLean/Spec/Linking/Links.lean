import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §17.1.5, §17.2–17.3 XLink attributes, the `a` element, fragment identifiers, `view`

  * XLink attributes: `xlink:type` is always `simple`; `xlink:role`, `xlink:arcrole`,
    `xlink:title` are documentation only; on `a`, `xlink:show` defaults to `replace`
    (`new` iff `target="_blank"`), and `target` wins in a conflict; `xlink:actuate` is
    `onRequest` for `a` and `onLoad` for embedding elements;
  * initial view after linking: no fragment ⇒ the outermost `svg`'s view attributes; a `view`
    element ⇒ its view attributes override the closest ancestor `svg`'s; an `svgView(...)`
    specification ⇒ its parameters; any other element ⇒ the ancestor `svg`'s own attributes.
-/

namespace SvgSkiaLean.Spec.Linking.Links

/-- Effective presentation context of an `a` element: `target` has priority over `xlink:show`. -/
def effectiveShow (target : Option String) (showAttr : Option String) : String :=
  match target with
  | some "_blank" => "new"
  | some _ => "replace"
  | none => showAttr.getD "replace"

def actuateFor (element : String) : String := if element == "a" then "onRequest" else "onLoad"

theorem a_element_rules :
    effectiveShow none none = "replace" ∧ effectiveShow (some "_blank") (some "replace") = "new" ∧
    effectiveShow (some "_self") (some "new") = "replace" ∧ effectiveShow none (some "new") = "new" ∧
    actuateFor "a" = "onRequest" ∧ actuateFor "use" = "onLoad" := by decide

/-- XLink attributes that never affect rendering. -/
def xlinkDocumentationOnly : List String := ["xlink:type", "xlink:role", "xlink:arcrole", "xlink:title"]

/-- `xlink:type` admits exactly the value `simple` (its default). -/
def xlinkTypeValid (v : Option String) : Bool := (v.getD "simple") == "simple"

theorem xlink_type_rules :
    xlinkTypeValid none = true ∧ xlinkTypeValid (some "simple") = true ∧
    xlinkTypeValid (some "extended") = false ∧ xlinkDocumentationOnly.length = 4 := by decide

/-- A view specification (only the parts relevant here). -/
structure ViewSpec where
  viewBox : Option (List Rat) := none
  preserveAspectRatio : Option String := none
  zoomAndPan : Option String := none
  viewTarget : Option String := none
  deriving Repr, DecidableEq

def override (base over : ViewSpec) : ViewSpec :=
  { viewBox := over.viewBox.orElse (fun _ => base.viewBox),
    preserveAspectRatio := over.preserveAspectRatio.orElse (fun _ => base.preserveAspectRatio),
    zoomAndPan := over.zoomAndPan.orElse (fun _ => base.zoomAndPan),
    viewTarget := over.viewTarget }

inductive Fragment | none | viewElement (v : ViewSpec) | svgView (v : ViewSpec) | otherElement
  deriving Repr, DecidableEq

/-- Initial view established by a link into an SVG document. -/
def initialView (svgView : ViewSpec) : Fragment → ViewSpec
  | .none => svgView
  | .viewElement v => override svgView v
  | .svgView v => override svgView v
  | .otherElement => svgView

theorem initial_view_rules (root v : ViewSpec) :
    initialView root .none = root ∧ initialView root .otherElement = root ∧
    (initialView root (.viewElement v)).viewBox = v.viewBox.orElse (fun _ => root.viewBox) ∧
    initialView root (.viewElement {}) = { root with viewTarget := none } := by
  simp [initialView, override, Option.orElse]

/-- Split an `svgView(...)` body into its attribute specifications. -/
def svgViewParts (body : List Char) : List (List Char) := body.splitOn ';'

theorem svg_view_parts :
    svgViewParts "viewBox(0,200,1000,1000);zoomAndPan(disable)".toList =
      ["viewBox(0,200,1000,1000)".toList, "zoomAndPan(disable)".toList] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Linking"
  [ ⟨``a_element_rules, .spec, s, "spec:linking.html#Links", "-",
      ["linking.Links", "element.a", "attribute.target", "attribute.xlink:show",
       "attribute.xlink:actuate", "linking.InterfaceSVGAElement"],
      "a: target overrides xlink:show (default replace); actuate onRequest for a, onLoad else."⟩,
    ⟨``xlink_type_rules, .spec, s, "spec:linking.html#xlinkRefAttrs", "-",
      ["linking.xlinkRefAttrs#4", "linking.xlinkRefAttrs", "attribute.xlink:type", "attribute.xlink:role",
       "attribute.xlink:arcrole", "attribute.xlink:title"],
      "xlink:type is always simple; role/arcrole/title are documentation only."⟩,
    ⟨``initial_view_rules, .spec, s, "spec:linking.html#SVGFragmentIdentifiers", "-",
      ["linking.SVGFragmentIdentifiers", "linking.LinksIntoSVG", "linking.IntroFragmentsViews",
       "linking.ViewElement", "element.view", "attribute.viewTarget",
       "linking.InterfaceSVGViewElement", "types.InterfaceSVGViewSpec", "linking.DOMInterfaces",
       "linking.ViewHighlight"],
      "Linking to a view overrides the ancestor svg's view attributes; other targets keep them."⟩,
    ⟨``svg_view_parts, .spec, s, "spec:linking.html#SVGFragmentIdentifiers", "-",
      ["linking.SVGFragmentIdentifiers"],
      "svgView(...) bodies are ';'-separated view attribute specifications."⟩ ]

end SvgSkiaLean.Spec.Linking.Links

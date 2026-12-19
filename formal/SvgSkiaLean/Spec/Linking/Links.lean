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

inductive Trigger | documentLoad | traversalRequest
  deriving DecidableEq, Repr

/-- Whether a link is traversed on a trigger, given its `xlink:actuate`. -/
def traverses (actuate : String) (t : Trigger) : Bool :=
  if actuate == "onRequest" then t == .traversalRequest else t == .documentLoad

theorem actuate_on_request (t : Trigger) :
    traverses (actuateFor "a") t = true ↔ t = .traversalRequest := by
  cases t <;> decide

inductive Context | current | newContext | parent | top | named (n : String)
  deriving DecidableEq, Repr

/-- Presentation context chosen for an `a` link among the frames of the parent document. -/
def chooseContext (frames : List String) (target : Option String) : Context :=
  match target with
  | none | some "_self" | some "_replace" => .current
  | some "_blank" => .newContext
  | some "_parent" => .parent
  | some "_top" => .top
  | some n => if n ∈ frames then .named n else .newContext

theorem target_selects_frame (frames : List String) (n : String) (h : n ∈ frames)
    (hs : n ∉ ["_self", "_replace", "_blank", "_parent", "_top"]) :
    chooseContext frames (some n) = .named n ∧ chooseContext frames none = .current := by
  simp at hs
  refine ⟨?_, rfl⟩
  unfold chooseContext
  split <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Linking"
  [ ⟨``actuate_on_request, .spec, s, "spec:linking.html#Links", "-", ["linking.Links#1"],
      "xlink:actuate=onRequest links are traversed only on a traversal request, never on load."⟩,
    ⟨``target_selects_frame, .spec, s, "spec:linking.html#Links", "-", ["linking.Links#2", "attribute.target"],
      "target names which of several frames receives the link; without it the current one."⟩,
    ⟨``a_element_rules, .spec, s, "spec:linking.html#Links", "-",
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

import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # SVG 1.1 Chapter 18 Scripting

  * the scripting language of a `script` element is its `type`, else the document's
    `contentScriptType` (default `application/ecmascript`); event attributes always use
    `contentScriptType`;
  * `SVGLoad` is dispatched after an element and all its descendants are loaded, i.e. in
    post-order (children before parents);
  * event attributes are classified as graphical, document or animation event attributes;
  * `SVGZoomEvent` carries previous/new scale and translate; `newScale / previousScale` is the
    zoom factor.
-/

namespace SvgSkiaLean.Spec.Script.Scripting

def scriptLanguage (typeAttr : Option String) (contentScriptType : String) : String :=
  typeAttr.getD contentScriptType

def defaultContentScriptType : String := "application/ecmascript"

theorem script_language_rules :
    scriptLanguage none defaultContentScriptType = "application/ecmascript" ∧
    scriptLanguage (some "text/ecmascript") defaultContentScriptType = "text/ecmascript" := by decide

/-- Document tree for load ordering. -/
inductive Tree | node (id : Nat) (children : List Tree)

mutual
def loadOrder : Tree → List Nat
  | .node i cs => loadOrderList cs ++ [i]
def loadOrderList : List Tree → List Nat
  | [] => []
  | t :: ts => loadOrder t ++ loadOrderList ts
end

/-- `SVGLoad` fires on descendants before ancestors, and on the root last. -/
theorem load_post_order :
    loadOrder (.node 0 [.node 1 [.node 2 []], .node 3 []]) = [2, 1, 3, 0] := by
  simp [loadOrder, loadOrderList]

/-- Event attribute categories. -/
def graphicalEventAttrs : List String :=
  ["onfocusin", "onfocusout", "onactivate", "onclick", "onmousedown", "onmouseup",
   "onmouseover", "onmousemove", "onmouseout", "onload"]
def documentEventAttrs : List String := ["onunload", "onabort", "onerror", "onresize", "onscroll", "onzoom"]
def animationEventAttrs : List String := ["onbegin", "onend", "onrepeat", "onload"]

/-- `onload` is the only attribute that is both graphical and animation; the categories
    otherwise partition the 19 attributes. -/
theorem event_categories :
    (graphicalEventAttrs ++ documentEventAttrs ++ animationEventAttrs).eraseDups.length = 19 ∧
    graphicalEventAttrs.filter (animationEventAttrs.contains ·) = ["onload"] ∧
    documentEventAttrs.filter (graphicalEventAttrs.contains ·) = [] := by decide

/-- `SVGZoomEvent`: zoom factor of the user action. -/
structure ZoomEvent where
  previousScale : Rat
  newScale : Rat

def zoomFactor (e : ZoomEvent) : Rat := e.newScale / e.previousScale

theorem zoom_factor_compose (e : ZoomEvent) (h : e.previousScale ≠ 0) :
    e.previousScale * zoomFactor e = e.newScale := by
  simp only [zoomFactor]; have := Rat.div_mul_cancel (a := e.newScale) h; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Script"
  [ ⟨``script_language_rules, .spec, s, "spec:script.html#ScriptElement", "-",
      ["script.ScriptElement", "element.script", "script.ScriptingLanguage",
       "script.DefaultScriptingLanguage", "script.SpecifiedScriptingLanguage",
       "attribute.contentScriptType", "attribute.type", "script.InterfaceSVGScriptElement",
       "script.Chapter"],
      "script type defaults to contentScriptType (application/ecmascript)."⟩,
    ⟨``load_post_order, .spec, s, "spec:script.html#LoadEvent", "-",
      ["script.LoadEvent", "attribute.onload", "script.EventHandling"],
      "SVGLoad fires on descendants before their ancestors."⟩,
    ⟨``event_categories, .spec, s, "spec:script.html#EventAttributes", "-",
      ["script.EventAttributes", "script.GraphicsEvents", "script.DocumentEvents",
       "script.AnimationEvents"],
      "Graphical, document and animation event attributes; onload is both graphical and animation."⟩,
    ⟨``zoom_factor_compose, .spec, s, "spec:script.html#InterfaceSVGZoomEvent", "-",
      ["script.InterfaceSVGZoomEvent", "script.DOMInterfaces", "attribute.onzoom"],
      "SVGZoomEvent new scale = previous scale x zoom factor."⟩ ]

end SvgSkiaLean.Spec.Script.Scripting

import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Affine

/-!
  # SVG 1.1 §5.1–5.2, §5.9–5.10 Document structure: `svg`, document fragments, common attributes

  * `svg` attribute defaults: `x = y = 0` (ignored on the outermost `svg`), `width = height = 100%`,
    `version = "1.1"`, `baseProfile = "none"`, `contentScriptType = "application/ecmascript"`,
    `contentStyleType = "text/css"`, `zoomAndPan = "magnify"`;
  * `SVGSVGElement.currentScale` / `currentTranslate` (zoom & pan) define the screen transform
    `translate(currentTranslate) · scale(currentScale)` applied above the outermost `svg`;
  * `externalResourcesRequired="true"` suspends rendering until the resources are available
    (default `false`);
  * `id` values must be unique; `xml:space` is `default` or `preserve`.
-/

namespace SvgSkiaLean.Spec.Struct.Document
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine

structure SvgAttrs where
  version : String := "1.1"
  baseProfile : String := "none"
  contentScriptType : String := "application/ecmascript"
  contentStyleType : String := "text/css"
  zoomAndPanMagnify : Bool := true
  /-- `none` = `100%`. -/
  width : Option Rat := none
  height : Option Rat := none
  deriving Repr, DecidableEq

theorem svg_defaults :
    ({} : SvgAttrs).contentScriptType = "application/ecmascript" ∧
    ({} : SvgAttrs).contentStyleType = "text/css" ∧ ({} : SvgAttrs).baseProfile = "none" ∧
    ({} : SvgAttrs).zoomAndPanMagnify = true ∧ ({} : SvgAttrs).width = none :=
  ⟨rfl, rfl, rfl, rfl, rfl⟩

/-- `x`/`y` are ignored on the outermost `svg`. -/
def svgOrigin (isOutermost : Bool) (x y : Rat) : Point := if isOutermost then ⟨0, 0⟩ else ⟨x, y⟩

theorem outermost_ignores_xy (x y : Rat) : svgOrigin true x y = ⟨0, 0⟩ ∧ svgOrigin false x y = ⟨x, y⟩ :=
  ⟨rfl, rfl⟩

/-- Screen transform from `currentScale` and `currentTranslate`. -/
def screenTransform (scale tx ty : Rat) : Mat := (Mat.translate tx ty).concat (Mat.scale scale scale)

/-- Zooming by `s₂` after `(s₁, t)` scales both the content and the existing pan; the
    identity state is `(1, 0, 0)`. -/
theorem zoom_pan_rules (s1 s2 tx ty : Rat) :
    screenTransform 1 0 0 = Mat.id ∧
    (Mat.scale s2 s2).concat (screenTransform s1 tx ty) = screenTransform (s2 * s1) (s2 * tx) (s2 * ty) := by
  constructor
  · ext <;> simp only [screenTransform, Mat.concat, Mat.translate, Mat.scale, Mat.id] <;> grind
  · ext <;> simp only [screenTransform, Mat.concat, Mat.translate, Mat.scale] <;> grind

/-- `zoomAndPan="disable"` makes user zoom/pan a no-op. -/
def applyUserZoom (magnify : Bool) (cur : Rat × Rat × Rat) (s : Rat) : Rat × Rat × Rat :=
  if magnify then (cur.1 * s, cur.2.1 * s, cur.2.2 * s) else cur

/-- With `zoomAndPan="magnify"` successive user zooms compose multiplicatively; with
    `disable` every user zoom is a no-op. -/
theorem zoom_disabled (cur : Rat × Rat × Rat) (s t : Rat) :
    applyUserZoom false cur s = cur ∧
    applyUserZoom true (applyUserZoom true cur s) t = applyUserZoom true cur (s * t) := by
  refine ⟨rfl, ?_⟩
  obtain ⟨a, b, c⟩ := cur
  simp only [applyUserZoom, ite_true, Prod.mk.injEq]; refine ⟨?_, ?_, ?_⟩ <;> grind

/-- Rendering gate for `externalResourcesRequired`. -/
def mayRender (required : Bool) (resourcesAvailable : Bool) : Bool := !required || resourcesAvailable

theorem external_resources_gate :
    mayRender false false = true ∧ mayRender true false = false ∧ mayRender true true = true := by
  decide

/-- `id` uniqueness within a document. -/
def idsValid (ids : List String) : Bool := decide ids.Nodup

/-- Documents are `svg` rooted in the SVG namespace. -/
def svgNamespace : String := "http://www.w3.org/2000/svg"

def rootIsSvg (ns name : String) : Bool := ns == svgNamespace && name == "svg"

theorem document_rules :
    idsValid ["a", "b"] = true ∧ idsValid ["a", "a"] = false ∧
    rootIsSvg "http://www.w3.org/2000/svg" "svg" = true ∧ rootIsSvg "" "svg" = false := by decide

/-- `SVGSVGElement.suspendRedraw` handles: each call returns a fresh id; `unsuspendRedraw(id)`
    removes it; `unsuspendRedrawAll` clears all; redraw is suspended iff some handle is live. -/
structure RedrawState where
  next : Nat
  live : List Nat
  deriving Repr, DecidableEq

def suspendRedraw (s : RedrawState) : RedrawState × Nat := (⟨s.next + 1, s.next :: s.live⟩, s.next)
def unsuspendRedraw (s : RedrawState) (id : Nat) : RedrawState := { s with live := s.live.erase id }
def unsuspendAll (s : RedrawState) : RedrawState := { s with live := [] }
def suspended (s : RedrawState) : Bool := !s.live.isEmpty

theorem redraw_handles (s : RedrawState) (h : s.live = []) :
    suspended (suspendRedraw s).1 = true ∧
    suspended (unsuspendRedraw (suspendRedraw s).1 (suspendRedraw s).2) = false ∧
    suspended (unsuspendAll s) = false := by
  simp [suspendRedraw, unsuspendRedraw, unsuspendAll, suspended, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Struct"
  [ ⟨``svg_defaults, .spec, s, "spec:struct.html#SVGElement", "-",
      ["coords.IntrinsicSizing#1", "coords.IntrinsicSizing#2", "struct.SVGElement", "element.svg", "attribute.version", "attribute.baseProfile",
       "attribute.contentScriptType", "attribute.contentStyleType", "attribute.zoomAndPan",
       "struct.NewDocument", "struct.NewDocumentOverview", "struct.Chapter"],
      "svg attribute defaults (version 1.1, ecmascript, text/css, magnify, 100%)."⟩,
    ⟨``outermost_ignores_xy, .spec, s, "spec:struct.html#SVGElement", "-",
      ["struct.SVGElement", "attribute.x", "attribute.y"],
      "x and y have no effect on the outermost svg element."⟩,
    ⟨``zoom_pan_rules, .spec, s, "spec:struct.html#InterfaceSVGSVGElement", "-",
      ["struct.InterfaceSVGSVGElement", "interact.EnableZoomAndPanControls"],
      "currentScale/currentTranslate compose as translate * scale; identity at (1,0,0)."⟩,
    ⟨``zoom_disabled, .spec, s, "spec:interact.html#EnableZoomAndPanControls", "-",
      ["interact.EnableZoomAndPanControls", "attribute.zoomAndPan", "types.InterfaceSVGZoomAndPan"],
      "zoomAndPan=disable makes user zoom and pan no-ops."⟩,
    ⟨``external_resources_gate, .spec, s, "spec:struct.html#ExternalResourcesRequired", "-",
      ["struct.ExternalResourcesRequired", "attribute.externalResourcesRequired",
       "types.InterfaceSVGExternalResourcesRequired"],
      "externalResourcesRequired=true suspends rendering until resources are available."⟩,
    ⟨``document_rules, .spec, s, "spec:struct.html#InterfaceSVGDocument", "-",
      ["struct.InterfaceSVGDocument", "struct.InterfaceGetSVGDocument", "struct.CommonAttributes",
       "struct.Core.attrib", "attribute.id", "intro.NamespaceAndDTDIdentifiers"],
      "ids are unique; the root element is svg in the SVG namespace."⟩,
    ⟨``redraw_handles, .spec, s, "spec:struct.html#InterfaceSVGSVGElement", "-",
      ["struct.InterfaceSVGSVGElement", "struct.DOMInterfaces"],
      "suspendRedraw handles: suspended iff a handle is live."⟩ ]

end SvgSkiaLean.Spec.Struct.Document

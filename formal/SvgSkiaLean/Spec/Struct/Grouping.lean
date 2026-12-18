import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Coords.ViewBox

/-!
  # SVG 1.1 §5.2–5.7 `g`, `defs`, `desc`/`title`, `symbol`, `image`

  * `g` groups; its children are rendered in document order;
  * `defs`, `symbol` (unless instanced), and the resource elements are never rendered directly,
    nor is anything inside them; `desc`/`title` are not rendered as graphics;
  * `image`: `width`/`height` negative = error, zero = disabled; a raster image is fitted into
    `(x, y, width, height)` like a `viewBox` of its intrinsic size (default `xMidYMid meet`,
    hence entirely visible inside the image rectangle).
-/

namespace SvgSkiaLean.Spec.Struct.Grouping
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Spec.Coords.PreserveAspectRatio

/-- Elements whose content is never rendered directly. -/
def neverRendered : List String :=
  ["defs", "symbol", "clipPath", "mask", "pattern", "marker", "linearGradient", "radialGradient",
   "filter", "font", "cursor", "desc", "title", "metadata", "style", "script"]

/-- Rendering membership from the ancestor chain (self first). -/
def directlyRendered (chain : List String) : Bool := chain.all (fun e => !neverRendered.contains e)

theorem defs_content_not_rendered (chain anc : List String) :
    directlyRendered (chain ++ "defs" :: anc) = false ∧
    directlyRendered (chain ++ "symbol" :: anc) = false ∧
    directlyRendered ["rect", "g", "svg"] = true ∧ directlyRendered ["title", "svg"] = false := by
  simp [directlyRendered, List.all_append, neverRendered]

/-- `g` paints its children in document order: the paint list is the concatenation. -/
def groupPaint {α : Type} (children : List (List α)) : List α := children.flatten

theorem group_order {α : Type} (a b : List α) (rest : List (List α)) :
    groupPaint (a :: b :: rest) = a ++ b ++ groupPaint rest := by
  simp [groupPaint, List.append_assoc]

/-- `image` sizing status. -/
def imageStatus (w h : Rat) : Option Bool := if w < 0 ∨ h < 0 then none else some (decide (0 < w ∧ 0 < h))

theorem image_status : imageStatus (-1) 1 = none ∧ imageStatus 0 5 = some false := by
  simp only [imageStatus]; constructor <;> (repeat' split) <;> simp_all <;> grind

/-- Raster placement: the image's pixel grid as a viewBox fitted into the image rectangle. -/
def imagePlacement (iw ih : Rat) (rect : Viewport) (par : PAR) :=
  preserveAspectRatioTransform ⟨0, 0, iw, ih⟩ rect par

/-- With the default `xMidYMid meet`, every image pixel lands inside the image rectangle. -/
theorem image_default_fits (iw ih : Rat) (rect : Viewport) (hw : 0 < iw) (hh : 0 < ih)
    (hW : 0 ≤ rect.w) (hH : 0 ≤ rect.h) (p : Point)
    (hp : 0 ≤ p.x ∧ p.x ≤ 0 + iw ∧ 0 ≤ p.y ∧ p.y ≤ 0 + ih) :
    let q := (imagePlacement iw ih rect PAR.default).map p
    rect.x ≤ q.x ∧ q.x ≤ rect.x + rect.w ∧ rect.y ≤ q.y ∧ q.y ≤ rect.y + rect.h :=
  SvgSkiaLean.Spec.Coords.ViewBox.meet_contains_viewbox ⟨0, 0, iw, ih⟩ rect false .mid .mid hw hh hW hH p hp

/-- For all sizes: an `image` is in error iff `width` or `height` is negative, and is drawn
  iff both are positive. -/
theorem image_status_iff (w h : Rat) :
    (imageStatus w h = none ↔ (w < 0 ∨ h < 0)) ∧ (imageStatus w h = some true ↔ (0 < w ∧ 0 < h)) := by
  unfold imageStatus
  by_cases hn : w < 0 ∨ h < 0
  · simp only [hn, ite_true, reduceCtorEq, false_iff]
    refine ⟨trivial, ?_⟩; grind
  · simp only [hn, ite_false, reduceCtorEq, Option.some.injEq, decide_eq_true_eq]
    exact ⟨by simp, trivial⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Struct"
  [ ⟨``defs_content_not_rendered, .spec, s, "spec:struct.html#DefsElement", "-",
      ["struct.DefsElement", "element.defs", "struct.Head", "struct.Overview",
       "struct.DescriptionAndTitleElements", "element.desc", "element.title",
       "struct.InterfaceSVGDefsElement", "struct.InterfaceSVGDescElement",
       "struct.InterfaceSVGTitleElement", "struct.SymbolElement"],
      "defs/symbol/resource content and desc/title are never rendered directly."⟩,
    ⟨``group_order, .spec, s, "spec:struct.html#GElement", "-",
      ["struct.GElement", "element.g", "struct.Groups", "struct.GroupsOverview",
       "struct.InterfaceSVGGElement"],
      "g renders its children in document order."⟩,
    ⟨``image_status_iff, .spec, s, "spec:struct.html#ImageElement", "-",
      ["struct.ImageElement#3", "element.image"],
      "For all sizes: image width/height negative is an error; both positive renders."⟩,
    ⟨``image_status, .spec, s, "spec:struct.html#ImageElement", "-",
      ["struct.ImageElement#3", "struct.ImageElement", "element.image", "attribute.width", "attribute.height"],
      "image width/height: negative is an error, zero disables rendering."⟩,
    ⟨``image_default_fits, .spec, s, "spec:struct.html#ImageElement", "-",
      ["coords.PreserveAspectRatioAttribute#1", "struct.ImageElement", "element.image", "struct.InterfaceSVGImageElement",
       "attribute.preserveAspectRatio"],
      "A raster image with default preserveAspectRatio lies inside the image rectangle."⟩ ]

end SvgSkiaLean.Spec.Struct.Grouping

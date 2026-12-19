import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §11.5 Visibility control and §11.7 rendering properties

  * `display: none` removes the element *and its subtree* from rendering (no bounding box);
    `display` is not inherited, but a `none` ancestor can never be overridden;
  * `visibility: hidden | collapse` hides the element but it still occupies the tree; it is
    inherited and a descendant may set `visible` again;
  * the rendering hint properties (`color-interpolation`, `color-rendering`,
    `shape-rendering`, `text-rendering`, `image-rendering`) as value tables.
-/

namespace SvgSkiaLean.Spec.Painting.Rendering

inductive Visibility | visible | hidden | collapse
  deriving Repr, DecidableEq

/-- Per-element specified style along the ancestor chain (self first). -/
structure NodeStyle where
  displayNone : Bool
  visibility : Option Visibility
  deriving Repr, DecidableEq

/-- Computed visibility: nearest specified value, initial `visible`. -/
def computedVisibility : List NodeStyle → Visibility
  | [] => .visible
  | n :: rest => n.visibility.getD (computedVisibility rest)

/-- Whether the element (head of the chain) is painted. -/
def isPainted (chain : List NodeStyle) : Bool :=
  chain.all (fun n => !n.displayNone) && computedVisibility chain == .visible

/-- Whether the element is part of the rendering tree (has geometry / a bounding box). -/
def inRenderTree (chain : List NodeStyle) : Bool := chain.all (fun n => !n.displayNone)

/-- A `display:none` ancestor hides the whole subtree; nothing below can override it. -/
theorem display_none_subtree (chain anc : List NodeStyle) (a : NodeStyle) (h : a.displayNone = true) :
    isPainted (chain ++ a :: anc) = false ∧ inRenderTree (chain ++ a :: anc) = false := by
  simp [isPainted, inRenderTree, List.all_append, h]

/-- A `visible` child of a `hidden` group is painted. -/
theorem visibility_override (anc : List NodeStyle) (hanc : anc.all (fun n => !n.displayNone) = true) :
    isPainted (⟨false, some .visible⟩ :: ⟨false, some .hidden⟩ :: anc) = true ∧
    isPainted (⟨false, none⟩ :: ⟨false, some .hidden⟩ :: anc) = false := by
  simp [isPainted, computedVisibility, hanc]

/-- Hidden elements stay in the render tree (they keep their bounding box). -/
theorem hidden_keeps_geometry (anc : List NodeStyle) (hanc : anc.all (fun n => !n.displayNone) = true) :
    inRenderTree (⟨false, some .hidden⟩ :: anc) = true ∧
    isPainted (⟨false, some .hidden⟩ :: anc) = false := by
  simp [isPainted, inRenderTree, computedVisibility, hanc]

/-- Any `display` value other than `none` (on the element and its ancestors) keeps the element
    in the rendering tree. -/
theorem display_other_rendered (anc : List NodeStyle) (v : Option Visibility)
    (hanc : anc.all (fun n => !n.displayNone) = true) :
    inRenderTree (⟨false, v⟩ :: anc) = true := by
  simp [inRenderTree, hanc]

/-- `(property, values, initial)` — all five hint properties are inherited. -/
def hintProperties : List (String × List String × String) :=
  [("color-interpolation", ["auto", "sRGB", "linearRGB"], "sRGB"),
   ("color-rendering", ["auto", "optimizeSpeed", "optimizeQuality"], "auto"),
   ("shape-rendering", ["auto", "optimizeSpeed", "crispEdges", "geometricPrecision"], "auto"),
   ("text-rendering", ["auto", "optimizeSpeed", "optimizeLegibility", "geometricPrecision"], "auto"),
   ("image-rendering", ["auto", "optimizeSpeed", "optimizeQuality"], "auto")]

/-- Every initial value is one of the property's values, values are distinct, and every
    property offers `auto` (no rendering hint) as an option. -/
theorem hint_properties_wellformed :
    hintProperties.all (fun p => p.2.1.contains p.2.2 && p.2.1.contains "auto") = true ∧
    hintProperties.all (fun p => decide p.2.1.Nodup) = true ∧
    (hintProperties.map (·.1)).Nodup := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let v := "spec:painting.html#VisibilityControl"
  let r := "spec:painting.html#RenderingProperties"
  [ ⟨``display_none_subtree, .spec, s, v, "-",
      ["painting.VisibilityControl#1", "painting.VisibilityControl", "property.display"],
      "display:none removes the element and its whole subtree; children cannot override."⟩,
    ⟨``visibility_override, .spec, s, v, "-",
      ["painting.VisibilityControl", "property.visibility"],
      "visibility is inherited, and a visible child of a hidden group is painted."⟩,
    ⟨``hidden_keeps_geometry, .spec, s, v, "-",
      ["painting.VisibilityControl", "property.visibility", "property.display"],
      "visibility:hidden elements are not painted but remain in the render tree."⟩,
    ⟨``display_other_rendered, .spec, s, v, "-", ["painting.VisibilityControl#2", "property.display"],
      "Any display value other than none keeps the element in the rendering tree."⟩,
    ⟨``hint_properties_wellformed, .spec, s, r, "-",
      ["painting.RenderingProperties", "painting.ColorInterpolationProperties",
       "painting.ColorRenderingProperty", "painting.ShapeRenderingProperty",
       "painting.TextRenderingProperty", "painting.ImageRenderingProperty",
       "property.color-interpolation", "property.color-rendering", "property.shape-rendering",
       "property.text-rendering", "property.image-rendering"],
      "Rendering hint properties: initial values valid, value sets distinct, auto offered."⟩ ]

end SvgSkiaLean.Spec.Painting.Rendering

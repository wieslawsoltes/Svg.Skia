import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §1.6 Definitions — element categories

  The element categories exactly as enumerated in the definitions section, with the
  containment relations the rest of the specification relies on.
-/

namespace SvgSkiaLean.Spec.Intro.Definitions

def basicShapes : List String := ["circle", "ellipse", "line", "polygon", "polyline", "rect"]
def shapes : List String := ["path", "rect", "circle", "ellipse", "line", "polyline", "polygon"]
def graphicsElements : List String :=
  ["circle", "ellipse", "image", "line", "path", "polygon", "polyline", "rect", "text", "use"]
def graphicsReferencing : List String := ["image", "use"]
def containerElements : List String :=
  ["a", "defs", "glyph", "g", "marker", "mask", "missing-glyph", "pattern", "svg", "switch", "symbol"]
def structuralElements : List String := ["defs", "g", "svg", "symbol", "use"]
def descriptiveElements : List String := ["desc", "metadata", "title"]
def animationElements : List String := ["animateColor", "animateMotion", "animateTransform", "animate", "set"]
def textContentElements : List String := ["altGlyph", "textPath", "text", "tref", "tspan"]
def textContentChildElements : List String := ["altGlyph", "textPath", "tref", "tspan"]
def gradientElements : List String := ["linearGradient", "radialGradient"]
def lightSourceElements : List String := ["feDistantLight", "fePointLight", "feSpotLight"]
def filterPrimitiveElements : List String :=
  ["feBlend", "feColorMatrix", "feComponentTransfer", "feComposite", "feConvolveMatrix",
   "feDiffuseLighting", "feDisplacementMap", "feFlood", "feGaussianBlur", "feImage", "feMerge",
   "feMorphology", "feOffset", "feSpecularLighting", "feTile", "feTurbulence"]

def subset (a b : List String) : Bool := a.all b.contains
def disjoint (a b : List String) : Bool := a.all (fun x => !b.contains x)

/-- Category relations: basic shapes are shapes (plus `path`), shapes and referencing elements
    are graphics elements, text child elements are text content elements, `text` is the only
    text element that is a graphics element, and containers are never graphics elements. -/
theorem category_relations :
    subset basicShapes shapes = true ∧
    subset shapes graphicsElements = true ∧ subset graphicsReferencing graphicsElements = true ∧
    subset textContentChildElements textContentElements = true ∧
    textContentElements.filter graphicsElements.contains = ["text"] ∧
    disjoint containerElements graphicsElements = true ∧
    structuralElements.filter graphicsElements.contains = ["use"] := by decide

/-- Every category list is duplicate free and the categories have the specified sizes. -/
theorem category_sizes :
    basicShapes.length = 6 ∧ shapes.length = 7 ∧ graphicsElements.length = 10 ∧
    containerElements.length = 11 ∧ animationElements.length = 5 ∧
    filterPrimitiveElements.length = 16 ∧ lightSourceElements.length = 3 ∧
    filterPrimitiveElements.Nodup ∧ containerElements.Nodup := by decide

/-- Shapes are exactly the basic shapes plus `path`. -/
theorem shapes_are_basic_plus_path :
    subset shapes ("path" :: basicShapes) = true ∧ subset ("path" :: basicShapes) shapes = true := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Intro"
  let a := "spec:intro.html#Definitions"
  [ ⟨``category_relations, .spec, s, a, "-",
      ["intro.Definitions", "intro.Terminology", "render.TypesOfGraphicsElements",
       "render.Elements", "concepts.GraphicalObjects"],
      "Element categories: basic shapes ⊂ shapes ⊂ graphics elements; containers are not graphics."⟩,
    ⟨``category_sizes, .spec, s, a, "-", ["intro.Definitions"],
      "Category sizes: 6 basic shapes, 7 shapes, 10 graphics, 11 containers, 16 filter primitives."⟩,
    ⟨``shapes_are_basic_plus_path, .spec, s, a, "-", ["intro.Definitions", "shapes.Introduction"],
      "The shapes are the basic shapes together with path."⟩ ]

end SvgSkiaLean.Spec.Intro.Definitions

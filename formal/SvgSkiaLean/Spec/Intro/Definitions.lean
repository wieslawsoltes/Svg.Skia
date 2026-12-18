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

/-- Property assignment: a CSS declaration overrides a presentation attribute. -/
def computed {V : Type} (presAttr css : Option V) (initial : V) : V := (css.orElse fun _ => presAttr).getD initial

/-- A *property* is a parameter of rendering: output depends on its computed value only, not on
  the mechanism (presentation attribute or style sheet) that assigned it. -/
theorem property_is_rendering_parameter {V R : Type} (render : V → R) (v init : V) :
    render (computed (some v) none init) = render (computed none (some v) init) ∧
    (∀ a : V, render (computed (some a) (some v) init) = render v) ∧
    render (computed (none : Option V) none init) = render init := by
  simp [computed]

/-- A node of a parent document: names of its ancestors (root first) and its own name. -/
structure Node where
  ancestors : List String
  name : String
  deriving DecidableEq, Repr

/-- In the SVG context: at or below the rootmost `svg`, and not inside a `foreignObject`. -/
def inSvgContext (n : Node) : Bool :=
  match (n.ancestors ++ [n.name]).dropWhile (· != "svg") with
  | [] => false
  | p => !(p.dropLast.contains "foreignObject")

/-- An SVG user agent processes exactly the nodes in the SVG context. -/
def processed (doc : List Node) : List Node := doc.filter inSvgContext

theorem svg_context_processed (doc : List Node) :
    (∀ n ∈ doc, inSvgContext n = true → n ∈ processed doc) ∧
    inSvgContext ⟨["html", "body"], "svg"⟩ = true ∧
    inSvgContext ⟨["html", "body", "svg", "g"], "rect"⟩ = true ∧
    inSvgContext ⟨["html"], "body"⟩ = false ∧
    inSvgContext ⟨["svg", "foreignObject"], "div"⟩ = false ∧
    inSvgContext ⟨["svg"], "foreignObject"⟩ = true := by
  refine ⟨fun n hn h => List.mem_filter.mpr ⟨hn, h⟩, by decide, by decide, by decide, by decide,
    by decide⟩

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
      "The shapes are the basic shapes together with path."⟩,
    ⟨``property_is_rendering_parameter, .spec, s, a, "-", ["intro.Definitions#1"],
      "Properties parameterise rendering independently of how they are assigned."⟩,
    ⟨``svg_context_processed, .spec, s, a, "-", ["intro.Definitions#2"],
      "Every element of the SVG context is processed; ancestors and foreignObject content are not."⟩ ]

end SvgSkiaLean.Spec.Intro.Definitions

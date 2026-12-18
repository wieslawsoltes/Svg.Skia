import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs — `use` dimensions, images and symbols

  * Geometry bounds union the children's (transformed) bounds when the element is not a path itself.
  * `use` width/height (SVG 1.1 §5.6): missing or non-positive values take the referenced
    `symbol`/`svg` dimension, else `100%`.
  * `<image>` (§5.7): no `href` or a failed conditional/`display` test makes the node non-renderable;
    self-referencing and unloadable images fall back to the opt-in placeholder; referenced SVG
    documents of implicit size (`100%`×`100%`, not `data:`) use the image viewport.
  * `<symbol>` instantiation: viewBox or the `use` size as viewport; `refX`/`refY` shift the content
    so the reference point lands on `(x, y)`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerUseImage

/-! ## Geometry bounds -/

def unionBox (a b : Int × Int × Int × Int) : Int × Int × Int × Int :=
  (min a.1 b.1, min a.2.1 b.2.1, max a.2.2.1 b.2.2.1, max a.2.2.2 b.2.2.2)

/-- `TryGetElementGeometryBounds`: own path bounds, else the union of non-empty child bounds. -/
def geometryBounds (own : Option (Int × Int × Int × Int)) (children : List (Int × Int × Int × Int)) : Option (Int × Int × Int × Int) :=
  match own with
  | some b => some b
  | none => children.foldl (fun acc c => some (match acc with | some a => unionBox a c | none => c)) none

theorem own_path_bounds (b : Int × Int × Int × Int) (cs : List (Int × Int × Int × Int)) : geometryBounds (some b) cs = some b := rfl

theorem childless_no_bounds : geometryBounds none [] = none := rfl

theorem single_child_bounds (c : Int × Int × Int × Int) : geometryBounds none [c] = some c := rfl

/-! ## use dimensions -/

/-- `ResolveUseDimension`. -/
def useDimension (explicit : Bool) (value : Int) (referenced : Option Int) (hundredPercent : Int) : Int :=
  match referenced with
  | some r => if (!explicit || value ≤ 0) && r > 0 then r else if value > 0 then value else hundredPercent
  | none => if value > 0 then value else hundredPercent

theorem explicit_use_dimension_wins (v : Int) (r : Option Int) (p : Int) (h : 0 < v) : useDimension true v r p = v := by
  unfold useDimension; split <;> (try split) <;> (try split) <;> simp_all <;> omega

theorem missing_use_dimension_from_symbol (v r p : Int) (h : 0 < r) : useDimension false v (some r) p = r := by
  simp [useDimension, h]

theorem default_use_dimension (p : Int) : useDimension false 0 none p = p := by simp [useDimension]

/-- `TryGetReferencedUseDimension`: symbols with explicit sizes and nested `svg` sizes only. -/
inductive Ref | symbol (size : Option Int) | svg (size : Int) | other

def referencedDimension : Ref → Option Int
  | .symbol (some s) => if s > 0 then some s else none
  | .symbol none => none
  | .svg s => if s > 0 then some s else none
  | .other => none

theorem unsized_symbol_no_dimension : referencedDimension (.symbol none) = none := rfl

theorem shape_reference_no_dimension : referencedDimension .other = none := rfl

/-! ## Images -/

inductive ImageOutcome | notRenderable | placeholder | image | document
  deriving DecidableEq, Repr

/-- `TryCompileDirectImageNode` outcome. -/
def imageOutcome (renderable hasHref selfReference loaded isDocument placeholderOk : Bool) : ImageOutcome :=
  if !renderable || !hasHref then .notRenderable
  else if selfReference || !loaded then (if placeholderOk then .placeholder else .notRenderable)
  else if isDocument then .document else .image

theorem missing_href_not_rendered (r s l d p : Bool) : imageOutcome r false s l d p = .notRenderable := by
  cases r <;> rfl

theorem self_reference_not_loaded (l d : Bool) : imageOutcome true true true l d false = .notRenderable := rfl

theorem unloadable_uses_placeholder (s d : Bool) : imageOutcome true true s false d true = .placeholder := by
  cases s <;> rfl

theorem raster_image_rendered : imageOutcome true true false true false true = .image := rfl

/-- `ShouldUseReferencedSvgViewport` / `HasImplicitDocumentSize`. -/
def usesImageViewport (isData : Bool) (widthPercent heightPercent : Option Int) : Bool :=
  !isData && widthPercent == some 100 && heightPercent == some 100

theorem data_uri_own_viewport (w h : Option Int) : usesImageViewport true w h = false := rfl

theorem implicit_size_uses_viewport : usesImageViewport false (some 100) (some 100) = true := rfl

theorem fixed_size_document_own_viewport : usesImageViewport false none (some 100) = false := rfl

/-- `CompileEmbeddedImageSceneNode` / `CompileEmbeddedSvgDocumentImageSceneNode`: nothing when the
    referenced document fails to compile or records no picture. -/
def embedded (compiled : Bool) (picture : Option Nat) : Option Nat := if compiled then picture else none

theorem failed_embedded_document (p : Option Nat) : embedded false p = none := rfl

theorem empty_embedded_picture : embedded true none = none := rfl

/-! ## Symbols -/

/-- `GetSymbolChildViewport`: the viewBox when valid, else the `use` size, else empty. -/
def symbolViewport (viewBox : Option (Int × Int × Int × Int)) (w h : Int) : Option (Int × Int × Int × Int) :=
  match viewBox with
  | some (x, y, vw, vh) => if vw > 0 ∧ vh > 0 then some (x, y, vw, vh) else if w > 0 ∧ h > 0 then some (0, 0, w, h) else none
  | none => if w > 0 ∧ h > 0 then some (0, 0, w, h) else none

theorem symbol_view_box_wins (x y vw vh w h : Int) (h1 : 0 < vw) (h2 : 0 < vh) :
    symbolViewport (some (x, y, vw, vh)) w h = some (x, y, vw, vh) := by
  simp [symbolViewport, h1, h2]

theorem unsized_symbol_empty_viewport (w : Int) : symbolViewport none w 0 = none := by simp [symbolViewport]

/-- `ApplySymbolReferencePoint`: the shift that moves the mapped reference point onto `(x, y)`. -/
def refShift (hasRefX hasRefY : Bool) (x y mappedX mappedY : Int) : Int × Int :=
  (if hasRefX then x - mappedX else 0, if hasRefY then y - mappedY else 0)

theorem ref_point_lands_on_position (x y mx my : Int) :
    let d := refShift true true x y mx my
    mx + d.1 = x ∧ my + d.2 = y := by simp [refShift]; omega

theorem no_ref_no_shift (x y mx my : Int) : refShift false false x y mx my = (0, 0) := rfl

/-- `CompileDirectSymbolReferenceNode`: excluded symbols produce no node. -/
def symbolNode (passesConditions canDraw : Bool) : Bool := passesConditions && canDraw

theorem excluded_symbol_no_node (d : Bool) : symbolNode false d = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part04.cs"
  [ ⟨``own_path_bounds, .impl, s, f, "L17-L47", [],
      "A path element's bounds are its own geometry bounds."⟩,
    ⟨``childless_no_bounds, .impl, s, f, "L17-L47", [],
      "A container without geometry has no bounds."⟩,
    ⟨``single_child_bounds, .impl, s, f, "L17-L47", [],
      "A single child's bounds are the container's bounds."⟩,
    ⟨``explicit_use_dimension_wins, .impl, s, f, "L66-L84", ["struct.UseElement"],
      "Explicit positive use dimensions are kept."⟩,
    ⟨``missing_use_dimension_from_symbol, .impl, s, f, "L66-L84", ["struct.UseElement"],
      "Missing use dimensions come from the referenced symbol or svg."⟩,
    ⟨``default_use_dimension, .impl, s, f, "L66-L84", ["struct.UseElement"],
      "Otherwise use dimensions default to 100%."⟩,
    ⟨``unsized_symbol_no_dimension, .impl, s, f, "L86-L116", [],
      "A symbol without size provides no dimension."⟩,
    ⟨``shape_reference_no_dimension, .impl, s, f, "L86-L116", [],
      "Shapes provide no use dimension."⟩,
    ⟨``missing_href_not_rendered, .impl, s, f, "L118-L329", ["struct.ImageElement"],
      "An image without href is not rendered."⟩,
    ⟨``self_reference_not_loaded, .impl, s, f, "L118-L329", ["struct.ImageElement"],
      "Self-referencing images are not loaded."⟩,
    ⟨``unloadable_uses_placeholder, .impl, s, f, "L118-L329", [],
      "Unloadable images use the placeholder when enabled."⟩,
    ⟨``raster_image_rendered, .impl, s, f, "L118-L329", ["struct.ImageElement"],
      "Loaded raster images are rendered."⟩,
    ⟨``excluded_symbol_no_node, .impl, s, f, "L331-L424", ["struct.ConditionalProcessing"],
      "Conditionally excluded symbols produce no node."⟩,
    ⟨``symbol_view_box_wins, .impl, s, f, "L426-L442", ["struct.SymbolElement"],
      "A symbol's viewBox defines its child viewport."⟩,
    ⟨``unsized_symbol_empty_viewport, .impl, s, f, "L426-L442", [],
      "A symbol without viewBox or size has an empty viewport."⟩,
    ⟨``ref_point_lands_on_position, .impl, s, f, "L444-L482", ["struct.SymbolElement"],
      "refX/refY move the reference point onto the use position."⟩,
    ⟨``no_ref_no_shift, .impl, s, f, "L444-L482", [],
      "Without refX/refY the symbol is not shifted."⟩,
    ⟨``failed_embedded_document, .impl, s, f, "L484-L530", [],
      "Embedded documents that fail to compile render nothing."⟩,
    ⟨``empty_embedded_picture, .impl, s, f, "L532-L578", [],
      "Embedded SVG images without a picture render nothing."⟩,
    ⟨``data_uri_own_viewport, .impl, s, f, "L580-L588", [],
      "data: SVG images keep their own viewport."⟩,
    ⟨``implicit_size_uses_viewport, .impl, s, f, "L590-L596", ["struct.ImageElement"],
      "SVG images sized 100%×100% use the image viewport."⟩,
    ⟨``fixed_size_document_own_viewport, .impl, s, f, "L590-L596", [],
      "Explicitly sized SVG images keep their own size."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerUseImage

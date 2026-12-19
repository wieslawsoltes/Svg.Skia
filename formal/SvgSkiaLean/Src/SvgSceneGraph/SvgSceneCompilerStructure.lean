import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs — foreignObject, structural bounds, viewports, `use`

  * `foreignObject` (SVG 1.1 §23.3): needs positive `width` and `height`; `x`/`y` default to 0.
  * Structural bounds: own geometry united with displayed children's transformed bounds; total
    transforms are re-propagated to the whole subtree (children and mask) when they change.
  * Viewports (§7.9): the outermost `svg` sits at the origin; nested `svg` establishes `(x, y, w, h)`;
    children use the viewBox when valid, else the size, else the parent viewport.
  * `use` (§5.6): the referenced content is translated by `(x, y)` (symbols place it through their
    own viewport); missing or recursive references are not rendered; context-paint bounds follow
    the referenced geometry.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerStructure

/-! ## foreignObject -/

def foreignBounds (x y : Option Int) (w h : Option Int) : Option (Int × Int × Int × Int) :=
  match w, h with
  | some w, some h => if w > 0 ∧ h > 0 then some (x.getD 0, y.getD 0, w, h) else none
  | _, _ => none

theorem foreign_object_needs_size (x y : Option Int) (h : Option Int) : foreignBounds x y none h = none := rfl

theorem foreign_object_default_origin (w h : Int) (hw : 0 < w) (hh : 0 < h) :
    foreignBounds none none (some w) (some h) = some (0, 0, w, h) := by
  simp [foreignBounds, hw, hh]

theorem zero_size_foreign_object (x y : Option Int) (h : Int) : foreignBounds x y (some 0) (some h) = none := by
  simp [foreignBounds]

/-- `TryGetForeignObjectUnit`: blank, unparsable, empty or `none` values are absent. -/
def foreignUnit (blank : Bool) (parsed : Option Int) : Option Int := if blank then none else parsed

theorem blank_foreign_unit (p : Option Int) : foreignUnit true p = none := rfl

/-! ## Structural bounds and transforms -/

/-- `CalculateDirectStructuralBounds` on 1-D extents `(lo, hi)`: display:none children are skipped. -/
def structuralBounds (own : Option (Int × Int)) (children : List (Bool × Option (Int × Int))) : Option (Int × Int) :=
  children.foldl (fun acc (hidden, b) =>
    if hidden then acc else match b with
      | none => acc
      | some c => some (match acc with | some a => (min a.1 c.1, max a.2 c.2) | none => c)) own

theorem hidden_children_ignored (own : Option (Int × Int)) (b : Int × Int) : structuralBounds own [(true, some b)] = own := rfl

theorem bounds_contain_own (lo hi clo chi : Int) :
    ∃ r, structuralBounds (some (lo, hi)) [(false, some (clo, chi))] = some r ∧ r.1 ≤ lo ∧ hi ≤ r.2 := by
  refine ⟨(min lo clo, max hi chi), rfl, by omega, by omega⟩

/-- `FinalizeDirectStructuralBounds`: children are refreshed only when the total transform changed. -/
def needsRefresh {M : Type} [DecidableEq M] (previous current : M) : Bool := previous != current

theorem unchanged_transform_no_refresh {M : Type} [DecidableEq M] (m : M) : needsRefresh m m = false := by
  simp [needsRefresh]

/-- `RefreshChildTotalTransforms` / `RefreshNodeTotalTransforms`: total = parent ∘ local (composition
    as function application), applied to children and the mask node. -/
def totalTransform {α : Type} (parent local_ : α → α) : α → α := parent ∘ local_

theorem identity_parent_keeps_local {α : Type} (l : α → α) : totalTransform id l = l := rfl

theorem refresh_composes {α : Type} (p a b : α → α) : totalTransform (totalTransform p a) b = totalTransform p (a ∘ b) := rfl

/-! ## Viewports -/

/-- `GetFragmentViewport`: the outermost `svg` ignores `x`/`y`. -/
def fragmentViewport (isRoot : Bool) (x y w h : Int) (parent : Option (Int × Int × Int × Int)) : Option (Int × Int × Int × Int) :=
  let ox := if isRoot then 0 else x
  let oy := if isRoot then 0 else y
  if w > 0 ∧ h > 0 then some (ox, oy, w, h) else parent

theorem root_fragment_at_origin (x y w h : Int) (p : Option (Int × Int × Int × Int)) (hw : 0 < w) (hh : 0 < h) :
    fragmentViewport true x y w h p = some (0, 0, w, h) := by
  simp [fragmentViewport, hw, hh]

theorem unsized_fragment_parent_viewport (r : Bool) (x y h : Int) (p : Option (Int × Int × Int × Int)) :
    fragmentViewport r x y 0 h p = p := by simp [fragmentViewport]

/-- `GetChildViewport`: non-`svg` elements pass the viewport through. -/
def childViewport (isFragment : Bool) (viewBox : Option (Int × Int × Int × Int)) (w h : Int) (parent : Int × Int × Int × Int) : Int × Int × Int × Int :=
  if !isFragment then parent
  else match viewBox with
    | some (vx, vy, vw, vh) => if vw > 0 ∧ vh > 0 then (vx, vy, vw, vh) else if w > 0 ∧ h > 0 then (0, 0, w, h) else parent
    | none => if w > 0 ∧ h > 0 then (0, 0, w, h) else parent

theorem group_keeps_viewport (vb : Option (Int × Int × Int × Int)) (w h : Int) (p : Int × Int × Int × Int) :
    childViewport false vb w h p = p := rfl

theorem view_box_defines_child_viewport (vx vy vw vh w h : Int) (p : Int × Int × Int × Int) (h1 : 0 < vw) (h2 : 0 < vh) :
    childViewport true (some (vx, vy, vw, vh)) w h p = (vx, vy, vw, vh) := by
  simp [childViewport, h1, h2]

/-! ## Direct element dispatch and use -/

inductive Elem | use | image | text | shape | other
  deriving DecidableEq, Repr

/-- `TryCompileDirectElementNode`: which direct compiler handles the element (`none` = not direct). -/
def directCompiler : Elem → Option Elem
  | .other => none
  | e => some e

theorem other_elements_not_direct : directCompiler .other = none := rfl

/-- Direct shapes without paintable geometry stay in the tree but are not renderable. -/
def shapeRenderable (renderable : Bool) (pathEmpty : Bool) (keep : Bool) : Bool := renderable && !pathEmpty && keep

theorem empty_path_not_renderable (r k : Bool) : shapeRenderable r true k = false := by cases r <;> rfl

/-- `TryCompileDirectUseNode`: a missing, recursive or excluded reference renders nothing. -/
def useRenderable (renderable hasReference recursive compiled : Bool) : Bool := renderable && hasReference && !recursive && compiled

theorem missing_reference_not_rendered (r c : Bool) (rec : Bool) : useRenderable r false rec c = false := by
  cases r <;> rfl

theorem recursive_use_not_rendered (r h c : Bool) : useRenderable r h true c = false := by
  cases r <;> cases h <;> rfl

/-- `ResolveUseTransform`: `(x, y)` translates everything but symbols. -/
def useTranslation (referencesSymbol : Bool) (x y : Int) : Int × Int := if referencesSymbol then (0, 0) else (x, y)

theorem symbol_not_translated (x y : Int) : useTranslation true x y = (0, 0) := rfl

theorem shape_translated (x y : Int) : useTranslation false x y = (x, y) := rfl

/-- `HasExplicitUseDimension`: an attribute or a non-blank computed style value. -/
def explicitUseDimension (attr : Bool) (computed : Option String) : Bool := attr || computed.any (!·.isEmpty)

theorem attribute_is_explicit (c : Option String) : explicitUseDimension true c = true := rfl

/-- `CreateUseContextPaintBounds`: referenced geometry offset by `(x, y)`, else the use box. -/
def contextPaintBounds (geometry : Option (Int × Int × Int × Int)) (x y w h : Int) : Int × Int × Int × Int :=
  match geometry with
  | some (l, t, gw, gh) => (x + l, y + t, gw, gh)
  | none => (x, y, w, h)

theorem context_bounds_follow_geometry (l t gw gh x y w h : Int) :
    contextPaintBounds (some (l, t, gw, gh)) x y w h = (x + l, y + t, gw, gh) := rfl

theorem context_bounds_default_box (x y w h : Int) : contextPaintBounds none x y w h = (x, y, w, h) := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part03.cs"
  [ ⟨``foreign_object_needs_size, .impl, s, f, "L17-L43", ["extend.ForeignObjectElement"],
      "foreignObject without width renders nothing."⟩,
    ⟨``foreign_object_default_origin, .impl, s, f, "L17-L43", ["extend.ForeignObjectElement"],
      "foreignObject x/y default to 0."⟩,
    ⟨``zero_size_foreign_object, .impl, s, f, "L17-L43", ["extend.ForeignObjectElement"],
      "A zero-width foreignObject renders nothing."⟩,
    ⟨``blank_foreign_unit, .impl, s, f, "L45-L62", [],
      "Blank foreignObject lengths are absent."⟩,
    ⟨``hidden_children_ignored, .impl, s, f, "L75-L103", ["property.display"],
      "display:none children do not contribute bounds."⟩,
    ⟨``bounds_contain_own, .impl, s, f, "L75-L103", [],
      "Structural bounds contain the node's own bounds."⟩,
    ⟨``unchanged_transform_no_refresh, .perf, s, f, "L105-L122", [],
      "Unchanged total transforms are not re-propagated."⟩,
    ⟨``identity_parent_keeps_local, .impl, s, f, "L124-L135", ["coords.NestedTransformations"],
      "An identity parent keeps the local transform."⟩,
    ⟨``refresh_composes, .impl, s, f, "L137-L154", ["coords.NestedTransformations"],
      "Total transforms compose down the tree."⟩,
    ⟨``root_fragment_at_origin, .impl, s, f, "L156-L178", ["struct.SVGElement"],
      "The outermost svg ignores x and y."⟩,
    ⟨``unsized_fragment_parent_viewport, .impl, s, f, "L156-L178", [],
      "An unsized svg uses the parent viewport."⟩,
    ⟨``group_keeps_viewport, .impl, s, f, "L180-L207", ["coords.EstablishingANewViewport"],
      "Non-svg elements keep the viewport."⟩,
    ⟨``view_box_defines_child_viewport, .impl, s, f, "L180-L207", ["coords.ViewBoxAttribute"],
      "A valid viewBox defines the child viewport."⟩,
    ⟨``other_elements_not_direct, .impl, s, f, "L209-L399", [],
      "Unsupported elements are not compiled directly."⟩,
    ⟨``empty_path_not_renderable, .impl, s, f, "L209-L399", [],
      "Direct shapes with empty paths are not renderable."⟩,
    ⟨``missing_reference_not_rendered, .impl, s, f, "L401-L532", ["struct.UseElement"],
      "use without a resolvable reference renders nothing."⟩,
    ⟨``recursive_use_not_rendered, .impl, s, f, "L401-L532", ["struct.UseElement"],
      "Recursive use references render nothing."⟩,
    ⟨``symbol_not_translated, .impl, s, f, "L534-L549", ["struct.UseElement"],
      "Symbols are positioned by their viewport, not an extra translation."⟩,
    ⟨``shape_translated, .impl, s, f, "L534-L549", ["struct.UseElement"],
      "use x/y translate the referenced content."⟩,
    ⟨``attribute_is_explicit, .impl, s, f, "L551-L556", [],
      "A width/height attribute is explicit."⟩,
    ⟨``context_bounds_follow_geometry, .impl, s, f, "L558-L578", [],
      "Context-paint bounds follow the referenced geometry."⟩,
    ⟨``context_bounds_default_box, .impl, s, f, "L558-L578", [],
      "Without geometry the use box is the context-paint bounds."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerStructure

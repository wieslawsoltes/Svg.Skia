import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part02.cs — node compilation dispatch and structural nodes

  * `GetElementTypeName`: stable type names (subclasses map to their SVG base type).
  * `CompileElementNode`: direct element, then structural, then non-rendering compilers; DOM children
    are compiled only for `svg`/`g`/`a`.
  * Non-rendering elements (defs content, `clipPath`, `mask`, `marker`, `symbol`, `foreignObject`, …)
    produce non-renderable placeholder nodes (SVG 1.1 §14.3.5/§11.6: never rendered directly).
  * Structural nodes (§5.2–5.4): a failed conditional test or `display:none` suppresses the whole
    subtree; `visibility:hidden` only makes the container itself non-renderable (children may
    override it, §14.4.3). `svg` elements clip to their viewport unless `overflow` is visible/auto.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerNodes

/-! ## Type names -/

inductive Elem | document | fragment | group | anchor | switch | use | symbol | image | foreignObject
  | clipPath | mask | marker | defs | rect | path | text | linearGradient | filter | custom (name : String)
  deriving DecidableEq, Repr

def typeName : Elem → String
  | .document => "SvgDocument" | .fragment => "SvgFragment" | .group => "SvgGroup" | .anchor => "SvgAnchor"
  | .switch => "SvgSwitch" | .use => "SvgUse" | .symbol => "SvgSymbol" | .image => "SvgImage"
  | .foreignObject => "SvgForeignObject" | .clipPath => "SvgClipPath" | .mask => "SvgMask"
  | .marker => "SvgMarker" | .defs => "SvgDefinitionList" | .rect => "SvgRectangle" | .path => "SvgPath"
  | .text => "SvgText" | .linearGradient => "SvgLinearGradientServer" | .filter => "SvgFilter"
  | .custom n => n

theorem builtin_type_names_distinct :
    [Elem.document, .fragment, .group, .anchor, .switch, .use, .symbol, .image, .foreignObject,
     .clipPath, .mask, .marker, .defs, .rect, .path, .text, .linearGradient, .filter].map typeName |>.Nodup := by
  decide

theorem custom_type_name (n : String) : typeName (.custom n) = n := rfl

/-! ## Dispatch -/

inductive Compiler | element | structural | nonRendering | none
  deriving DecidableEq, Repr

/-- `CompileElementNode`: the first compiler that accepts the element wins. -/
def dispatch (elementOk structuralOk nonRenderingOk : Bool) : Compiler :=
  if elementOk then .element else if structuralOk then .structural else if nonRenderingOk then .nonRendering else .none

theorem element_compiler_first (s n : Bool) : dispatch true s n = .element := rfl

theorem uncompilable_none : dispatch false false false = .none := rfl

/-- DOM children are compiled for `svg`, `g` and `a` only (`ShouldCompileDomChildren`). -/
def compilesDomChildren : Elem → Bool | .document | .fragment | .group | .anchor => true | _ => false

theorem use_children_not_dom (_u : Unit) : compilesDomChildren .use = false ∧ compilesDomChildren .switch = false := ⟨rfl, rfl⟩

/-! ## Non-rendering elements -/

def isStructural : Elem → Bool | .document | .fragment | .group | .anchor | .switch => true | _ => false

/-- `TryCompileDirectNonRenderingNode`: accepts symbols, foreignObject and non-visual, non-structural elements. -/
def nonRenderingAccepts (e : Elem) (isVisual : Bool) : Bool :=
  e == .foreignObject || e == .symbol || (!isVisual && !isStructural e)

theorem structural_not_non_rendering (v : Bool) : nonRenderingAccepts .group v = false := by cases v <;> rfl

theorem defs_non_rendering : nonRenderingAccepts .defs false = true := rfl

inductive NodeKind | mask | fragment | marker | container
  deriving DecidableEq, Repr

def nonRenderingKind : Elem → NodeKind | .mask => .mask | .symbol => .fragment | .marker => .marker | _ => .container

/-- Non-rendering nodes are never renderable themselves. -/
def nonRenderingRenderable (_e : Elem) : Bool := false

theorem clip_path_never_rendered_directly : nonRenderingRenderable .clipPath = false ∧ nonRenderingKind .clipPath = .container := ⟨rfl, rfl⟩

/-! ## Structural nodes -/

structure Flags where
  renderable : Bool
  suppressSubtree : Bool
  deriving DecidableEq, Repr

/-- Groups and switches. -/
def containerFlags (passesConditions visible displayed : Bool) : Flags :=
  ⟨passesConditions && visible && displayed, !passesConditions || !displayed⟩

theorem hidden_group_children_may_show : containerFlags true false true = ⟨false, false⟩ := rfl

theorem display_none_group_suppressed (c v : Bool) : (containerFlags c v false).suppressSubtree = true := by cases c <;> rfl

theorem failed_condition_suppressed (v d : Bool) : (containerFlags false v d).suppressSubtree = true := rfl

/-- Documents and nested `svg`: a failed conditional test suppresses the subtree. -/
def fragmentFlags (passesConditions : Bool) : Flags := ⟨passesConditions, !passesConditions⟩

theorem excluded_svg_suppressed : fragmentFlags false = ⟨false, true⟩ := rfl

/-- Anchors are always rendered containers. -/
def anchorFlags : Flags := ⟨true, false⟩

theorem anchor_rendered : anchorFlags.renderable = true := rfl

/-- `svg` overflow clipping. -/
inductive Overflow | visible | auto | inherit | hidden | scroll
  deriving DecidableEq, Repr

def svgClips : Overflow → Bool | .visible | .auto | .inherit => false | _ => true

theorem svg_clips_by_default : svgClips .hidden = true := rfl

/-- `CreateDirectStructuralNode`: the compilation root key is the element's own when it is a boundary. -/
def rootKey (ownBoundary : Bool) (own inherited : Option String) : Option String := if ownBoundary then own else inherited

theorem boundary_owns_root_key (o i : Option String) : rootKey true o i = o := rfl

theorem inherited_root_key (o i : Option String) : rootKey false o i = i := rfl

/-- `FinalizeDirectStructuralNode`: which finaliser runs. -/
inductive Finalizer | fragment | group | anchor | switch | foreignObject | none
  deriving DecidableEq, Repr

def finalizer : Elem → Finalizer
  | .document | .fragment => .fragment | .group => .group | .anchor => .anchor | .switch => .switch
  | .foreignObject => .foreignObject | _ => .none

theorem document_finalized_as_fragment : finalizer .document = .fragment := rfl

/-- `FinalizeDirectForeignObjectNode`: explicit bounds, else the children's structural bounds. -/
def foreignObjectBounds {R : Type} (explicit : Option R) (structural : R) : R := explicit.getD structural

theorem foreign_object_explicit_bounds {R : Type} (b s : R) : foreignObjectBounds (some b) s = b := rfl

theorem foreign_object_structural_fallback {R : Type} (s : R) : foreignObjectBounds none s = s := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part02.cs"
  [ ⟨``builtin_type_names_distinct, .impl, s, f, "L17-L57", [],
      "Built-in element type names are distinct."⟩,
    ⟨``custom_type_name, .impl, s, f, "L17-L57", [],
      "Other elements use their runtime type name."⟩,
    ⟨``element_compiler_first, .impl, s, f, "L59-L181", [],
      "The direct element compiler takes precedence."⟩,
    ⟨``uncompilable_none, .impl, s, f, "L59-L181", [],
      "Elements no compiler accepts produce no node."⟩,
    ⟨``use_children_not_dom, .impl, s, f, "L59-L181", ["struct.UseElement"],
      "use and switch do not compile their DOM children generically."⟩,
    ⟨``structural_not_non_rendering, .impl, s, f, "L183-L247", [],
      "Structural elements are not non-rendering placeholders."⟩,
    ⟨``defs_non_rendering, .impl, s, f, "L183-L247", ["struct.DefsElement"],
      "defs is a non-rendering element."⟩,
    ⟨``clip_path_never_rendered_directly, .impl, s, f, "L183-L247", ["masking.EstablishingANewClippingPath"],
      "clipPath content is never rendered directly."⟩,
    ⟨``hidden_group_children_may_show, .impl, s, f, "L249-L428", ["property.visibility"],
      "visibility:hidden on a group does not suppress its children."⟩,
    ⟨``display_none_group_suppressed, .impl, s, f, "L249-L428", ["property.display"],
      "display:none suppresses the group's subtree."⟩,
    ⟨``failed_condition_suppressed, .impl, s, f, "L249-L428", ["struct.ConditionalProcessing"],
      "Failed conditional processing suppresses the subtree."⟩,
    ⟨``excluded_svg_suppressed, .impl, s, f, "L249-L428", ["struct.ConditionalProcessing"],
      "An excluded svg element renders nothing."⟩,
    ⟨``anchor_rendered, .impl, s, f, "L249-L428", ["element.a"],
      "Anchors are rendered containers."⟩,
    ⟨``svg_clips_by_default, .impl, s, f, "L249-L428", ["masking.OverflowAndClipProperties"],
      "svg clips to its viewport with overflow hidden."⟩,
    ⟨``boundary_owns_root_key, .impl, s, f, "L430-L473", [],
      "A compilation boundary uses its own key."⟩,
    ⟨``inherited_root_key, .impl, s, f, "L430-L473", [],
      "Other nodes inherit the compilation root key."⟩,
    ⟨``document_finalized_as_fragment, .impl, s, f, "L475-L503", [],
      "Documents are finalised like svg fragments."⟩,
    ⟨``foreign_object_explicit_bounds, .impl, s, f, "L588-L603", ["extend.ForeignObjectElement"],
      "foreignObject uses its explicit bounds."⟩,
    ⟨``foreign_object_structural_fallback, .impl, s, f, "L588-L603", [],
      "Without explicit bounds foreignObject uses its children's bounds."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerNodes

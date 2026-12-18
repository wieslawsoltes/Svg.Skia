import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneRenderer.cs — `RenderNodeToCanvasCore`: `display`

  SVG 1.1 §11.5 (`display`): `display: none` removes the element and its children from the
  rendering tree; any other value renders the element.

  * `SvgSceneCompiler` sets `node.IsDisplayNone = string.Equals(visualElement.Display?.Trim(),
    "none", OrdinalIgnoreCase)` (src/Svg.SceneGraph/SvgSceneCompiler.cs).
  * `RenderNodeToCanvasCore` returns before emitting anything when `node.IsDisplayNone` (and the
    same for a suppressed subtree); otherwise it draws the node and recurses into its children.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererDisplay

/-- `display` values relevant to the renderer (`other` = every non-`none` keyword). -/
inductive Display | none | inline | block | other
  deriving DecidableEq, Repr

def isDisplayNone : Display → Bool
  | .none => true
  | _ => false

/-- A scene node: its own drawing commands and children. -/
inductive Node (C : Type) where
  | mk (display : Display) (suppressed : Bool) (own : List C) (children : List (Node C))

/-- `RenderNodeToCanvasCore` (command stream emitted for a node). -/
def render {C : Type} : Node C → List C
  | .mk d sup own children =>
    if isDisplayNone d then [] else if sup then [] else own ++ renderAll children
where
  renderAll : List (Node C) → List C
    | [] => []
    | n :: ns => render n ++ renderAll ns

/-- `display: none`: neither the element nor any descendant emits anything. -/
theorem display_none_not_rendered {C : Type} (own : List C) (sup : Bool) (cs : List (Node C)) :
    render (.mk .none sup own cs) = [] := by
  simp [render, isDisplayNone]

/-- Any other `display` value renders the element's own content, followed by its children. -/
theorem other_display_rendered {C : Type} (d : Display) (h : d ≠ .none) (own : List C)
    (cs : List (Node C)) :
    render (.mk d false own cs) = own ++ render.renderAll cs := by
  cases d <;> simp_all [render, isDisplayNone]

/-- A `display: none` child contributes nothing to its parent's rendering. -/
theorem display_none_child_skipped {C : Type} (d : Display) (h : d ≠ .none) (own : List C)
    (cs : List (Node C)) (cown : List C) (csup : Bool) (ccs : List (Node C)) :
    render (.mk d false own (.mk .none csup cown ccs :: cs)) = render (.mk d false own cs) := by
  cases d <;> simp_all [render, render.renderAll, isDisplayNone]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneRenderer"
  [ ⟨``display_none_not_rendered, .impl, s, "src/Svg.SceneGraph/SvgSceneRenderer.cs", "L169-L177",
      ["painting.VisibilityControl#1", "property.display"],
      "display:none renders neither the element nor its descendants."⟩,
    ⟨``other_display_rendered, .impl, s, "src/Svg.SceneGraph/SvgSceneRenderer.cs", "L169-L177", ["painting.VisibilityControl#2"],
      "Any display value other than none renders the element."⟩,
    ⟨``display_none_child_skipped, .impl, s, "src/Svg.SceneGraph/SvgSceneRenderer.Part01.cs", "L347-L357", ["painting.VisibilityControl#1"],
      "A display:none child contributes nothing to its parent's rendering."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneRendererDisplay

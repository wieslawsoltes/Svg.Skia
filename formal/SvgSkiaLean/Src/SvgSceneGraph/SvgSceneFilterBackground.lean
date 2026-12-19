import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs, SvgSceneFilterSource.cs — `BackgroundImage`
  and `BackgroundAlpha` inputs; filter layer

  SVG 1.1 §15.12–§15.13:
  * BackgroundImage/BackgroundAlpha may only be used when the document asked for them with
    `enable-background: new` on an ancestor container, which establishes a new (transparent black)
    background canvas into which the container's children are rendered in addition to the
    target;
  * when no background is available, processing continues and a transparent black image is
    provided.

  `GetInputFilter` (case `BackgroundImage`) returns `GetTransparentBlackImage` when background
  inputs are disabled, otherwise `SvgSceneFilterSource.BackgroundImage`: it walks the parents for
  the nearest node with `CreatesBackgroundLayer` (`enable-background: new`); none → `null` →
  transparent black; else it records `RenderBackgroundToCanvas(container, until: node)` — a
  separate pass over the container painting everything before the filtered node.
  The element itself is drawn inside the filter layer: `SaveFilterLayerToCanvas` before the
  content, `Restore` after it (src/Svg.SceneGraph/SvgSceneRenderer.cs).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterBackground

/-- `FindContainerParentBackground`: the nearest ancestor (innermost first) with `new`. -/
def findContainer {N : Type} : List (N × Bool) → Option N
  | [] => none
  | (n, creates) :: rest => if creates then some n else findContainer rest

/-- The background input: transparent black or the picture rendered from a container. -/
inductive Input (N : Type) | transparentBlack | rendered (container : N)

/-- `GetInputFilter(BackgroundImage)`. -/
def backgroundInput {N : Type} (enabled : Bool) (ancestors : List (N × Bool)) : Input N :=
  if !enabled then .transparentBlack else
  match findContainer ancestors with
  | some c => .rendered c
  | none => .transparentBlack

/-- Without an `enable-background: new` ancestor the background is never accessed: the input is
    transparent black and processing continues. -/
theorem no_new_ancestor_transparent {N : Type} (enabled : Bool) (ancestors : List (N × Bool))
    (h : ∀ p ∈ ancestors, p.2 = false) : backgroundInput enabled ancestors = .transparentBlack := by
  have : findContainer ancestors = none := by
    induction ancestors with
    | nil => rfl
    | cons p rest ih =>
      obtain ⟨n, b⟩ := p
      have hb : b = false := h (n, b) (by simp)
      simp [findContainer, hb, ih (fun q hq => h q (by simp [hq]))]
  cases enabled <;> simp [backgroundInput, this]

/-- With background inputs disabled by the host, a transparent black image is used. -/
theorem disabled_transparent {N : Type} (ancestors : List (N × Bool)) :
    backgroundInput false ancestors = (.transparentBlack : Input N) := rfl

/-- The nearest `enable-background: new` container supplies the background canvas. -/
theorem nearest_new_container_used {N : Type} (inner : List (N × Bool)) (c : N)
    (outer : List (N × Bool)) (h : ∀ p ∈ inner, p.2 = false) :
    backgroundInput true (inner ++ (c, true) :: outer) = .rendered c := by
  have : findContainer (inner ++ (c, true) :: outer) = some c := by
    induction inner with
    | nil => simp [findContainer]
    | cons p rest ih =>
      obtain ⟨n, b⟩ := p
      have hb : b = false := h (n, b) (by simp)
      simp [findContainer, hb, ih (fun q hq => h q (by simp [hq]))]
  simp [backgroundInput, this]

/-- `RenderBackgroundToCanvasCore`: the container's paint-order items before the filtered node. -/
def backgroundContent {I : Type} [DecidableEq I] (items : List I) (stop : I) : List I :=
  items.takeWhile (· ≠ stop)

/-- The background canvas holds exactly what the container painted before the element, and is
    rendered as a separate pass (the container's normal rendering is unchanged). -/
theorem background_is_prefix {I : Type} [DecidableEq I] (before after : List I) (node : I)
    (h : node ∉ before) : backgroundContent (before ++ node :: after) node = before := by
  unfold backgroundContent
  induction before with
  | nil => simp
  | cons x xs ih =>
    have hx : x ≠ node := fun e => h (by simp [e])
    have ihx := ih (fun hm => h (by simp [hm]))
    simp only [List.cons_append, List.takeWhile_cons, ne_eq, hx, not_false_eq_true,
      decide_true, ite_true] at ihx ⊢
    exact congrArg (x :: ·) ihx

/-! ## The filter layer -/

inductive Cmd (F C : Type) | saveLayer (f : F) | draw (c : C) | restore

/-- `RenderNodeToCanvasCore` with a filter payload: the content is drawn inside the filter layer. -/
def renderWithFilter {F C : Type} (filter : Option F) (content : List C) : List (Cmd F C) :=
  match filter with
  | some f => .saveLayer f :: content.map .draw ++ [.restore]
  | none => content.map .draw

/-- The referenced filter is applied to all of the element's drawing. -/
theorem filter_applied_to_content {F C : Type} (f : F) (content : List C) :
    renderWithFilter (some f) content = [.saveLayer f] ++ content.map .draw ++ [.restore] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``no_new_ancestor_transparent, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L121-L152",
      ["filters.AccessingBackgroundImage#1", "filters.AccessingBackgroundImage#3",
       "property.enable-background"],
      "Without enable-background:new on an ancestor, BackgroundImage is transparent black."⟩,
    ⟨``disabled_transparent, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L123-L129", ["filters.AccessingBackgroundImage#3"],
      "With background inputs disabled a transparent black image is provided."⟩,
    ⟨``nearest_new_container_used, .impl, "Svg.SceneGraph/SvgSceneFilterSource",
      "src/Svg.SceneGraph/SvgSceneFilterSource.cs", "L35-L91", ["filters.AccessingBackgroundImage#2"],
      "The nearest enable-background:new container supplies the background canvas."⟩,
    ⟨``background_is_prefix, .impl, "Svg.SceneGraph/SvgSceneRenderer",
      "src/Svg.SceneGraph/SvgSceneRenderer.cs", "L300-L338", ["filters.AccessingBackgroundImage#2"],
      "The background canvas holds the container's children painted before the element."⟩,
    ⟨``filter_applied_to_content, .impl, "Svg.SceneGraph/SvgSceneRenderer",
      "src/Svg.SceneGraph/SvgSceneRenderer.cs", "L278-L296",
      ["filters.FilterProperty#1", "property.filter", "render.FilteringPaintRegions#1"],
      "The element is drawn inside the layer of its referenced filter."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterBackground

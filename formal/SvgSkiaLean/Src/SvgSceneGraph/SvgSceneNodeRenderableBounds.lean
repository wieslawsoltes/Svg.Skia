import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs — renderable bounds of a subtree

  `GetRenderableBounds` and `GetRenderablePaintBounds`: the union of the (paint-inflated)
  transformed bounds of every renderable node in the subtree; empty bounds are ignored by the union.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeRenderableBounds

/-- Bounds as optional intervals; `none` is empty. -/
def unionNonEmpty (a b : Option (Rat × Rat)) : Option (Rat × Rat) :=
  match a, b with
  | some x, some y => some (min x.1 y.1, max x.2 y.2)
  | some x, none => some x
  | none, y => y

inductive N where
  | mk (renderable : Bool) (bounds : Option (Rat × Rat)) (children : List N)

/-- `GetRenderableBounds` (the paint variant passes inflated bounds). -/
def renderable (inflate : Rat × Rat → Rat × Rat) : Option N → Option (Rat × Rat)
  | none => none
  | some (.mk r b cs) =>
    cs.attach.foldl (fun acc ⟨c, _⟩ => unionNonEmpty acc (renderable inflate (some c))) (if r then b.map inflate else none)

theorem renderable_null (f : Rat × Rat → Rat × Rat) : renderable f none = none := by simp [renderable]

theorem renderable_leaf (f : Rat × Rat → Rat × Rat) (b : Rat × Rat) : renderable f (some (.mk true (some b) [])) = some (f b) := by
  simp [renderable]

theorem hidden_leaf_empty (b : Option (Rat × Rat)) : renderable id (some (.mk false b [])) = none := by
  simp [renderable]

theorem union_empty_left (b : Option (Rat × Rat)) : unionNonEmpty none b = b := by cases b <;> rfl

theorem union_contains (x y : Rat × Rat) : ∃ u, unionNonEmpty (some x) (some y) = some u ∧ u.1 ≤ x.1 ∧ x.2 ≤ u.2 := by
  refine ⟨_, rfl, ?_, ?_⟩
  · rw [Rat.min_def]; split <;> grind
  · rw [Rat.max_def]; split <;> grind

/-- Paint bounds inflate by half the stroke width. -/
def inflateBy (w : Rat) (b : Rat × Rat) : Rat × Rat := (b.1 - w / 2, b.2 + w / 2)

theorem paint_leaf (w : Rat) (b : Rat × Rat) :
    renderable (inflateBy w) (some (.mk true (some b) [])) = some (b.1 - w / 2, b.2 + w / 2) := by
  simp [renderable, inflateBy]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneNodeBoundsService"
  let f := "src/Svg.SceneGraph/SvgSceneNodeBoundsService.cs"
  [ ⟨``renderable_null, .impl, s, f, "L8-L23", [], "A missing node has empty bounds."⟩,
    ⟨``renderable_leaf, .impl, s, f, "L8-L23", [], "A renderable leaf has its transformed bounds."⟩,
    ⟨``hidden_leaf_empty, .impl, s, f, "L8-L23", [], "Non-renderable leaves contribute nothing."⟩,
    ⟨``union_contains, .impl, s, f, "L25-L43", [], "The union contains each part."⟩,
    ⟨``paint_leaf, .impl, s, f, "L25-L43", ["painting.StrokeProperties"], "Paint bounds include the stroke."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneNodeRenderableBounds

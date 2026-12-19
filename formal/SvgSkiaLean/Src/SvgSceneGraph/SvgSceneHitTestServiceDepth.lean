import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneHitTestService.cs — quantified laws

  Hit-test predicates and the post-order point/rectangle hit traversals.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneHitTestServiceDepth

structure Facts where
  hasHitTestPath : Bool
  supportsFill : Bool
  supportsStroke : Bool
  boundsW : Int
  boundsH : Int

/-- `IsTextPainted`. -/
def isTextPainted (n : Facts) : Bool := n.supportsFill || n.supportsStroke

/-- `UsesStructuralBounds`. -/
def usesStructuralBounds (n : Facts) : Bool := !n.hasHitTestPath && !n.supportsFill && !n.supportsStroke

/-- `HasHitTestGeometry` (`SKRect.IsEmpty` is a non-positive width or height). -/
def hasHitTestGeometry (n : Facts) : Bool := n.hasHitTestPath || !(n.boundsW ≤ 0 || n.boundsH ≤ 0)

theorem is_text_painted_iff (n : Facts) :
    isTextPainted n = true ↔ n.supportsFill = true ∨ n.supportsStroke = true := by
  simp [isTextPainted]

/-- Structural bounds are used exactly for nodes with no hit path and no fill/stroke hit
    support, so such nodes never count as painted text. -/
theorem uses_structural_bounds_iff (n : Facts) :
    (usesStructuralBounds n = true ↔
      n.hasHitTestPath = false ∧ n.supportsFill = false ∧ n.supportsStroke = false) ∧
    (usesStructuralBounds n = true → isTextPainted n = false) := by
  cases n with
  | mk p f s w h => cases p <;> cases f <;> cases s <;> simp [usesStructuralBounds, isTextPainted]

theorem has_hit_test_geometry_iff (n : Facts) :
    hasHitTestGeometry n = true ↔ n.hasHitTestPath = true ∨ (0 < n.boundsW ∧ 0 < n.boundsH) := by
  cases n with
  | mk p f s w h => cases p <;> simp [hasHitTestGeometry] <;> omega

/-- Scene nodes with the traversal facts: whether the subtree may be entered and whether the
    node itself is hit. -/
inductive HNode | mk (id : Nat) (canTraverse hit : Bool) (children : List HNode)

def HNode.hit : HNode → Bool | .mk _ _ h _ => h

mutual
/-- `HitTest(node, point, context)`: pruned post-order (children first, then the node). -/
def hitPoint : HNode → List HNode
  | n@(.mk _ c h ch) => if c then hitPointList ch ++ (if h then [n] else []) else []
def hitPointList : List HNode → List HNode
  | [] => []
  | t :: ts => hitPoint t ++ hitPointList ts
end

mutual
theorem hit_point_all_hit : (t : HNode) → ∀ x ∈ hitPoint t, x.hit = true
  | .mk i c h ch => by
    intro x hx
    have ih := hit_point_list_all_hit ch
    simp only [hitPoint] at hx
    split at hx
    · rcases List.mem_append.mp hx with hx | hx
      · exact ih x hx
      · split at hx
        · rename_i hh; simp at hx; subst hx; simpa [HNode.hit] using hh
        · simp at hx
    · simp at hx
theorem hit_point_list_all_hit : (ts : List HNode) → ∀ x ∈ hitPointList ts, x.hit = true
  | [] => by simp [hitPointList]
  | t :: ts => by
    intro x hx
    simp only [hitPointList, List.mem_append] at hx
    rcases hx with hx | hx
    · exact hit_point_all_hit t x hx
    · exact hit_point_list_all_hit ts x hx
end

/-- Every reported node is hit; a subtree that may not be traversed reports nothing; and a
    traversable node that is hit is reported last, after its descendants. -/
theorem hit_test_point_post_order (t : HNode) :
    (∀ x ∈ hitPoint t, x.hit = true) ∧
    (∀ i h ch, t = .mk i false h ch → hitPoint t = []) ∧
    (∀ i ch, t = .mk i true true ch → (hitPoint t).getLast? = some t) := by
  refine ⟨hit_point_all_hit t, ?_, ?_⟩
  · rintro i h ch rfl; simp [hitPoint]
  · rintro i ch rfl; simp [hitPoint]

mutual
/-- `HitTest(node, rect)`: unpruned post-order. -/
def hitRect : HNode → List HNode
  | n@(.mk _ _ h ch) => hitRectList ch ++ (if h then [n] else [])
def hitRectList : List HNode → List HNode
  | [] => []
  | t :: ts => hitRect t ++ hitRectList ts
end

mutual
def countHit : HNode → Nat
  | .mk _ _ h ch => countHitList ch + (if h then 1 else 0)
def countHitList : List HNode → Nat
  | [] => 0
  | t :: ts => countHit t + countHitList ts
end

mutual
theorem hit_rect_count : (t : HNode) → (hitRect t).length = countHit t
  | .mk i c h ch => by
    have := hit_rect_list_count ch
    cases h <;> simp [hitRect, countHit, this]
theorem hit_rect_list_count : (ts : List HNode) → (hitRectList ts).length = countHitList ts
  | [] => rfl
  | t :: ts => by
    have h1 := hit_rect_count t
    have h2 := hit_rect_list_count ts
    simp [hitRectList, countHitList, h1, h2]
end

/-- Rectangle hit testing reports exactly one entry per hit node in the subtree (it never
    prunes), with a hit root last. -/
theorem hit_test_rect_reports_every_hit (t : HNode) :
    (hitRect t).length = countHit t ∧
    (∀ i c ch, t = .mk i c true ch → (hitRect t).getLast? = some t) := by
  refine ⟨hit_rect_count t, ?_⟩
  rintro i c ch rfl; simp [hitRect]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneHitTestService"
  let f := "src/Svg.SceneGraph/SvgSceneHitTestService.cs"
  [ ⟨``is_text_painted_iff, .impl, s, f, "L81-L84", [], "Text counts as painted when it supports fill or stroke hit testing."⟩,
    ⟨``hit_test_point_post_order, .impl, s, f, "L86-L105", [], "Point hit testing reports only hit nodes, prunes blocked subtrees and lists parents last."⟩,
    ⟨``hit_test_rect_reports_every_hit, .impl, s, f, "L107-L121", [], "Rectangle hit testing reports every hit node exactly once, parents last."⟩,
    ⟨``has_hit_test_geometry_iff, .impl, s, f, "L403-L407", [], "Nodes have hit geometry when they have a hit path or non-empty bounds."⟩,
    ⟨``uses_structural_bounds_iff, .impl, s, f, "L420-L425", [], "Structural bounds are used exactly for nodes without hit path or paint hit support."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneHitTestServiceDepth

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneHitTestService.cs — `CanTraverseHitTestPoint`: clip, mask, filter

  SVG 1.1 §16.6: pointer events are captured over the rendered area of a clipped element but not
  over its clipped-out area; a mask is a pixel operation and does not affect hit testing; the
  `filter` property has no effect on pointer-events processing. `CanTraverseHitTestPoint`
  consults the subtree bounds, `Clip`, `InnerClip` and `ClipPath` — and nothing else: a node's
  mask and filter are never read by the hit-test service.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneHitTestClipping

/-- The parts of a scene node that the hit test can see, over an abstract point type. -/
structure Node (P : Type) where
  inBounds : P → Bool
  clip : Option (P → Bool)
  innerClip : Option (P → Bool)
  clipPath : Option (P → Bool)
  mask : Option (P → Bool)
  filter : Option Nat

def passes {P : Type} (c : Option (P → Bool)) (p : P) : Bool := (c.map (· p)).getD true

/-- `CanTraverseHitTestPoint`. -/
def canTraverse {P : Type} (n : Node P) (p : P) : Bool :=
  n.inBounds p && passes n.clip p && passes n.innerClip p && passes n.clipPath p

/-- Points in the clipped-out area are never hit. -/
theorem clipped_out_not_hit {P : Type} (n : Node P) (p : P) (c : P → Bool)
    (h : n.clipPath = some c) (hp : c p = false) : canTraverse n p = false := by
  simp [canTraverse, passes, h, hp]

/-- Inside the clip region, hits are captured exactly as without the clip. -/
theorem inside_clip_unchanged {P : Type} (n : Node P) (p : P) (c : P → Bool) (hp : c p = true) :
    canTraverse { n with clipPath := some c } p = canTraverse { n with clipPath := none } p := by
  simp [canTraverse, passes, hp]

/-- A mask never changes hit testing. -/
theorem mask_ignored {P : Type} (n : Node P) (m : Option (P → Bool)) (p : P) :
    canTraverse { n with mask := m } p = canTraverse n p := rfl

/-- The filter property never changes hit testing. -/
theorem filter_ignored {P : Type} (n : Node P) (f : Option Nat) (p : P) :
    canTraverse { n with filter := f } p = canTraverse n p := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneHitTestService"
  let file := "src/Svg.SceneGraph/SvgSceneHitTestService.cs"
  [ ⟨``clipped_out_not_hit, .impl, s, file, "L151-L184", ["interact.PointerEventsProperty#1", "masking.ClippingPaths", "masking.clipPath-geometry#2"],
      "Pointer events are not captured over the clipped-out area of an element."⟩,
    ⟨``inside_clip_unchanged, .impl, s, file, "L151-L184", ["interact.PointerEventsProperty#1"],
      "Pointer events are captured normally over the rendered (unclipped) area."⟩,
    ⟨``mask_ignored, .impl, s, file, "L151-L184", ["interact.PointerEventsProperty#2"],
      "Masks have no effect on hit testing."⟩,
    ⟨``filter_ignored, .impl, s, file, "L151-L184", ["interact.PointerEventsProperty#3"],
      "The filter property has no effect on pointer-events processing."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneHitTestClipping

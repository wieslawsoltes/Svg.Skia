import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # src/Svg.SceneGraph/SvgSceneHitTestService.cs — subtree pruning in hit testing.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneHitTestService

open SvgSkiaLean.Core.Models.Geometry

/-- A subtree's hit-test bounds enclose every descendant's hit region; `CanTraverseHitTestPoint`
    prunes the subtree when the point is outside them. Pruning is sound: no descendant can be hit. -/
theorem pruning_sound (bounds : Rect) (descendants : List (Point → Prop)) (p : Point)
    (henclose : ∀ d ∈ descendants, ∀ q, d q → bounds.containsPt q) (hout : ¬ bounds.containsPt p) :
    ∀ d ∈ descendants, ¬ d p := by
  intro d hd hp; exact hout (henclose d hd p hp)

/-- Clips further restrict hits: a point outside the clip prunes even inside the bounds. -/
theorem clip_restricts_hits (clip hit : Point → Prop) (p : Point) (h : ¬ clip p) : ¬ (clip p ∧ hit p) :=
  fun h' => h h'.1

/-- `display:none` / suppressed subtrees are never traversed. -/
def canTraverse (displayNone suppressed inBounds : Bool) : Bool := !displayNone && !suppressed && inBounds

theorem display_none_never_hit (s b : Bool) : canTraverse true s b = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneHitTestService"
  [
    ⟨``pruning_sound, .impl, s, "src/Svg.SceneGraph/SvgSceneHitTestService.cs", "L144-L175", ["interact.PointerEventsProperty"],
      "Bounds-based subtree pruning never drops a real hit."⟩,
    ⟨``clip_restricts_hits, .impl, s, "src/Svg.SceneGraph/SvgSceneHitTestService.cs", "L144-L175", ["masking.ClippingPaths"],
      "Clipped-out points are never hit."⟩,
    ⟨``display_none_never_hit, .impl, s, "src/Svg.SceneGraph/SvgSceneHitTestService.cs", "L144-L148", ["painting.DisplayProperty", "property.display"],
      "display:none subtrees are never hit."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneHitTestService

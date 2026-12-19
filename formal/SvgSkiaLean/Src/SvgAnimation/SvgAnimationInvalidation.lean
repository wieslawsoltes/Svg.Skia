import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Geometry

/-!
  # src/Svg.Animation/SvgAnimationInvalidation.cs — dirty-region invalidation.
-/

namespace SvgSkiaLean.Src.SvgAnimation.SvgAnimationInvalidation

open SvgSkiaLean.Core.Models.Geometry

/-- Invalidation unions old and new bounds of animated elements: both frames are repainted. -/
def invalidate (old new : Rect) : Rect := old.union new

theorem invalidation_covers_both (old new : Rect) :
    old.subset (invalidate old new) ∧ new.subset (invalidate old new) :=
  ⟨rect_union_contains_left old new, rect_union_contains_right old new⟩

theorem invalidation_commutative (a b : Rect) : invalidate a b = invalidate b a := rect_union_comm a b

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationInvalidation"
  [
    ⟨``invalidation_covers_both, .impl, s, "src/Svg.Animation/SvgAnimationInvalidation.cs", "L1-L80", ["animate.Introduction"],
      "Invalidation covers previous and new element bounds."⟩,
    ⟨``invalidation_commutative, .impl, s, "src/Svg.Animation/SvgAnimationInvalidation.cs", "L1-L80", [],
      "Invalidation union is order independent."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.SvgAnimationInvalidation

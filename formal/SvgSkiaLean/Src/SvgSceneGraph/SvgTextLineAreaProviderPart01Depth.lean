import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLineAreaProvider.Part01.cs — quantified laws

  Line-area fragments in flow order.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineAreaProviderPart01Depth

/-- `CopyIntervalsForFlow`: a copy, reversed for reversed inline order. -/
def copyForFlow {F : Type} (intervals : List F) (reverse : Bool) : List F :=
  if intervals = [] then [] else if !reverse || intervals.length ≤ 1 then intervals else intervals.reverse

/-- The copy holds exactly the given fragments, in inline order or reversed. -/
theorem copy_for_flow_order {F : Type} (intervals : List F) (reverse : Bool) :
    copyForFlow intervals reverse = (if reverse then intervals.reverse else intervals) ∧
    (copyForFlow intervals reverse).length = intervals.length := by
  have h : copyForFlow intervals reverse = (if reverse then intervals.reverse else intervals) := by
    unfold copyForFlow
    split
    · rename_i h; subst h; simp
    · split
      · rename_i h
        cases reverse
        · rfl
        · simp only [Bool.not_true, Bool.false_or, decide_eq_true_eq] at h
          match intervals, h with
          | [], _ => rfl
          | [_], _ => rfl
      · rename_i h; simp only [Bool.or_eq_true, Bool.not_eq_true', decide_eq_true_eq, not_or] at h
        simp [h.1]
  refine ⟨h, ?_⟩
  rw [h]; split <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLineAreaProvider.Part01"
  let f := "src/Svg.SceneGraph/SvgTextLineAreaProvider.Part01.cs"
  [ ⟨``copy_for_flow_order, .impl, s, f, "L80-L97", [], "Line-area fragments are copied in inline order, reversed for reversed flows."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineAreaProviderPart01Depth

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvgJavaScriptRuntime.cs — script event results.

  `SKSvgJavaScriptEventResult.NotExecuted` has every flag cleared.
  `SKSvg.CombineJavaScriptEventResults` (src/Svg.Skia/SKSvg.Model.cs) returns the other result
  when one side did not execute, and ORs the flags when both executed.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgJavaScriptEventResults

structure EventResult where
  executed : Bool
  mutated : Bool
  cancelBubble : Bool
  defaultPrevented : Bool
  deriving DecidableEq, Repr

def notExecuted : EventResult := ⟨false, false, false, false⟩

/-- `CombineJavaScriptEventResults`. -/
def merge (a b : EventResult) : EventResult :=
  if !a.executed then b
  else if !b.executed then a
  else ⟨true, a.mutated || b.mutated, a.cancelBubble || b.cancelBubble,
    a.defaultPrevented || b.defaultPrevented⟩

theorem not_executed_is_inert :
    notExecuted.mutated = false ∧ notExecuted.cancelBubble = false ∧ notExecuted.defaultPrevented = false :=
  ⟨rfl, rfl, rfl⟩

theorem merge_not_executed_left (r : EventResult) : merge notExecuted r = r := rfl

theorem merge_not_executed_right (r : EventResult) (h : r.executed = true) : merge r notExecuted = r := by
  obtain ⟨e, m, c, d⟩ := r; simp only at h; subst h; rfl

/-- Between executed handlers the combination is order independent. -/
theorem merge_comm_executed (a b : EventResult) (ha : a.executed = true) (hb : b.executed = true) :
    merge a b = merge b a := by
  obtain ⟨e1, m1, c1, d1⟩ := a; obtain ⟨e2, m2, c2, d2⟩ := b
  simp only at ha hb; subst ha hb
  cases m1 <;> cases m2 <;> cases c1 <;> cases c2 <;> cases d1 <;> cases d2 <;> rfl

theorem merge_assoc (a b c : EventResult) : merge (merge a b) c = merge a (merge b c) := by
  obtain ⟨e1, m1, c1, d1⟩ := a; obtain ⟨e2, m2, c2, d2⟩ := b; obtain ⟨e3, m3, c3, d3⟩ := c
  cases e1 <;> cases e2 <;> cases e3 <;> simp [merge, Bool.or_assoc]

/-- Once an executed handler prevents the default action, later handlers cannot re-enable it. -/
theorem default_prevented_sticky (a b : EventResult) (he : a.executed = true)
    (h : a.defaultPrevented = true) : (merge a b).defaultPrevented = true := by
  obtain ⟨e1, m1, c1, d1⟩ := a; obtain ⟨e2, m2, c2, d2⟩ := b
  simp only at he h; subst he h; cases e2 <;> simp [merge]

/-- Likewise for stopping propagation. -/
theorem cancel_bubble_sticky (a b : EventResult) (he : a.executed = true)
    (h : a.cancelBubble = true) : (merge a b).cancelBubble = true := by
  obtain ⟨e1, m1, c1, d1⟩ := a; obtain ⟨e2, m2, c2, d2⟩ := b
  simp only at he h; subst he h; cases e2 <;> simp [merge]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvgJavaScriptRuntime"
  let f := "src/Svg.Skia/SKSvgJavaScriptRuntime.cs"
  [
    ⟨``not_executed_is_inert, .impl, s, f, "L172-L178", ["script.EventHandling"],
      "NotExecuted neither mutates, cancels bubbling, nor prevents the default."⟩,
    ⟨``merge_not_executed_left, .impl, s, "src/Svg.Skia/SKSvg.Model.Part03.cs", "L367-L386", ["script.EventHandling"],
      "NotExecuted is a left identity for combining handler results."⟩,
    ⟨``merge_not_executed_right, .impl, s, "src/Svg.Skia/SKSvg.Model.Part03.cs", "L367-L386", ["script.EventHandling"],
      "NotExecuted is a right identity for executed handler results."⟩,
    ⟨``merge_comm_executed, .impl, s, "src/Svg.Skia/SKSvg.Model.Part03.cs", "L381-L385", [],
      "Combining executed handler results is order independent."⟩,
    ⟨``merge_assoc, .impl, s, "src/Svg.Skia/SKSvg.Model.Part03.cs", "L367-L386", [],
      "Combining handler results is associative."⟩,
    ⟨``default_prevented_sticky, .impl, s, "src/Svg.Skia/SKSvg.Model.Part03.cs", "L367-L386", ["script.EventHandling"],
      "A prevented default stays prevented."⟩,
    ⟨``cancel_bubble_sticky, .impl, s, "src/Svg.Skia/SKSvg.Model.Part03.cs", "L367-L386", ["interact.event-processing"],
      "A cancelled bubble stays cancelled."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgJavaScriptEventResults

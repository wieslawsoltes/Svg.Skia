import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Animation/Animation/SvgAnimationController.Part01.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart01Depth

/-- `ApplyRemovedFrameAttribute`: when an animation stops applying, the target's attribute goes
    back to its base value if the author wrote one, and is cleared otherwise. A missing target is
    left alone. Result: `none` = target missing, `some a` = the attribute afterwards. -/
def removedFrame (targetFound : Bool) (base : Option String) (explicit : Bool) : Option (Option String) :=
  if !targetFound then none
  else match base with
    | some v => some (if explicit then some v else none)
    | none => some none

theorem removed_frame_restores_base (base : Option String) (explicit : Bool) :
    removedFrame false base explicit = none ∧
    removedFrame true base explicit = some (if explicit then base else none) := by
  cases base <;> cases explicit <;> simp [removedFrame]

/-- `RequiresSelectorStyleReapplication`: only `class` and `style` change which selectors match. -/
def requiresReapply (name : String) : Bool := name == "class" || name == "style"

theorem requires_reapply_iff (name : String) :
    requiresReapply name = true ↔ name = "class" ∨ name = "style" := by
  simp [requiresReapply]

/-- `ResolveBeginInstances`: static timing with nothing scheduled returns the precomputed list; a
    binding already on the recursion stack resolves to no instances (cycle cut). -/
def resolveBegin (dynamic : Bool) (scheduled : List Nat) (guard : List String) (key : String)
    (statics computed : List Nat) : List Nat :=
  if !dynamic && scheduled.isEmpty then statics
  else if key ∈ guard then []
  else computed ++ scheduled

theorem resolve_begin_cases (dynamic : Bool) (scheduled : List Nat) (guard : List String) (key : String)
    (statics computed : List Nat) :
    (dynamic = false → scheduled = [] → resolveBegin dynamic scheduled guard key statics computed = statics) ∧
    (dynamic = true → key ∈ guard → resolveBegin dynamic scheduled guard key statics computed = []) := by
  constructor
  · intro h1 h2; subst h1; subst h2; simp [resolveBegin]
  · intro h1 h2; subst h1; simp [resolveBegin, h2]

/-- `TryResolveCurrentActiveIntervalDetailed`: active exactly when an interval resolves and the time
    lies in `[begin, end)`. -/
def activeAt (interval : Option (Rat × Rat)) (t : Rat) : Bool :=
  match interval with
  | some (b, e) => decide (b ≤ t) && decide (t < e)
  | none => false

theorem active_at_iff (interval : Option (Rat × Rat)) (t : Rat) :
    activeAt interval t = true ↔ ∃ b e, interval = some (b, e) ∧ b ≤ t ∧ t < e := by
  cases interval with
  | none => simp [activeAt]
  | some p =>
      obtain ⟨b, e⟩ := p
      simp only [activeAt, Bool.and_eq_true, decide_eq_true_eq, Option.some.injEq, Prod.mk.injEq]
      constructor
      · rintro ⟨h1, h2⟩; exact ⟨b, e, ⟨rfl, rfl⟩, h1, h2⟩
      · rintro ⟨b', e', ⟨rfl, rfl⟩, h1, h2⟩; exact ⟨h1, h2⟩

/-- `BuildAccessKeyEventDependents`: every binding contributes its begin and its end specs. -/
def dependents {β : Type} (bindings : List (List β × List β)) : List β :=
  bindings.flatMap (fun b => b.1 ++ b.2)

theorem dependents_mem {β : Type} (bindings : List (List β × List β)) (x : β) :
    x ∈ dependents bindings ↔ ∃ b ∈ bindings, x ∈ b.1 ∨ x ∈ b.2 := by
  simp [dependents]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part01.cs"
  [ ⟨``removed_frame_restores_base, .impl, s, f, "L134-L155", [], "Removing an animation restores the authored base value or clears the attribute."⟩,
    ⟨``requires_reapply_iff, .impl, s, f, "L157-L161", [], "Only class and style animations require selector style reapplication."⟩,
    ⟨``resolve_begin_cases, .impl, s, f, "L282-L307", [], "Static begin timing uses the precomputed list; cycles resolve to no instances."⟩,
    ⟨``active_at_iff, .impl, s, f, "L400-L414", [], "An animation is active exactly within a resolved interval's [begin, end)."⟩,
    ⟨``dependents_mem, .impl, s, f, "L549-L560", [], "Access-key dependents collect every binding's begin and end specs."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart01Depth

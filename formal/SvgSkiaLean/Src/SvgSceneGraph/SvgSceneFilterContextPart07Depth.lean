import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs — quantified laws

  `feComponentTransfer` picks the last transfer function per channel, identity otherwise.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart07Depth

inductive Channel | a | r | g | b
  deriving DecidableEq

/-- The child loop of `CreateComponentTransfer`: each `feFuncX` child replaces that channel's
    function (`none` is the identity function). -/
def selectFuncs {F : Type} (children : List (Channel × F)) : Channel → Option F :=
  children.foldl (fun sel c => fun ch => if ch = c.1 then some c.2 else sel ch) (fun _ => none)

theorem fold_select {F : Type} (children : List (Channel × F)) (sel : Channel → Option F) (ch : Channel) :
    children.foldl (fun sel c => fun ch => if ch = c.1 then some c.2 else sel ch) sel ch =
      match (children.reverse.find? (·.1 = ch)) with
      | some c => some c.2
      | none => sel ch := by
  induction children generalizing sel with
  | nil => simp
  | cons c cs ih =>
    simp only [List.foldl_cons, ih, List.reverse_cons, List.find?_append]
    cases (cs.reverse.find? (·.1 = ch)) with
    | some x => simp
    | none => by_cases h : ch = c.1 <;> simp [h, eq_comm]

/-- Each channel uses the last `feFuncX` child for it, and the identity when it has none;
    other channels' children never affect it. -/
theorem component_transfer_last_func {F : Type} (children : List (Channel × F)) (ch : Channel) :
    selectFuncs children ch = (children.reverse.find? (·.1 = ch)).map (·.2) ∧
    ((∀ c ∈ children, c.1 ≠ ch) → selectFuncs children ch = none) := by
  have h := fold_select children (fun _ => none) ch
  constructor
  · simp only [selectFuncs, h]; cases children.reverse.find? (·.1 = ch) <;> rfl
  · intro hall
    have : children.reverse.find? (·.1 = ch) = none := by
      rw [List.find?_eq_none]; intro x hx; simpa using hall x (List.mem_reverse.mp hx)
    simp only [selectFuncs, h, this]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext.Part07"
  let f := "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs"
  [ ⟨``component_transfer_last_func, .impl, s, f, "L216-L263", [], "Component transfer uses the last function child per channel and identity otherwise."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextPart07Depth

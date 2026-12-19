import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Animation/Animation/SvgAnimationController.Part04.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart04Depth

/-- `AddSelfSyncBeginInstance`: a self-synchronised begin (`id.begin+5s`, `id.end`, `id.repeat`) is
    added only if it lies strictly after the source begin, within the horizon, and is new. -/
def withinHorizon (horizon : Option Int) (c : Int) : Bool :=
  match horizon with
  | some h => decide (c ≤ h)
  | none => true

def addInstance (known : List Int) (horizon : Option Int) (eventTime sourceBegin offset : Int) :
    List Int :=
  let c := eventTime + offset
  if c ≤ sourceBegin ∨ withinHorizon horizon c = false ∨ c ∈ known then known else c :: known

theorem add_instance_spec (known : List Int) (horizon : Option Int) (eventTime sourceBegin offset : Int) :
    ∀ x ∈ addInstance known horizon eventTime sourceBegin offset,
      x ∈ known ∨ (x = eventTime + offset ∧ sourceBegin < x ∧ withinHorizon horizon x = true) := by
  intro x hx
  simp only [addInstance] at hx
  split at hx
  · exact Or.inl hx
  · rename_i h
    rcases List.mem_cons.mp hx with rfl | hx
    · refine Or.inr ⟨rfl, by omega, ?_⟩
      cases hw : withinHorizon horizon (eventTime + offset) <;> simp_all
    · exact Or.inl hx

/-- Adding the same candidate twice changes nothing the second time (no duplicate instances). -/
theorem add_instance_idempotent (known : List Int) (horizon : Option Int) (e s o : Int) :
    addInstance (addInstance known horizon e s o) horizon e s o = addInstance known horizon e s o := by
  unfold addInstance
  by_cases h : e + o ≤ s ∨ withinHorizon horizon (e + o) = false ∨ e + o ∈ known
  · simp only [h, ite_true]
  · simp only [h, ite_false]
    have : e + o ≤ s ∨ withinHorizon horizon (e + o) = false ∨ e + o ∈ (e + o) :: known :=
      Or.inr (Or.inr (List.mem_cons_self ..))
    simp only [this, ite_true]

/-- `AddSelfSyncBeginInstances`: only the animation's own `begin`/`end`/`repeat` events produce
    instances, and an `end` event only when the interval has an active end. -/
inductive Ev | beginEv | endEv | repeatEv | other

def candidates (ev : Ev) (isSelf : Bool) (beginT : Int) (activeEnd : Option Int) (repeats : List Int) :
    List Int :=
  if !isSelf then []
  else match ev with
    | .beginEv => [beginT]
    | .endEv => match activeEnd with | some e => [e] | none => []
    | .repeatEv => repeats
    | .other => []

theorem candidates_spec (ev : Ev) (b : Int) (ae : Option Int) (rs : List Int) :
    candidates ev false b ae rs = [] ∧ candidates .endEv true b none rs = [] ∧
    candidates .beginEv true b ae rs = [b] := by
  simp [candidates]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part04.cs"
  [ ⟨``candidates_spec, .impl, s, f, "L241-L301", [], "Only self begin/end/repeat events yield self-sync begins; end needs an active end."⟩,
    ⟨``add_instance_spec, .impl, s, f, "L303-L329", [], "A self-sync begin is added only after the source begin, within the horizon."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerPart04Depth

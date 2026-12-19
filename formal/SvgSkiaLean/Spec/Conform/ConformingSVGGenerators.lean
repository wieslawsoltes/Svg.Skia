import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §G.4 Conforming SVG generators: accessibility priorities

  An authoring-tool generator must always produce conforming fragments and meet every relevant
  ATAG Priority 1 checkpoint; Priorities 2 and 3 are encouraged but not required.
-/

namespace SvgSkiaLean.Spec.Conform.ConformingSVGGenerators

/-- An ATAG checkpoint: priority (1, 2 or 3) and whether the tool satisfies it. -/
abbrev Checkpoint := Nat × Bool

def generatorConforms (conformingOutput : Bool) (cps : List Checkpoint) : Bool :=
  conformingOutput && cps.all fun c => c.1 != 1 || c.2

/-- Drop (fail) every checkpoint of priority 2 or 3. -/
def failLowerPriorities (cps : List Checkpoint) : List Checkpoint :=
  cps.map fun c => (c.1, if c.1 = 1 then c.2 else false)

theorem priorities_two_three_not_required (o : Bool) (cps : List Checkpoint) :
    generatorConforms o (failLowerPriorities cps) = generatorConforms o cps := by
  simp only [generatorConforms, failLowerPriorities, List.all_map]
  congr 1
  apply List.all_congr rfl
  intro c
  by_cases h : c.1 = 1 <;> simp [h]

theorem priority_one_required (o : Bool) (pre post : List Checkpoint) :
    generatorConforms o (pre ++ (1, false) :: post) = false := by
  simp [generatorConforms]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:conform.html#ConformingSVGGenerators"
  [ ⟨``priorities_two_three_not_required, .spec, "Spec/Conform", a, "-",
      ["conform.ConformingSVGGenerators#1"],
      "Generator conformance does not depend on Priority 2/3 checkpoints."⟩,
    ⟨``priority_one_required, .spec, "Spec/Conform", a, "-", ["conform.ConformingSVGGenerators#1"],
      "Failing any Priority 1 checkpoint breaks generator conformance."⟩ ]

end SvgSkiaLean.Spec.Conform.ConformingSVGGenerators

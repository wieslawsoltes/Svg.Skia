import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLayoutPlanner.Part01.cs — quantified laws

  Wrapped block progression and resolved run creation.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlannerPart01Depth

inductive Flow | horizontal | verticalRightToLeftColumns | verticalLeftToRightColumns
  deriving DecidableEq

/-- `GetWrappedBlockProgression`. -/
def blockProgression (f : Flow) : Int := if f = .verticalRightToLeftColumns then -1 else 1

theorem block_progression_sign (f : Flow) :
    (blockProgression f = 1 ∨ blockProgression f = -1) ∧
    (blockProgression f = -1 ↔ f = .verticalRightToLeftColumns) := by
  cases f <;> simp [blockProgression]

/-- A bidi run reduced to what `CreateResolvedRuns` decides on: start and its cluster count. -/
structure BRun where
  start : Nat
  clusters : Nat

/-- The runs handed to `MergeAdjacentCompatibleRuns`: logical order sorts by start, empty runs
    are dropped, and nothing is produced without clusters. -/
def resolvedRuns (clusterCount : Nat) (visual : Bool) (runs : List BRun) : List BRun :=
  if clusterCount = 0 then []
  else
    let ordered := if visual then runs else runs.mergeSort (fun a b => decide (a.start ≤ b.start))
    ordered.filter (fun r => r.clusters > 0)

/-- Without clusters nothing is produced; every produced run has clusters; in logical order the
    runs are sorted by start; and the produced runs are a selection of the bidi runs. -/
theorem resolved_runs_order (clusterCount : Nat) (visual : Bool) (runs : List BRun) :
    (clusterCount = 0 → resolvedRuns clusterCount visual runs = []) ∧
    (∀ r ∈ resolvedRuns clusterCount visual runs, 0 < r.clusters ∧ r ∈ runs) ∧
    (visual = false → (resolvedRuns clusterCount visual runs).Pairwise (fun a b => a.start ≤ b.start)) := by
  refine ⟨fun h => by simp [resolvedRuns, h], fun r hr => ?_, fun hv => ?_⟩
  · unfold resolvedRuns at hr
    split at hr
    · simp at hr
    · simp only [List.mem_filter, decide_eq_true_eq] at hr
      refine ⟨hr.2, ?_⟩
      split at hr
      · exact hr.1
      · exact (List.mergeSort_perm runs _).subset hr.1
  · subst hv
    unfold resolvedRuns
    split
    · simp
    · simp only [Bool.false_eq_true, ↓reduceIte]
      have hs := List.pairwise_mergeSort (le := fun a b : BRun => decide (a.start ≤ b.start))
        (fun a b c h1 h2 => by simp only [decide_eq_true_eq] at *; omega)
        (fun a b => by simp only [Bool.or_eq_true, decide_eq_true_eq]; omega) runs
      have := hs.filter (fun r => decide (r.clusters > 0))
      exact this.imp (fun h => by simpa using h)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLayoutPlanner.Part01"
  let f := "src/Svg.SceneGraph/SvgTextLayoutPlanner.Part01.cs"
  [ ⟨``block_progression_sign, .impl, s, f, "L172-L175", [], "Wrapped lines progress -1 only for vertical right-to-left columns, else +1."⟩,
    ⟨``resolved_runs_order, .impl, s, f, "L443-L484", [], "Resolved runs have clusters, come from the bidi runs and are start-sorted in logical order."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlannerPart01Depth

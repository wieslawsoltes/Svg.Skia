import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLayoutPlanner.cs — quantified laws

  Line-scoped visual runs: which codepoints a line contains and how the line plan's runs are
  re-indexed into paragraph coordinates.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlannerDepth

structure Cp where
  start : Nat
  len : Nat
  cluster : Nat

structure VRun where
  index : Nat
  startCluster : Nat
  startChar : Nat

/-- `CreateLineScopedVisualRuns`: codepoints wholly inside `[start, start + length)` are laid
    out again (`plan`), and the line's runs are shifted back into paragraph coordinates. -/
def lineScopedRuns (plan : List Cp → List VRun) (cps : List Cp) (start length : Nat) : List VRun :=
  if cps = [] ∨ length = 0 then [] else
  match cps.filter (fun c => decide (start ≤ c.start) && decide (c.start + c.len ≤ start + length)) with
  | [] => []
  | first :: rest =>
    (plan (first :: rest)).mapIdx (fun i r => ⟨i, first.cluster + r.startCluster, start + r.startChar⟩)

/-- Runs are renumbered from 0 in visual order and start inside the line (at or after its first
    character); an empty range or a line without whole codepoints has no runs. -/
theorem line_scoped_runs_indexed (plan : List Cp → List VRun) (cps : List Cp) (start length : Nat) :
    (length = 0 → lineScopedRuns plan cps start length = []) ∧
    ((lineScopedRuns plan cps start length).map VRun.index =
      List.range (lineScopedRuns plan cps start length).length) ∧
    (∀ r ∈ lineScopedRuns plan cps start length, start ≤ r.startChar) := by
  refine ⟨fun h => by simp [lineScopedRuns, h], ?_, ?_⟩
  · unfold lineScopedRuns
    split
    · simp
    · split
      · simp
      · apply List.ext_getElem <;> simp
  · intro r hr
    unfold lineScopedRuns at hr
    split at hr
    · simp at hr
    · split at hr
      · simp at hr
      · simp only [List.mem_mapIdx] at hr
        obtain ⟨i, _, rfl⟩ := hr
        simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLayoutPlanner"
  let f := "src/Svg.SceneGraph/SvgTextLayoutPlanner.cs"
  [ ⟨``line_scoped_runs_indexed, .impl, s, f, "L248-L297", [], "Line-scoped runs are renumbered from 0 and start inside the line; empty ranges have none."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlannerDepth

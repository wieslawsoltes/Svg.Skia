import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part27.cs — quantified laws

  Binary search of the sequential run containing a cluster.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart27Depth

/-- The search loop of `GetSequentialRunIndex` (`ends[mid]` read with a default). -/
def search (ends : List Int) (cluster : Int) (low high : Int) : Int :=
  if h : low ≤ high then
    let mid := low + (high - low) / 2
    if cluster < ends.getD mid.toNat 0 then search ends cluster low (mid - 1)
    else search ends cluster (mid + 1) high
  else low
termination_by (high + 1 - low).toNat
decreasing_by all_goals omega

/-- `GetSequentialRunIndex`: the search result clamped to the last run. -/
def runIndex (ends : List Int) (cluster : Int) : Int :=
  min (search ends cluster 0 (ends.length - 1)) (ends.length - 1)

theorem search_bounds (ends : List Int) (cluster : Int) (low high : Int) (h0 : 0 ≤ low)
    (h1 : low ≤ high + 1) :
    low ≤ search ends cluster low high ∧ search ends cluster low high ≤ high + 1 := by
  rw [search.eq_def]
  split
  · rename_i hle
    simp only
    split
    · have := search_bounds ends cluster low (low + (high - low) / 2 - 1) h0 (by omega)
      omega
    · have := search_bounds ends cluster (low + (high - low) / 2 + 1) high (by omega) (by omega)
      omega
  · omega
termination_by (high + 1 - low).toNat
decreasing_by all_goals omega

/-- The run index always names an existing run (between 0 and the last run), and is `-1`
    only when there are no runs. -/
theorem run_index_in_range (ends : List Int) (cluster : Int) :
    (ends ≠ [] → 0 ≤ runIndex ends cluster ∧ runIndex ends cluster < ends.length) ∧
    (ends = [] → runIndex ends cluster = -1) := by
  constructor
  · intro hne
    have hl : 0 < ends.length := List.length_pos_iff.mpr hne
    have := search_bounds ends cluster 0 (ends.length - 1) (by omega) (by omega)
    unfold runIndex
    omega
  · rintro rfl
    unfold runIndex
    rw [search.eq_def]
    simp
    omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part27"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part27.cs"
  [ ⟨``run_index_in_range, .impl, s, f, "L384-L402", [], "The sequential run index always names an existing run."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart27Depth

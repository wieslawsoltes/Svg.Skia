import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Benchmarks.cs — quantified laws

  Benchmark entry points report zero work for failed operations.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerBenchmarksDepth

/-- `TryBenchmarkAlignedCodepointPlacements`: `(succeeded, placementCount)`. -/
def benchmarkAligned {P : Type} (result : Option (List P)) : Bool × Nat :=
  match result with
  | some ps => (true, ps.length)
  | none => (false, 0)

theorem benchmark_aligned_count {P : Type} (result : Option (List P)) :
    ((benchmarkAligned result).1 = false → (benchmarkAligned result).2 = 0) ∧
    (∀ ps, result = some ps → benchmarkAligned result = (true, ps.length)) := by
  cases result <;> simp [benchmarkAligned]

/-- `BenchmarkResolveTextPathGeometry`: number of path samples, 0 when unresolved. -/
def benchmarkTextPath {S : Type} (samples : Option (List S)) : Nat := (samples.map List.length).getD 0

theorem benchmark_text_path_count {S : Type} (samples : Option (List S)) :
    (samples = none → benchmarkTextPath samples = 0) ∧
    (0 < benchmarkTextPath samples → ∃ l, samples = some l ∧ l.length = benchmarkTextPath samples) := by
  cases samples <;> simp [benchmarkTextPath]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Benchmarks"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Benchmarks.cs"
  [ ⟨``benchmark_aligned_count, .impl, s, f, "L126-L146", [], "Failed aligned-placement benchmarks report zero placements."⟩,
    ⟨``benchmark_text_path_count, .impl, s, f, "L205-L210", [], "Unresolved text paths report zero samples; positive counts come from resolved geometry."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerBenchmarksDepth

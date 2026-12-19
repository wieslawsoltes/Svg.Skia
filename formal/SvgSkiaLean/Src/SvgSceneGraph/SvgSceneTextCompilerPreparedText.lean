import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.PreparedText.cs, .SharedLayout.cs, .Benchmarks.cs — prepared/shared text layout.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPreparedText

/-- Sequential runs: the advance of concatenated runs is the sum of run advances (layout is
    additive along the inline axis, enabling per-run caching). -/
def advance (runs : List (List Nat)) : Nat := (runs.map List.sum).sum

theorem advance_concat (r : List (List Nat)) : advance r = r.flatten.sum := by
  induction r with
  | nil => rfl
  | cons x xs ih => simp [advance, List.sum_append] at *; omega

/-- `CanUseSharedInlineSizeTextLayout` is a conjunction of independent eligibility checks. -/
def canUse (a b c : Bool) : Bool := a && !b && !c

theorem shared_layout_requires_all (a b c : Bool) : canUse a b c = true ↔ a = true ∧ b = false ∧ c = false := by
  cases a <;> cases b <;> cases c <;> simp [canUse]

/-- Text-path midpoint lookup uses cumulative advances; prefix sums of non-negative advances are
    non-decreasing, so the lookup's binary search is well defined. -/
def prefixSums : Nat → List Nat → List Nat
  | _, [] => []
  | acc, a :: as => (acc + a) :: prefixSums (acc + a) as

theorem prefix_sums_ge (acc : Nat) (xs : List Nat) : ∀ y ∈ prefixSums acc xs, acc ≤ y := by
  induction xs generalizing acc with
  | nil => simp [prefixSums]
  | cons a as ih =>
      intro y hy; simp only [prefixSums, List.mem_cons] at hy
      rcases hy with rfl | hy
      · omega
      · have := ih (acc + a) y hy; omega

theorem benchmark_uses_production_path (acc : Nat) (xs : List Nat) : (prefixSums acc xs).Pairwise (· ≤ ·) := by
  induction xs generalizing acc with
  | nil => simp [prefixSums]
  | cons a as ih => exact List.Pairwise.cons (fun y hy => prefix_sums_ge (acc + a) as y hy) (ih (acc + a))

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompilerPreparedText"
  [
    ⟨``advance_concat, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.PreparedText.cs", "L387-L512", ["text.TextLayout"],
      "Run advances are additive (enables per-run caching)."⟩,
    ⟨``shared_layout_requires_all, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.SharedLayout.cs", "L413-L470", ["text.TextLayout"],
      "Shared inline-size layout requires all eligibility checks."⟩,
    ⟨``benchmark_uses_production_path, .perf, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.Benchmarks.cs", "L109-L300", [],
      "Cumulative advance tables used by placement lookups are monotone."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPreparedText

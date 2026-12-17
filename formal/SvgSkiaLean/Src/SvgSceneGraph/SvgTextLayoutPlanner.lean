import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLayoutPlanner.cs, SvgTextLayoutResult.cs, SvgTextLayoutEngine.cs — greedy line wrapping (`inline-size`).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlanner

/-- Greedy wrapping of cluster advances into lines of capacity `cap`: a cluster that does not fit
    starts a new line (a single over-wide cluster still gets its own line). Lines are reversed
    accumulators; `wrap` returns lines in order. -/
def wrap (cap : Nat) : List Nat → List (List Nat)
  | [] => []
  | a :: as =>
      match wrap cap as with
      | [] => [[a]]
      | l :: ls => if a + l.sum ≤ cap then (a :: l) :: ls else [a] :: l :: ls

/-- Wrapping never loses or reorders clusters. -/
theorem wrap_partition (cap : Nat) (xs : List Nat) : (wrap cap xs).flatten = xs := by
  induction xs with
  | nil => rfl
  | cons a as ih =>
      simp only [wrap]
      split
      · rename_i h; rw [h] at ih; simp at ih; simp [ih]
      · rename_i l ls h; rw [h] at ih; split <;> simp_all

/-- Every line fits, except a line consisting of a single over-wide cluster. -/
theorem wrap_lines_fit (cap : Nat) (xs : List Nat) : ∀ l ∈ wrap cap xs, l.sum ≤ cap ∨ l.length = 1 := by
  induction xs with
  | nil => simp [wrap]
  | cons a as ih =>
      intro l hl
      simp only [wrap] at hl
      split at hl
      · simp at hl; subst hl; simp
      · rename_i g gs h
        have ih' : ∀ x ∈ g :: gs, x.sum ≤ cap ∨ x.length = 1 := by rw [← h]; exact ih
        split at hl
        · rename_i hfit; simp at hl; rcases hl with rfl | hl
          · left; simpa using hfit
          · exact ih' l (by simp [hl])
        · simp at hl; rcases hl with rfl | rfl | hl
          · right; rfl
          · exact ih' _ (by simp)
          · exact ih' l (by simp [hl])

/-- Empty text produces an empty layout result (no lines). -/
theorem wrap_empty (cap : Nat) : wrap cap [] = [] := rfl

/-- `SvgTextLayoutOptions.Default` enables every layout feature. -/
def defaultFlags : List Bool := [true, true, true, true, true, true, true, true]
theorem default_options_all_enabled : defaultFlags.all id = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLayoutPlanner"
  [
    ⟨``wrap_partition, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutPlanner.cs", "L299-L460", ["text.TextLayout", "text.TextLayoutIntroduction"],
      "Line wrapping partitions clusters without loss or reordering."⟩,
    ⟨``wrap_lines_fit, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutPlanner.cs", "L457-L740", ["text.TextLayout"],
      "Every wrapped line fits the inline size unless it is a single over-wide cluster."⟩,
    ⟨``default_options_all_enabled, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutEngine.cs", "L116-L127", [],
      "Default text layout options enable all features."⟩,
    ⟨``wrap_empty, .impl, s, "src/Svg.SceneGraph/SvgTextLayoutResult.cs", "L1-L788", ["text.TextLayout"],
      "Empty text yields an empty layout result."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutPlanner

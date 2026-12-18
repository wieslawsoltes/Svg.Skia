import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBoundaryResolver.cs — bidi embedding depth tracking.

  `UpdateBidiFormattingDepth` increments on LRE/RLE/LRO/RLO/LRI/RLI/FSI, decrements on PDF/PDI
  (saturating at zero via `Math.Max(0, depth - 1)`), and leaves other codepoints alone.
  `SvgTextLineBreakPlanner.UpdateBidiFormattingDepth` delegates to it.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiFormattingDepth

inductive BidiCtl | lre | rle | lro | rlo | lri | rli | fsi | pdf | pdi | other
  deriving DecidableEq, Repr

def update (d : Int) : BidiCtl → Int
  | .pdf | .pdi => max 0 (d - 1)
  | .other => d
  | _ => d + 1

/-- `SvgTextLineBreakPlanner` delegates to the boundary resolver. -/
def plannerUpdate (d : Int) (c : BidiCtl) : Int := update d c

def run (d : Int) (cs : List BidiCtl) : Int := cs.foldl update d

theorem update_nonneg (d : Int) (c : BidiCtl) (h : 0 ≤ d) : 0 ≤ update d c := by
  cases c <;> simp [update] <;> omega

theorem run_nonneg (cs : List BidiCtl) : ∀ d : Int, 0 ≤ d → 0 ≤ run d cs := by
  induction cs with
  | nil => intro d h; simpa [run] using h
  | cons c cs ih => intro d h; exact ih _ (update_nonneg d c h)

/-- Unmatched terminators never drive the depth negative. -/
theorem unmatched_pop_saturates : update 0 .pdf = 0 ∧ update 0 .pdi = 0 := by decide

/-- An opener followed by a terminator restores the depth. -/
theorem open_close_restores (d : Int) (c : BidiCtl) (h : 0 ≤ d)
    (hc : c ≠ .pdf ∧ c ≠ .pdi ∧ c ≠ .other) (t : BidiCtl) (ht : t = .pdf ∨ t = .pdi) :
    update (update d c) t = d := by
  obtain ⟨h1, h2, h3⟩ := hc
  rcases ht with rfl | rfl <;> cases c <;> simp_all [update] <;> omega

/-- Depth moves by at most one per codepoint. -/
theorem update_step_bounded (d : Int) (c : BidiCtl) (h : 0 ≤ d) :
    d - 1 ≤ update d c ∧ update d c ≤ d + 1 := by
  cases c <;> simp [update] <;> omega

theorem planner_delegates (d : Int) (c : BidiCtl) : plannerUpdate d c = update d c := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBoundaryResolver"
  [
    ⟨``update_nonneg, .impl, s, "src/Svg.SceneGraph/SvgTextBoundaryResolver.cs", "L477-L485", ["text.RelationshipWithBiDirectionality"],
      "Bidi formatting depth stays non-negative per codepoint."⟩,
    ⟨``run_nonneg, .impl, s, "src/Svg.SceneGraph/SvgTextBoundaryResolver.cs", "L477-L485", ["text.RelationshipWithBiDirectionality"],
      "Bidi formatting depth stays non-negative over any codepoint sequence."⟩,
    ⟨``unmatched_pop_saturates, .impl, s, "src/Svg.SceneGraph/SvgTextBoundaryResolver.cs", "L482-L482", ["text.RelationshipWithBiDirectionality"],
      "Unmatched PDF/PDI saturate at zero."⟩,
    ⟨``open_close_restores, .impl, s, "src/Svg.SceneGraph/SvgTextBoundaryResolver.cs", "L479-L482", ["text.RelationshipWithBiDirectionality"],
      "An embedding opener followed by a terminator restores the depth."⟩,
    ⟨``update_step_bounded, .impl, s, "src/Svg.SceneGraph/SvgTextBoundaryResolver.cs", "L477-L485", [],
      "Depth changes by at most one per codepoint."⟩,
    ⟨``planner_delegates, .impl, s, "src/Svg.SceneGraph/SvgTextLineBreakPlanner.cs", "L111-L114",
      ["text.RelationshipWithBiDirectionality"],
      "The line-break planner uses the boundary resolver's depth update."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiFormattingDepth

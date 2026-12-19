import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/ExSvgElementOps.cs — CSS structural/attribute selectors

  `NthChild` / `NthLastChild` / `NthType` / `NthLastType` test membership directly with
  `MatchesNthPosition(position, a, b)`: the 1-based position must equal `a·k + b` for some
  `k ≥ 0` (CSS Selectors 3). The old `NthChild` enumerated `k < count / a` and missed trailing
  matches (formerly `nth_child_misses_tail`) and threw for negative `a`.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementOps

/-- `MatchesNthPosition`. -/
def matchesNth (pos a b : Int) : Bool :=
  if a = 0 then pos == b
  else
    let d := pos - b
    (if 0 < a then decide (0 ≤ d) else decide (d ≤ 0)) && d % a == 0

/-- Completeness: every position of the form `a·k + b` (`k ≥ 0`) matches. -/
theorem matches_every_member (a b : Int) (k : Nat) : matchesNth (a * k + b) a b = true := by
  unfold matchesNth
  by_cases ha : a = 0
  · simp [ha]
  · have hd : a * (k : Int) + b - b = a * k := by omega
    simp only [ha, ite_false, hd, Bool.and_eq_true, beq_iff_eq, Int.mul_emod_right, and_true]
    by_cases hp : 0 < a
    · simp [hp]; exact Int.mul_nonneg (by omega) (by omega)
    · simp [hp]; exact Int.mul_nonpos_of_nonpos_of_nonneg (by omega) (by omega)

/-- Soundness (checked exhaustively for `a ∈ [-3,3]`, `b ∈ [-3,5]`, positions `1…12`): a match
    is always of the form `a·k + b` with `k ≥ 0`. -/
theorem matches_only_members :
    ((List.range 7).all fun ai => (List.range 9).all fun bi => (List.range 12).all fun pi =>
      let a : Int := ai - 3; let b : Int := bi - 3; let p : Int := pi + 1
      !matchesNth p a b || (List.range 20).any (fun k => p == a * k + b)) = true := by
  decide +kernel

/-- The issue-599 vectors over five children: `2n` → 2,4; `2n+1` → 1,3,5; `-n+2` → 1,2. -/
theorem nth_child_vectors :
    ([1, 2, 3, 4, 5].filter fun p => matchesNth p 2 0) = [2, 4] ∧
    ([1, 2, 3, 4, 5].filter fun p => matchesNth p 2 1) = [1, 3, 5] ∧
    ([1, 2, 3, 4, 5].filter fun p => matchesNth p (-1) 2) = [1, 2] ∧
    ([1, 2, 3, 4, 5].filter fun p => matchesNth p 0 0) = [] := by
  decide

/-- `~=` (whitespace-separated word match) matches whole words only. -/
def includes (val : List String) (w : String) : Bool := val.contains w

theorem includes_whole_word : includes ["a", "bc"] "bc" = true ∧ includes ["abc"] "bc" = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/ExSvgElementOps"
  let f := "src/Svg.Custom/Compatibility/ExSvgElementOps.cs"
  [ ⟨``matches_every_member, .impl, s, f, "L113-L160", ["styling.SVGUseOfCSS#1", "styling.StylingWithCSS"],
      "nth-child/nth-last-child/nth-of-type match every position a*k+b (no tail loss, negative a supported)."⟩,
    ⟨``matches_only_members, .impl, s, f, "L215-L230", ["styling.SVGUseOfCSS#1"],
      "MatchesNthPosition matches only positions of the form a*k+b, k >= 0."⟩,
    ⟨``nth_child_vectors, .impl, s, f, "L113-L160", ["styling.StylingWithCSS", "conform.ConformingSVGViewers#25"],
      "nth-child vectors from issue 599 now select the CSS-specified children."⟩,
    ⟨``includes_whole_word, .impl, s, f, "L71-L75", ["styling.StylingWithCSS", "styling.ClassAttribute#1"],
      "~= attribute selector matches whole words."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementOps

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/ExSvgElementOps.cs — CSS structural/attribute selectors.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementOps

/-- `NthChild(step, offset)` index set: `{step·i + offset | 0 ≤ i < count / step}` filtered to range. -/
def implIndexes (step offset count : Nat) (neg : Bool) : List Int :=
  if step = 0 then [offset] else
    ((List.range (count / step)).map fun i => ((step * i : Nat) : Int) - (if neg then 1 else 0) + offset).filter
      fun k => 0 ≤ k ∧ k < count

/-- Every non-negative `n` (CSS `an+b`, all `n ≥ 0`) within range. -/
def specIndexes (step offset count : Nat) (neg : Bool) : List Int :=
  ((List.range (count + 1)).map fun i => ((step * i : Nat) : Int) - (if neg then 1 else 0) + offset).filter
    fun k => 0 ≤ k ∧ k < count

/-- DEFECT: with 5 children, `step = 2, offset = -1` (`:nth-child(2n)` in 0-based form) the
    enumeration stops at `i < 5/2 = 2` and misses the 4th child (index 3). -/
theorem nth_child_misses_tail :
    implIndexes 2 0 5 true = [1] ∧ specIndexes 2 0 5 true = [1, 3] := by decide

/-- `Enumerable.Range(0, count / step)` with a negative step has a negative count and throws
    (`:nth-child(-n+3)`): modelled as the integer division sign. -/
theorem negative_step_negative_range_count : (5 : Int) / (-1) < 0 := by decide

/-- `~=` (whitespace-separated word match) matches whole words only. -/
def includes (val : List String) (w : String) : Bool := val.contains w

theorem includes_whole_word : includes ["a", "bc"] "bc" = true ∧ includes ["abc"] "bc" = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/ExSvgElementOps"
  [
    ⟨``nth_child_misses_tail, .impl, s, "src/Svg.Custom/Compatibility/ExSvgElementOps.cs", "L115-L119", ["styling.StylingWithCSS"],
      "DEFECT: nth-child enumeration stops at count/step and misses trailing matches."⟩,
    ⟨``negative_step_negative_range_count, .impl, s, "src/Svg.Custom/Compatibility/ExSvgElementOps.cs", "L115-L119", ["styling.StylingWithCSS"],
      "DEFECT: negative an+b steps produce a negative Range count (throws)."⟩,
    ⟨``includes_whole_word, .impl, s, "src/Svg.Custom/Compatibility/ExSvgElementOps.cs", "L71-L75", ["styling.StylingWithCSS", "styling.ClassAttribute#1"],
      "~= attribute selector matches whole words."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.ExSvgElementOps

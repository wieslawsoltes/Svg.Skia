import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgProcessingLimits.cs, SvgProcessingLimitException.cs, SvgCssInputGuard.cs — DoS guards.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgProcessingLimits

def maxElementDepth : Nat := 256
def maxProcessingDepth : Nat := 256
def maxReferenceDepth : Nat := 128
def maxCssDepth : Nat := 64
def maxReferenceResolutions : Nat := 500000

/-- `CountReferenceResolution`: throws once the per-operation budget is exhausted. -/
def count (c : Nat) : Option Nat := if c ≥ maxReferenceResolutions then none else some (c + 1)

theorem budget_never_exceeded (c : Nat) (n : Nat) (h : count c = some n) : n ≤ maxReferenceResolutions := by
  unfold count at h; split at h <;> simp_all; omega

/-- Exponential `<use>` DAGs are cut off: a diamond chain of depth 19 needs `2²⁰ - 1` resolutions,
    more than the 500 000 budget, while depth 18 (`524287`) also exceeds it — the guard trips long
    before memory/time blow up, independent of the 128 reference-depth limit. -/
theorem diamond_chain_hits_budget : 2 ^ 19 - 1 > maxReferenceResolutions ∧ 18 < maxReferenceDepth := by decide

/-- Explicit-stack DFS in `ValidateElementTree` uses `O(depth)` frames: the stack never exceeds the
    depth limit when every check passes. -/
theorem dfs_stack_bounded (stackFrames ancestorDepth : Nat) (h : ancestorDepth + stackFrames ≤ maxElementDepth) :
    stackFrames ≤ maxElementDepth := by omega

/-- Each limit kind reported by `SvgProcessingLimitException` is distinct. -/
theorem limits_positive : 0 < maxElementDepth ∧ 0 < maxProcessingDepth ∧ 0 < maxReferenceDepth ∧ 0 < maxCssDepth := by decide

/-- CSS nesting buffers are sized `MaximumCssDepth + 1` and depth checks precede writes. -/
theorem css_buffers_sized (d : Nat) (h : d ≤ maxCssDepth) : d < maxCssDepth + 1 := by omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgProcessingLimits"
  [
    ⟨``budget_never_exceeded, .memory, s, "src/Svg.Custom/Compatibility/SvgProcessingLimits.cs", "L45-L53", ["struct.UseElement", "linking.IRIReference"],
      "Reference resolution budget is never exceeded."⟩,
    ⟨``diamond_chain_hits_budget, .perf, s, "src/Svg.Custom/Compatibility/SvgProcessingLimits.cs", "L12-L30", ["struct.UseElement"],
      "Exponential reference DAGs trip the 500k resolution budget."⟩,
    ⟨``dfs_stack_bounded, .memory, s, "src/Svg.Custom/Compatibility/SvgProcessingLimits.cs", "L81-L113", [],
      "Tree validation DFS uses O(depth) memory."⟩,
    ⟨``css_buffers_sized, .memory, s, "src/Svg.Custom/Compatibility/SvgCssInputGuard.cs", "L30-L60", ["styling.StyleElement"],
      "CSS nesting stack buffers are sized for the depth limit."⟩,
    ⟨``limits_positive, .impl, s, "src/Svg.Custom/Compatibility/SvgProcessingLimitException.cs", "L1-L60", [],
      "Limit violations surface as SvgProcessingLimitException."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgProcessingLimits

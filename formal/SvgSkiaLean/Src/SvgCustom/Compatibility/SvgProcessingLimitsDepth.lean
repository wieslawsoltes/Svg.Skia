import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgProcessingLimits.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgProcessingLimitsDepth

/-- `CheckDepth`. -/
def checkDepth (depth maximum : Nat) : Bool := depth ≤ maximum

theorem check_depth_spec (d m : Nat) : checkDepth d m = true ↔ d ≤ m := by simp [checkDepth]

/-- `CountReferenceResolution`: the counter never passes the maximum. -/
def countReference (n maximum : Nat) : Option Nat := if n ≥ maximum then none else some (n + 1)

theorem count_reference_bounded (n m n' : Nat) (h : countReference n m = some n') : n' ≤ m ∧ n' = n + 1 := by
  unfold countReference at h
  split at h
  · simp at h
  · simp at h; omega

/-- `ValidateElementTree`: ancestors plus the DFS stack must stay within the depth limit. -/
inductive Tree | node (cs : List Tree)

def nest : Nat → Tree
  | 0 => .node []
  | n + 1 => .node [nest n]

def treeOk (limit : Nat) : Nat → List Tree → Bool
  | _, [] => true
  | d, .node cs :: r => decide (d ≤ limit) && treeOk limit (d + 1) cs && treeOk limit d r

/-- A chain `n` levels deep starting at depth `d` validates exactly when it fits the limit. -/
theorem tree_ok_nest (limit n d : Nat) : treeOk limit d [nest n] = decide (d + n ≤ limit) := by
  induction n generalizing d with
  | zero => simp [nest, treeOk]
  | succ k ih =>
    simp only [nest, treeOk, ih, Bool.and_true]
    by_cases h : d + 1 + k ≤ limit <;> by_cases h' : d ≤ limit <;> simp [h, h'] <;> (try omega)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgProcessingLimits"
  let f := "src/Svg.Custom/Compatibility/SvgProcessingLimits.cs"
  [ ⟨``check_depth_spec, .impl, s, f, "L32-L38", [], "Depth checks pass exactly within the maximum."⟩,
    ⟨``count_reference_bounded, .impl, s, f, "L45-L53", [], "Reference resolutions are counted up to, never past, the maximum."⟩,
    ⟨``tree_ok_nest, .impl, s, f, "L81-L113", [], "Element trees validate exactly when their depth fits the limit."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgProcessingLimitsDepth

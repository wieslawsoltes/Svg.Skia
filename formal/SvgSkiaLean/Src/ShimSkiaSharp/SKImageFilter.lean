import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKImageFilter.cs — image-filter DAG records.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKImageFilter

/-- Image filter graphs: each node has inputs; evaluation with memoisation evaluates each node once. -/
inductive Node where
  | leaf (id : Nat)
  | unary (id : Nat) (input : Node)
  | binary (id : Nat) (a b : Node)

def Node.size : Node → Nat
  | .leaf _ => 1
  | .unary _ i => 1 + i.size
  | .binary _ a b => 1 + a.size + b.size

/-- Tree-shaped evaluation cost equals the node count; a filter chain of length `n` costs `n`. -/
def chain : Nat → Node
  | 0 => .leaf 0
  | n + 1 => .unary (n + 1) (chain n)

theorem chain_size (n : Nat) : (chain n).size = n + 1 := by
  induction n with
  | zero => rfl
  | succ n ih => simp [chain, Node.size, ih]; omega

/-- `Merge`/`Blend` of the same input twice without memoisation doubles its evaluation cost. -/
theorem shared_input_evaluated_twice (n : Node) : (Node.binary 0 n n).size = 1 + 2 * n.size := by
  simp [Node.size]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKImageFilter"
  [
    ⟨``chain_size, .perf, s, "src/ShimSkiaSharp/SKImageFilter.cs", "L7-L160", ["filters.FilterPrimitiveSubRegion"],
      "A filter chain of n primitives has n+1 nodes (linear cost)."⟩,
    ⟨``shared_input_evaluated_twice, .perf, s, "src/ShimSkiaSharp/SKImageFilter.cs", "L7-L160", ["filters.FilterElementResultAttribute"],
      "Sharing one result in two inputs doubles tree-evaluation cost without memoisation."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKImageFilter

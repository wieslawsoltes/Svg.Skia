import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Editing/SvgDocumentEditingExtensions.cs — `TraverseElements` pre-order walk.
-/

namespace SvgSkiaLean.Src.SvgModel.Editing.SvgDocumentEditingExtensions

inductive Tree where
  | node (id : Nat) (children : List Tree)

/-- Explicit-stack traversal as in `TraverseElements` (children pushed in reverse). -/
def stackWalk : Nat → List Tree → List Nat
  | 0, _ => []
  | _ + 1, [] => []
  | fuel + 1, .node i cs :: rest => i :: stackWalk fuel (cs ++ rest)

theorem stack_walk_single_leaf (i : Nat) : stackWalk 5 [.node i []] = [i] := by
  simp [stackWalk]

/-- The stack walk visits a parent before its children and children left-to-right (document
    order), e.g. `0(1(3), 2)` ↦ `0 1 3 2`. -/
theorem stack_walk_document_order :
    stackWalk 10 [.node 0 [.node 1 [.node 3 []], .node 2 []]] = [0, 1, 3, 2] := by
  simp [stackWalk]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgDocumentEditingExtensions"
  [
    ⟨``stack_walk_single_leaf, .impl, s, "src/Svg.Model/Editing/SvgDocumentEditingExtensions.cs", "L9-L33", [],
      "Traversal of a single element yields it once."⟩,
    ⟨``stack_walk_document_order, .impl, s, "src/Svg.Model/Editing/SvgDocumentEditingExtensions.cs", "L9-L33", ["struct.Introduction"],
      "Explicit-stack traversal visits elements in document order."⟩ ]

end SvgSkiaLean.Src.SvgModel.Editing.SvgDocumentEditingExtensions

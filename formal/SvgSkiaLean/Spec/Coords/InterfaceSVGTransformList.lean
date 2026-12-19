import SvgSkiaLean.Core.Models.Affine
import SvgSkiaLean.Spec.Types.InterfaceSVGStringList

/-!
  # SVG 1.1 §7.17 `SVGTransformList.initialize`

  `initialize(newItem)` makes `newItem` the only member of the transform list. The list's
  consolidated matrix (product of all items) then equals `newItem`'s matrix.
-/

namespace SvgSkiaLean.Spec.Coords.InterfaceSVGTransformList

open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Spec.Types.InterfaceSVGStringList

/-- `consolidate()`: product of the list's matrices, first item outermost. -/
def consolidate : List Mat → Mat
  | [] => Mat.id
  | m :: rest => m.concat (consolidate rest)

theorem transform_list_initialize {L : Type} [DecidableEq L] (s : Store L) (target : L)
    (item : Nat) (val : Nat → Mat) :
    (initStore s target item target).map val = [val item] ∧
    consolidate ((initStore s target item target).map val) = val item ∧
    (∀ l, l ≠ target → item ∉ initStore s target item l) := by
  refine ⟨by simp [initStore], ?_, (init_store_spec s target item).2.2.1⟩
  simp [initStore, consolidate, concat_id_right]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``transform_list_initialize, .spec, "Spec/Coords", "spec:coords.html#InterfaceSVGTransformList",
      "-", ["coords.InterfaceSVGTransformList#1"],
      "initialize makes newItem the only transform; the consolidated matrix is newItem's."⟩ ]

end SvgSkiaLean.Spec.Coords.InterfaceSVGTransformList

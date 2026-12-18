import SvgSkiaLean.Spec.Types.InterfaceSVGStringList

/-!
  # SVG 1.1 §8.7 `SVGPathSegList.initialize`

  `initialize(newItem)` makes `newItem` the only segment of the list (removing it from any
  other list). The path described by the list is then exactly that one segment.
-/

namespace SvgSkiaLean.Spec.Paths.InterfaceSVGPathSegList

open SvgSkiaLean.Spec.Types.InterfaceSVGStringList

inductive PathSeg | moveTo (x y : Rat) | lineTo (x y : Rat) | closePath
  deriving DecidableEq, Repr

theorem path_seg_list_initialize {L : Type} [DecidableEq L] (s : Store L) (target : L)
    (item : Nat) (val : Nat → PathSeg) :
    (initStore s target item target).map val = [val item] ∧
    (initStore s target item target).length = 1 ∧
    (∀ l, l ≠ target → item ∉ initStore s target item l) := by
  refine ⟨by simp [initStore], by simp [initStore], (init_store_spec s target item).2.2.1⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``path_seg_list_initialize, .spec, "Spec/Paths", "spec:paths.html#InterfaceSVGPathSegList", "-",
      ["paths.InterfaceSVGPathSegList#1"],
      "initialize makes newItem the only path segment of the list."⟩ ]

end SvgSkiaLean.Spec.Paths.InterfaceSVGPathSegList

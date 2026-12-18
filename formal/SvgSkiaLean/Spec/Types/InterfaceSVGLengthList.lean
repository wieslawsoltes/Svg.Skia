import SvgSkiaLean.Spec.Types.InterfaceSVGStringList

/-!
  # SVG 1.1 §4.5.14 `SVGLengthList.initialize`

  `initialize(newItem)` makes `newItem` the only member of the length list. For a `text`
  element's `x` list this leaves a single absolute position: only the first character is
  explicitly positioned.
-/

namespace SvgSkiaLean.Spec.Types.InterfaceSVGLengthList

open SvgSkiaLean.Spec.Types.InterfaceSVGStringList

/-- Explicit `x` position of character `i`, if any. -/
def xFor (xs : List Rat) (i : Nat) : Option Rat := xs[i]?

theorem length_list_initialize {L : Type} [DecidableEq L] (s : Store L) (target : L) (item : Nat)
    (val : Nat → Rat) (i : Nat) :
    (initStore s target item target).map val = [val item] ∧
    xFor ((initStore s target item target).map val) 0 = some (val item) ∧
    xFor ((initStore s target item target).map val) (i + 1) = none ∧
    (∀ l, l ≠ target → item ∉ initStore s target item l) := by
  refine ⟨by simp [initStore], by simp [initStore, xFor], by simp [initStore, xFor],
    (init_store_spec s target item).2.2.1⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``length_list_initialize, .spec, "Spec/Types", "spec:types.html#InterfaceSVGLengthList", "-",
      ["types.InterfaceSVGLengthList#1"],
      "initialize makes newItem the only length; as an x list only the first glyph is placed."⟩ ]

end SvgSkiaLean.Spec.Types.InterfaceSVGLengthList

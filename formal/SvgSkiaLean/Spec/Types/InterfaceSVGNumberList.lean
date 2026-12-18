import SvgSkiaLean.Spec.Types.InterfaceSVGStringList

/-!
  # SVG 1.1 §4.5.11 `SVGNumberList.initialize`

  `initialize(newItem)` makes `newItem` the only member of the number list. For a list-valued
  attribute such as `text`'s `rotate`, the single remaining number then applies to every
  character (the last value of the list is propagated).
-/

namespace SvgSkiaLean.Spec.Types.InterfaceSVGNumberList

open SvgSkiaLean.Spec.Types.InterfaceSVGStringList

/-- `rotate` value for character `i`: the `i`-th number, else the last one. -/
def rotateFor (vs : List Rat) (i : Nat) : Option Rat := vs[i]?.orElse fun _ => vs.getLast?

theorem number_list_initialize {L : Type} [DecidableEq L] (s : Store L) (target : L) (item : Nat)
    (val : Nat → Rat) (i : Nat) :
    (initStore s target item target).map val = [val item] ∧
    rotateFor ((initStore s target item target).map val) i = some (val item) ∧
    (∀ l, l ≠ target → item ∉ initStore s target item l) := by
  refine ⟨by simp [initStore], ?_, (init_store_spec s target item).2.2.1⟩
  cases i <;> simp [initStore, rotateFor]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``number_list_initialize, .spec, "Spec/Types", "spec:types.html#InterfaceSVGNumberList", "-",
      ["types.InterfaceSVGNumberList#1"],
      "initialize makes newItem the only number; as a rotate list it applies to every glyph."⟩ ]

end SvgSkiaLean.Spec.Types.InterfaceSVGNumberList

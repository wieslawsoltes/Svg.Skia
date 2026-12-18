import SvgSkiaLean.Core.Models.Geometry
import SvgSkiaLean.Spec.Types.InterfaceSVGStringList

/-!
  # SVG 1.1 §7.17 `SVGPointList.initialize`

  `initialize(newItem)` makes `newItem` the only member of the point list (removing it from any
  list it was in). For a `polyline`/`polygon` `points` list this leaves a single vertex, so the
  outline degenerates to one `moveto`.
-/

namespace SvgSkiaLean.Spec.Coords.InterfaceSVGPointList

open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Spec.Types.InterfaceSVGStringList

inductive Seg | moveTo (p : Point) | lineTo (p : Point)
  deriving DecidableEq, Repr

/-- Outline of a `polyline` from its points list. -/
def polylinePath : List Point → List Seg
  | [] => []
  | p :: rest => .moveTo p :: rest.map Seg.lineTo

theorem point_list_initialize {L : Type} [DecidableEq L] (s : Store L) (target : L) (item : Nat)
    (val : Nat → Point) :
    (initStore s target item target).map val = [val item] ∧
    polylinePath ((initStore s target item target).map val) = [.moveTo (val item)] ∧
    (∀ l, l ≠ target → item ∉ initStore s target item l) := by
  refine ⟨by simp [initStore], by simp [initStore, polylinePath], (init_store_spec s target item).2.2.1⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``point_list_initialize, .spec, "Spec/Coords", "spec:coords.html#InterfaceSVGPointList", "-",
      ["coords.InterfaceSVGPointList#1"],
      "initialize makes newItem the only point; the polyline outline is a single moveto."⟩ ]

end SvgSkiaLean.Spec.Coords.InterfaceSVGPointList

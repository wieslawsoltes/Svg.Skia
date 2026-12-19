import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.HitTest.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgHitTestDepth

/-- `HitTestElements`: without a retained scene nothing is hit; otherwise each hit node yields
    its hit-test target element, if any, in hit order. -/
def hitElements {N E : Type} (sceneReady : Bool) (hits : List N) (target : N → Option E) : List E :=
  if sceneReady then hits.filterMap target else []

theorem hit_elements_spec {N E : Type} (ready : Bool) (hits : List N) (target : N → Option E) (e : E) :
    e ∈ hitElements ready hits target ↔ ready = true ∧ ∃ n ∈ hits, target n = some e := by
  cases ready <;> simp [hitElements]

theorem hit_elements_bounded {N E : Type} (ready : Bool) (hits : List N) (target : N → Option E) :
    (hitElements ready hits target).length ≤ hits.length := by
  cases ready <;> simp [hitElements, List.length_filterMap_le]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.HitTest"
  let f := "src/Svg.Skia/SKSvg.HitTest.cs"
  [ ⟨``hit_elements_spec, .impl, s, f, "L16-L28", [], "Point hit-testing yields exactly the target elements of hit scene nodes."⟩,
    ⟨``hit_elements_bounded, .impl, s, f, "L35-L47", [], "Rectangle hit-testing yields at most one element per hit node."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgHitTestDepth

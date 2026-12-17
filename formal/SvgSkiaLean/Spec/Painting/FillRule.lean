import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §11.3 `fill-rule` (`nonzero` / `evenodd`) and `clip-rule`

  Insideness via a ray from the point: each crossing contributes `+1` (left→right) or `-1`.
  `nonzero`: inside iff the signed sum is non-zero; `evenodd`: inside iff the number of
  crossings is odd. An executable winding number for integer polygons (horizontal ray to
  +∞) is provided for conformance vectors.
-/

namespace SvgSkiaLean.Spec.Painting.FillRule

inductive FillRule | nonzero | evenodd
  deriving Repr, DecidableEq

/-- A ray crossing: `true` = left-to-right (+1), `false` = right-to-left (-1). -/
def crossingValue (c : Bool) : Int := if c then 1 else -1

def winding (cs : List Bool) : Int := (cs.map crossingValue).sum

def inside : FillRule → List Bool → Bool
  | .nonzero, cs => winding cs != 0
  | .evenodd, cs => cs.length % 2 == 1

theorem winding_parity (cs : List Bool) : winding cs % 2 = (cs.length : Int) % 2 := by
  induction cs with
  | nil => simp [winding]
  | cons c cs ih =>
    simp only [winding, List.map_cons, List.sum_cons, List.length_cons] at *
    cases c <;> simp only [crossingValue] <;> omega

/-- Every point inside under `evenodd` is inside under `nonzero` (an odd number of ±1 can
    never sum to zero). -/
theorem evenodd_subset_nonzero (cs : List Bool) (h : inside .evenodd cs = true) :
    inside .nonzero cs = true := by
  simp only [inside, beq_iff_eq, bne_iff_ne, ne_eq] at *
  have := winding_parity cs
  omega

/-- Two nested same-direction contours: the inner region is inside for `nonzero` but a hole
    for `evenodd`; opposite directions make a hole for both. -/
theorem nested_contours :
    inside .nonzero [true, true] = true ∧ inside .evenodd [true, true] = false ∧
    inside .nonzero [true, false] = false ∧ inside .evenodd [true, false] = false := by decide

/-- Reversing every contour's direction never changes insideness. -/
theorem direction_independent (r : FillRule) (cs : List Bool) :
    inside r (cs.map (!·)) = inside r cs := by
  have hw : winding (cs.map (!·)) = - winding cs := by
    induction cs with
    | nil => simp [winding]
    | cons c cs ih =>
      simp only [winding, List.map_map, List.map_cons, List.sum_cons] at *
      cases c <;> simp [crossingValue, Function.comp_def] at * <;> omega
  cases r
  · have key : ∀ w : Int, (-w != 0) = (w != 0) := by
      intro w; apply Bool.eq_iff_iff.mpr; simp only [bne_iff_ne, ne_eq]; omega
    simp only [inside, hw, key]
  · simp [inside]

/-- Integer point. -/
abbrev IPt := Int × Int

/-- Signed crossing of the edge `a → b` with the ray from `p` towards `+x`
    (half-open rule on y; sign from the orientation of `p` relative to the edge). -/
def edgeCrossing (p a b : IPt) : Int :=
  let cross := (b.1 - a.1) * (p.2 - a.2) - (p.1 - a.1) * (b.2 - a.2)
  if a.2 ≤ p.2 ∧ p.2 < b.2 ∧ cross > 0 then 1
  else if b.2 ≤ p.2 ∧ p.2 < a.2 ∧ cross < 0 then -1
  else 0

def edges : List IPt → List (IPt × IPt)
  | [] => []
  | p :: ps => (p :: ps).zip (ps ++ [p])

/-- Winding number of a closed integer polygon around `p`. -/
def polygonWinding (poly : List IPt) (p : IPt) : Int :=
  ((edges poly).map fun e => edgeCrossing p e.1 e.2).sum

def polygonInside (r : FillRule) (poly : List IPt) (p : IPt) : Bool :=
  match r with
  | .nonzero => polygonWinding poly p != 0
  | .evenodd => polygonWinding poly p % 2 != 0

/-- The five-pointed star of the `fill-rule` examples: its centre has winding number 2, so it
    is filled under `nonzero` and a hole under `evenodd`; a point in a tip has winding 1. -/
theorem star_example :
    let star : List IPt := [(0, -10), (6, 8), (-9, -3), (9, -3), (-6, 8)]
    polygonWinding star (0, 0) = 2 ∧ polygonInside .nonzero star (0, 0) = true ∧
    polygonInside .evenodd star (0, 0) = false ∧ polygonWinding star (0, -8) = 1 ∧
    polygonWinding star (20, 0) = 0 := by decide

/-- Reversing the orientation of the square negates its winding number. -/
theorem square_orientation :
    polygonWinding [(0, 0), (10, 0), (10, 10), (0, 10)] (5, 5) = 1 ∧
    polygonWinding [(0, 10), (10, 10), (10, 0), (0, 0)] (5, 5) = -1 ∧
    polygonWinding [(0, 0), (10, 0), (10, 10), (0, 10)] (15, 5) = 0 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let a := "spec:painting.html#FillProperties"
  let ids := ["painting.FillProperties", "property.fill-rule", "property.clip-rule"]
  [ ⟨``winding_parity, .spec, s, a, "-", ids,
      "The winding number has the parity of the crossing count."⟩,
    ⟨``evenodd_subset_nonzero, .spec, s, a, "-", ids,
      "Every evenodd-inside point is nonzero-inside."⟩,
    ⟨``nested_contours, .spec, s, a, "-", ids,
      "Nested same-direction contours: nonzero fills the inner region, evenodd punches a hole."⟩,
    ⟨``direction_independent, .spec, s, a, "-", ids,
      "Reversing all contours does not change insideness under either rule."⟩,
    ⟨``star_example, .spec, s, a, "-", ids ++ ["property.fill"],
      "Star example: centre winding 2 is filled by nonzero, empty under evenodd."⟩,
    ⟨``square_orientation, .spec, s, a, "-", ids,
      "Polygon winding number is +-1 inside a square depending on orientation, 0 outside."⟩ ]

end SvgSkiaLean.Spec.Painting.FillRule

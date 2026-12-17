import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.4, §15.7.3 The `filter` property and filter primitive subregions

  * a valid `filter` reference replaces the element's rendering by the filter's output on its
    source graphic;
  * primitive subregion `width`/`height`: negative is an error, zero disables the effect;
  * every primitive's output is limited to its subregion (transparent black outside);
  * the subregion example: a 75%-opaque flood lets the cross underneath show through with
    weight 1/4, a fully opaque flood hides it.
-/

namespace SvgSkiaLean.Spec.Filters.FilterPrimitiveSubRegion

/-- `filter` property value: no filter, or a reference to a valid filter `f`. -/
def filtered {I : Type} (f : Option (I → I)) (source : I) : I :=
  match f with
  | some g => g source
  | none => source

theorem filter_property_applies {I : Type} (g : I → I) (src : I) :
    filtered (some g) src = g src ∧ filtered none src = src := ⟨rfl, rfl⟩

def subregionStatus (w h : Rat) : Option Bool :=
  if w < 0 ∨ h < 0 then none else some (decide (0 < w ∧ 0 < h))

theorem subregion_status (w h : Rat) :
    (subregionStatus w h = none ↔ (w < 0 ∨ h < 0)) ∧ subregionStatus 0 1 = some false := by
  refine ⟨?_, by decide⟩
  unfold subregionStatus; split <;> simp_all

/-- Axis-aligned subregion `(x, y, w, h)`. -/
def inRegion (r : Rat × Rat × Rat × Rat) (p : Rat × Rat) : Bool :=
  decide (r.1 ≤ p.1 ∧ p.1 ≤ r.1 + r.2.2.1 ∧ r.2.1 ≤ p.2 ∧ p.2 ≤ r.2.1 + r.2.2.2)

/-- Primitive output restricted to its subregion; `0` is transparent black. -/
def limitToSubregion (r : Rat × Rat × Rat × Rat) (img : Rat × Rat → Rat) (p : Rat × Rat) : Rat :=
  if inRegion r p then img p else 0

theorem output_limited_to_subregion (r : Rat × Rat × Rat × Rat) (img : Rat × Rat → Rat)
    (p : Rat × Rat) :
    (inRegion r p = false → limitToSubregion r img p = 0) ∧
    limitToSubregion r (limitToSubregion r img) p = limitToSubregion r img p := by
  constructor
  · intro h; simp [limitToSubregion, h]
  · unfold limitToSubregion; split <;> simp_all

/-- Source-over of a flood with opacity `a` over one channel value `below`. -/
def floodOver (a flood below : Rat) : Rat := a * flood + (1 - a) * below

theorem subregion_example (flood cross : Rat) :
    floodOver (3 / 4) flood cross = 3 / 4 * flood + 1 / 4 * cross ∧
    floodOver 1 flood cross = flood := by
  simp only [floodOver]; constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let a := "spec:filters.html#FilterPrimitiveSubRegion"
  [ ⟨``filter_property_applies, .spec, s, "spec:filters.html#FilterProperty", "-",
      ["filters.FilterProperty#1", "property.filter"],
      "A valid filter reference renders the filter output of the element's source graphic."⟩,
    ⟨``subregion_status, .spec, s, "spec:filters.html#CommonAttributes", "-",
      ["filters.CommonAttributes#1"],
      "Primitive subregion width/height: negative is an error, zero disables the effect."⟩,
    ⟨``output_limited_to_subregion, .spec, s, a, "-", ["filters.FilterPrimitiveSubRegion#1"],
      "Filter primitive output is limited to its subregion."⟩,
    ⟨``subregion_example, .spec, s, a, "-",
      ["filters.FilterPrimitiveSubRegion#2", "filters.FilterPrimitiveSubRegion#3"],
      "A 75% flood lets 1/4 of the cross through; an opaque flood hides it."⟩ ]

end SvgSkiaLean.Spec.Filters.FilterPrimitiveSubRegion

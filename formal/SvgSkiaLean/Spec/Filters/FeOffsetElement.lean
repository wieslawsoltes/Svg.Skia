import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §15.18 `feOffset` with fractional offsets

  A high-quality viewer interpolates when the offset is not a whole number of device pixels.
  One-dimensional bilinear model: shifting by `k + f` (`0 ≤ f ≤ 1`) blends the two
  neighbouring source pixels; a whole-pixel shift is an exact copy, and the blend lies between
  the neighbours.
-/

namespace SvgSkiaLean.Spec.Filters.FeOffsetElement

def shiftLinear (img : Int → Rat) (k : Int) (f : Rat) (x : Int) : Rat :=
  (1 - f) * img (x - k) + f * img (x - k - 1)

theorem fractional_offset_interpolates (img : Int → Rat) (k x : Int) (f : Rat)
    (h0 : 0 ≤ f) (h1 : f ≤ 1) :
    shiftLinear img k 0 x = img (x - k) ∧
    (img (x - k) ≤ img (x - k - 1) →
      img (x - k) ≤ shiftLinear img k f x ∧ shiftLinear img k f x ≤ img (x - k - 1)) := by
  refine ⟨by simp only [shiftLinear]; grind, fun h => ?_⟩
  simp only [shiftLinear]
  have a1 := Rat.mul_le_mul_of_nonneg_left h h0
  have a2 := Rat.mul_le_mul_of_nonneg_left h (show 0 ≤ 1 - f by grind)
  constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``fractional_offset_interpolates, .spec, "Spec/Filters", "spec:filters.html#feOffsetElement", "-",
      ["filters.feOffsetElement#1"],
      "Fractional feOffset shifts blend neighbouring pixels (whole shifts copy exactly)."⟩ ]

end SvgSkiaLean.Spec.Filters.FeOffsetElement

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

inductive ImageRendering | auto | optimizeSpeed | optimizeQuality
  deriving DecidableEq, Repr

/-- Offset by `k + f` pixels; `image-rendering` decides between nearest-pixel snapping
  (speed) and interpolation (quality / auto). -/
def offsetSample (ir : ImageRendering) (img : Int → Rat) (k : Int) (f : Rat) (x : Int) : Rat :=
  match ir with
  | .optimizeSpeed => if f < 1 / 2 then img (x - k) else img (x - k - 1)
  | _ => shiftLinear img k f x

theorem image_rendering_intent (img : Int → Rat) (k x : Int) (f : Rat) :
    (offsetSample .optimizeSpeed img k f x = img (x - k) ∨
      offsetSample .optimizeSpeed img k f x = img (x - k - 1)) ∧
    offsetSample .optimizeQuality img k f x = shiftLinear img k f x ∧
    offsetSample .optimizeSpeed img k 0 x = offsetSample .optimizeQuality img k 0 x := by
  refine ⟨?_, rfl, ?_⟩
  · simp only [offsetSample]; split <;> simp
  · simp only [offsetSample, shiftLinear]
    have h : (0 : Rat) < 1 / 2 := by decide +kernel
    simp only [h, ite_true]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``fractional_offset_interpolates, .spec, "Spec/Filters", "spec:filters.html#feOffsetElement", "-",
      ["filters.feOffsetElement#1"],
      "Fractional feOffset shifts blend neighbouring pixels (whole shifts copy exactly)."⟩,
    ⟨``image_rendering_intent, .spec, "Spec/Filters", "spec:filters.html#feOffsetElement", "-",
      ["filters.feOffsetElement#2", "property.image-rendering"],
      "image-rendering selects snapping (speed) or interpolation (quality) for fractional offsets."⟩ ]

end SvgSkiaLean.Spec.Filters.FeOffsetElement

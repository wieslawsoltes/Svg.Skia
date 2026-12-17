import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Color
import SvgSkiaLean.Core.Models.Geometry

/-!
  # SVG 1.1 §14.4 Masking

  * mask value = luminance(non-premultiplied RGB) × alpha, with the `feColorMatrix`
    luminance-to-alpha coefficients `0.2125, 0.7154, 0.0721` (which sum to 1);
  * a 3-channel image behaves as RGBA with alpha 1;
  * the masked result is the element's (premultiplied) color scaled by the mask value;
  * default mask region (`maskUnits="objectBoundingBox"`): `x = y = -10%`,
    `width = height = 120%`; outside the region the mask value is 0.
-/

namespace SvgSkiaLean.Spec.Masking.Mask
open SvgSkiaLean.Core.Models.Color
open SvgSkiaLean.Core.Models.Geometry

def lumR : Rat := 2125 / 10000
def lumG : Rat := 7154 / 10000
def lumB : Rat := 721 / 10000

theorem luminance_coefficients_sum : lumR + lumG + lumB = 1 ∧ 0 < lumR ∧ 0 < lumG ∧ 0 < lumB := by
  simp only [lumR, lumG, lumB]; refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

def luminance (c : ColorF) : Rat := lumR * c.r + lumG * c.g + lumB * c.b

/-- Mask value of a straight-alpha RGBA sample. -/
def maskValue (c : ColorF) : Rat := luminance c * c.a

/-- 3-channel sources are treated as opaque. -/
def rgbAsRgba (r g b : Rat) : ColorF := ⟨r, g, b, 1⟩

theorem mask_value_range {c : ColorF} (h : c.Valid) : 0 ≤ maskValue c ∧ maskValue c ≤ 1 := by
  obtain ⟨⟨r0, r1⟩, ⟨g0, g1⟩, ⟨b0, b1⟩, ⟨a0, a1⟩⟩ := h
  simp only [maskValue, luminance, lumR, lumG, lumB]
  have l0 : 0 ≤ 2125 / 10000 * c.r + 7154 / 10000 * c.g + 721 / 10000 * c.b := by grind
  have l1 : 2125 / 10000 * c.r + 7154 / 10000 * c.g + 721 / 10000 * c.b ≤ 1 := by grind
  have := Rat.mul_nonneg l0 a0
  have := Rat.mul_le_mul_of_nonneg_right l1 a0
  constructor <;> grind

/-- White opaque lets everything through, black or transparent blocks everything. -/
theorem mask_extremes (x y z : Rat) :
    maskValue ⟨1, 1, 1, 1⟩ = 1 ∧ maskValue ⟨0, 0, 0, 1⟩ = 0 ∧ maskValue ⟨x, y, z, 0⟩ = 0 ∧
    maskValue (rgbAsRgba 1 1 1) = 1 := by
  simp only [maskValue, luminance, lumR, lumG, lumB, rgbAsRgba]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- Applying a mask scales the premultiplied element color and keeps it valid. -/
def applyMask (m : ColorF) (p : Premul) : Premul := p.scale (maskValue m)

theorem apply_mask_valid {m : ColorF} {p : Premul} (hm : m.Valid) (hp : p.Valid) :
    (applyMask m p).Valid :=
  premul_scale_valid (mask_value_range hm) hp

/-- Mask region attributes in bounding-box fractions. -/
structure MaskRegion where
  x : Rat := -1 / 10
  y : Rat := -1 / 10
  w : Rat := 12 / 10
  h : Rat := 12 / 10

def regionRect (bb : Rect) (m : MaskRegion) : Rect :=
  ⟨bb.l + m.x * bb.width, bb.t + m.y * bb.height,
   bb.l + (m.x + m.w) * bb.width, bb.t + (m.y + m.h) * bb.height⟩

/-- The default region extends 10% beyond the bounding box on every side, so it always
    contains the box (for a box with nonnegative size). -/
theorem default_region_contains_bbox (bb : Rect) (hw : 0 ≤ bb.width) (hh : 0 ≤ bb.height) :
    bb.subset (regionRect bb {}) ∧
    (regionRect bb {}).l = bb.l - bb.width / 10 ∧ (regionRect bb {}).r = bb.r + bb.width / 10 := by
  simp only [Rect.subset, regionRect, Rect.width, Rect.height] at *
  refine ⟨⟨?_, ?_, ?_, ?_⟩, ?_, ?_⟩ <;> grind

/-- The mask value outside the mask region is zero. -/
def maskAt (region : Rect) (sample : ColorF) (p : Point) : Rat :=
  if region.l ≤ p.x ∧ p.x ≤ region.r ∧ region.t ≤ p.y ∧ p.y ≤ region.b then maskValue sample else 0

theorem mask_outside_region_zero (region : Rect) (c : ColorF) (p : Point) (h : p.x < region.l) :
    maskAt region c p = 0 := by
  have : ¬ (region.l ≤ p.x ∧ p.x ≤ region.r ∧ region.t ≤ p.y ∧ p.y ≤ region.b) := by grind
  simp [maskAt, this]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Masking"
  let a := "spec:masking.html#Masking"
  let ids := ["masking.Masking", "element.mask", "property.mask", "masking.InterfaceSVGMaskElement",
    "masking.DOMInterfaces"]
  [ ⟨``luminance_coefficients_sum, .spec, s, a, "-", ids,
      "Luminance-to-alpha coefficients 0.2125 + 0.7154 + 0.0721 = 1."⟩,
    ⟨``mask_value_range, .spec, s, a, "-", ids,
      "Mask values (luminance x alpha) of valid colors lie in [0,1]."⟩,
    ⟨``mask_extremes, .spec, s, a, "-", ids,
      "White opaque masks pass everything; black or transparent masks block; RGB is opaque."⟩,
    ⟨``apply_mask_valid, .spec, s, a, "-", ids,
      "Masking scales the premultiplied element color and keeps it valid."⟩,
    ⟨``default_region_contains_bbox, .spec, s, a, "-",
      ids ++ ["attribute.maskUnits", "attribute.maskContentUnits", "attribute.x", "attribute.y"],
      "Default mask region is -10%/-10%/120%/120% of the bbox and contains it."⟩,
    ⟨``mask_outside_region_zero, .spec, s, a, "-", ids,
      "Outside the mask region nothing is painted."⟩ ]

end SvgSkiaLean.Spec.Masking.Mask

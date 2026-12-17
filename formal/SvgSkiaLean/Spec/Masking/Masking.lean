import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §14.4 `mask`: region size and grayscale sources

  * `mask` `width`/`height`: negative is an error, zero disables the effect of the element;
  * a grayscale image used inside a mask is expanded to equal R, G, B channels after its
    transfer curve has been applied, so its luminance equals the linear-light grey value.
-/

namespace SvgSkiaLean.Spec.Masking.Masking

def maskSizeStatus (w h : Rat) : Option Bool :=
  if w < 0 ∨ h < 0 then none else some (decide (0 < w ∧ 0 < h))

theorem mask_size_status (w h : Rat) :
    (maskSizeStatus w h = none ↔ (w < 0 ∨ h < 0)) ∧ maskSizeStatus 0 1 = some false := by
  refine ⟨?_, by decide⟩
  unfold maskSizeStatus; split <;> simp_all

/-- Grey sample decoded through its transfer curve, then expanded to RGB. -/
def grayToRgb (transfer : Rat → Rat) (v : Rat) : Rat × Rat × Rat :=
  let l := transfer v; (l, l, l)

def luminance (c : Rat × Rat × Rat) : Rat := 0.2125 * c.1 + 0.7154 * c.2.1 + 0.0721 * c.2.2

theorem grayscale_mask_luminance (transfer : Rat → Rat) (v : Rat) :
    luminance (grayToRgb transfer v) = transfer v := by
  simp only [luminance, grayToRgb]; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Masking"
  let a := "spec:masking.html#Masking"
  [ ⟨``mask_size_status, .spec, s, a, "-", ["masking.Masking#3", "element.mask"],
      "mask width/height: negative is an error, zero disables the effect."⟩,
    ⟨``grayscale_mask_luminance, .spec, s, a, "-", ["masking.Masking#2"],
      "Grayscale mask sources use their transfer curve: luminance equals the linear grey value."⟩ ]

end SvgSkiaLean.Spec.Masking.Masking

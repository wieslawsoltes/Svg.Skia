import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Color

/-!
  # SVG 1.1 §15.10 `feColorMatrix`

  `[R' G' B' A']ᵀ = M · [R G B A 1]ᵀ` with a 4×5 matrix (20 `values`, row-major).
  * `saturate(s)` and `hueRotate(θ)` (given exactly by `c = cos θ`, `n = sin θ`) use the
    weights `0.213 / 0.715 / 0.072`; `luminanceToAlpha` uses `0.2125 / 0.7154 / 0.0721`.
  * Defaults: `matrix` → identity, `saturate` → 1, `hueRotate` → 0, all giving the identity.
-/

namespace SvgSkiaLean.Spec.Filters.ColorMatrix
open SvgSkiaLean.Core.Models.Color

/-- Apply a row-major 4×5 matrix (missing entries read as 0). -/
def applyMatrix (m : List Rat) (c : ColorF) : ColorF :=
  let row (i : Nat) : Rat :=
    m.getD (5 * i) 0 * c.r + m.getD (5 * i + 1) 0 * c.g + m.getD (5 * i + 2) 0 * c.b +
    m.getD (5 * i + 3) 0 * c.a + m.getD (5 * i + 4) 0
  ⟨row 0, row 1, row 2, row 3⟩

def identityMatrix : List Rat := [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0]

def saturateMatrix (s : Rat) : List Rat :=
  [0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0, 0,
   0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0, 0,
   0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s, 0, 0,
   0, 0, 0, 1, 0]

def hueRotateMatrix (c n : Rat) : List Rat :=
  [0.213 + c * 0.787 - n * 0.213, 0.715 - c * 0.715 - n * 0.715, 0.072 - c * 0.072 + n * 0.928, 0, 0,
   0.213 - c * 0.213 + n * 0.143, 0.715 + c * 0.285 + n * 0.140, 0.072 - c * 0.072 - n * 0.283, 0, 0,
   0.213 - c * 0.213 - n * 0.787, 0.715 - c * 0.715 + n * 0.715, 0.072 + c * 0.928 + n * 0.072, 0, 0,
   0, 0, 0, 1, 0]

def luminanceToAlphaMatrix : List Rat :=
  [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.2125, 0.7154, 0.0721, 0, 0]

theorem identity_matrix_identity (c : ColorF) : applyMatrix identityMatrix c = c := by
  obtain ⟨r, g, b, a⟩ := c
  simp only [applyMatrix, identityMatrix, List.getD_cons_succ, List.getD_cons_zero, ColorF.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- Default values: `saturate(1)` and `hueRotate(0)` (cos 0 = 1, sin 0 = 0) are the identity. -/
theorem defaults_are_identity (c : ColorF) :
    applyMatrix (saturateMatrix 1) c = c ∧ applyMatrix (hueRotateMatrix 1 0) c = c := by
  obtain ⟨r, g, b, a⟩ := c
  simp only [applyMatrix, saturateMatrix, hueRotateMatrix, List.getD_cons_succ,
    List.getD_cons_zero, ColorF.mk.injEq]
  refine ⟨⟨?_, ?_, ?_, ?_⟩, ⟨?_, ?_, ?_, ?_⟩⟩ <;> grind

/-- `saturate(0)` yields a gray (R' = G' = B'), and grays/white are fixed for every `s`. -/
theorem saturate_gray (c : ColorF) (s v a : Rat) :
    (applyMatrix (saturateMatrix 0) c).r = (applyMatrix (saturateMatrix 0) c).g ∧
    (applyMatrix (saturateMatrix 0) c).g = (applyMatrix (saturateMatrix 0) c).b ∧
    applyMatrix (saturateMatrix s) ⟨v, v, v, a⟩ = ⟨v, v, v, a⟩ := by
  simp only [applyMatrix, saturateMatrix, List.getD_cons_succ, List.getD_cons_zero, ColorF.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> grind

/-- `saturate` preserves the (0.213, 0.715, 0.072)-weighted luminance exactly. -/
theorem saturate_preserves_luminance (c : ColorF) (s : Rat) :
    let d := applyMatrix (saturateMatrix s) c
    0.213 * d.r + 0.715 * d.g + 0.072 * d.b = 0.213 * c.r + 0.715 * c.g + 0.072 * c.b := by
  simp only [applyMatrix, saturateMatrix, List.getD_cons_succ, List.getD_cons_zero]; grind

/-- Every `hueRotate` matrix fixes grays (all rows sum to 1 in the RGB part). -/
theorem hue_rotate_fixes_gray (c n v a : Rat) :
    applyMatrix (hueRotateMatrix c n) ⟨v, v, v, a⟩ = ⟨v, v, v, a⟩ := by
  simp only [applyMatrix, hueRotateMatrix, List.getD_cons_succ, List.getD_cons_zero, ColorF.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- The printed (rounded) `hueRotate` coefficients are not exactly luminance preserving: the
    sine part drifts by `0.000212·sin θ` on the red channel. -/
theorem hue_rotate_luminance_drift (n : Rat) :
    let d := applyMatrix (hueRotateMatrix 0 n) ⟨1, 0, 0, 1⟩
    0.213 * d.r + 0.715 * d.g + 0.072 * d.b = 0.213 * (1 - 0) + 0.000212 * n - 0.213 * 0 := by
  simp only [applyMatrix, hueRotateMatrix, List.getD_cons_succ, List.getD_cons_zero]; grind

/-- `luminanceToAlpha`: RGB becomes 0, alpha the luminance; opaque white gives alpha 1. -/
theorem luminance_to_alpha (c : ColorF) :
    applyMatrix luminanceToAlphaMatrix c = ⟨0, 0, 0, 0.2125 * c.r + 0.7154 * c.g + 0.0721 * c.b⟩ ∧
    (applyMatrix luminanceToAlphaMatrix ⟨1, 1, 1, 1⟩).a = 1 := by
  simp only [applyMatrix, luminanceToAlphaMatrix, List.getD_cons_succ, List.getD_cons_zero,
    ColorF.mk.injEq]
  refine ⟨⟨?_, ?_, ?_, ?_⟩, ?_⟩ <;> grind

/-- The saturate/hueRotate weights sum to 1, as do the luminanceToAlpha weights. -/
theorem weight_sums : (0.213 : Rat) + 0.715 + 0.072 = 1 ∧ (0.2125 : Rat) + 0.7154 + 0.0721 = 1 := by
  constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let a := "spec:filters.html#feColorMatrixElement"
  let ids := ["filters.feColorMatrixElement", "element.feColorMatrix", "attribute.type",
    "attribute.values", "filters.InterfaceSVGFEColorMatrixElement"]
  [ ⟨``identity_matrix_identity, .spec, s, a, "-", ids,
      "The default matrix values are the identity."⟩,
    ⟨``defaults_are_identity, .spec, s, a, "-", ids,
      "saturate defaults to 1 and hueRotate to 0, both the identity."⟩,
    ⟨``saturate_gray, .spec, s, a, "-", ids,
      "saturate(0) produces grays; grays are fixed by every saturate."⟩,
    ⟨``saturate_preserves_luminance, .spec, s, a, "-", ids,
      "saturate preserves the 0.213/0.715/0.072 luminance exactly."⟩,
    ⟨``hue_rotate_fixes_gray, .spec, s, a, "-", ids, "hueRotate fixes grays for every angle."⟩,
    ⟨``hue_rotate_luminance_drift, .spec, s, a, "-", ids,
      "The rounded hueRotate constants drift luminance by 0.000212*sin(theta)."⟩,
    ⟨``luminance_to_alpha, .spec, s, a, "-", ids,
      "luminanceToAlpha zeroes RGB and writes 0.2125R+0.7154G+0.0721B to alpha."⟩,
    ⟨``weight_sums, .spec, s, a, "-", ids, "Both luminance weight sets sum to 1."⟩ ]

end SvgSkiaLean.Spec.Filters.ColorMatrix

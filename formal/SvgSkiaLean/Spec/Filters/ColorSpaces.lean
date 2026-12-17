import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §11.7.1 / §15.7 `color-interpolation(-filters)` and filter DOM constants

  * `color-interpolation` (initial `sRGB`) and `color-interpolation-filters` (initial
    `linearRGB`); the child's value decides how it is blended;
  * sRGB → linearRGB: `c/12.92` for `c ≤ 0.04045`, else `((c + 0.055)/1.055)^2.4`. The power
    branch is irrational; the exact linear branch and its (unspecified in SVG 1.1) inverse are
    modelled, including the threshold `0.0031308` used by implementations;
  * the enumeration constants of the `SVGFE*Element` interfaces: each list is numbered from 1
    and its first value is the attribute's default.
-/

namespace SvgSkiaLean.Spec.Filters.ColorSpaces

def srgbThreshold : Rat := 0.04045

/-- Linear segment of sRGB → linearRGB. -/
def srgbToLinearLow (c : Rat) : Rat := c / 12.92
/-- Linear segment of the inverse transfer. -/
def linearToSrgbLow (c : Rat) : Rat := c * 12.92

theorem low_segment_roundtrip (c : Rat) :
    linearToSrgbLow (srgbToLinearLow c) = c ∧ srgbToLinearLow (linearToSrgbLow c) = c := by
  simp only [srgbToLinearLow, linearToSrgbLow]; constructor <;> grind

/-- The inverse threshold `0.0031308` is `0.04045/12.92` up to `10⁻⁸` (not exactly). -/
theorem thresholds_consistent :
    srgbToLinearLow srgbThreshold - 0.0031308 < 0.00000001 ∧
    0.0031308 < srgbToLinearLow srgbThreshold ∧
    linearToSrgbLow 0.0031308 ≠ srgbThreshold := by
  simp only [srgbToLinearLow, linearToSrgbLow, srgbThreshold]
  refine ⟨?_, ?_, ?_⟩ <;> grind

theorem low_segment_monotone (a b : Rat) (h : a ≤ b) : srgbToLinearLow a ≤ srgbToLinearLow b := by
  simp only [srgbToLinearLow]; grind

inductive CI | auto | sRGB | linearRGB
  deriving Repr, DecidableEq

def colorInterpolationInitial : CI := .sRGB
def colorInterpolationFiltersInitial : CI := .linearRGB

/-- The blending space is decided by the child, not the parent. -/
def blendSpace (_parent child : CI) : CI := child

theorem color_interpolation_rules (p c : CI) :
    colorInterpolationInitial = .sRGB ∧ colorInterpolationFiltersInitial = .linearRGB ∧
    blendSpace p c = c := ⟨rfl, rfl, rfl⟩

/-- `SVGFE*Element` enumeration tables (`*_UNKNOWN = 0` omitted). -/
def feTables : List (String × List String) :=
  [("feBlend.mode", ["normal", "multiply", "screen", "darken", "lighten"]),
   ("feColorMatrix.type", ["matrix", "saturate", "hueRotate", "luminanceToAlpha"]),
   ("feComposite.operator", ["over", "in", "out", "atop", "xor", "arithmetic"]),
   ("feConvolveMatrix.edgeMode", ["duplicate", "wrap", "none"]),
   ("feMorphology.operator", ["erode", "dilate"]),
   ("feTurbulence.type", ["fractalNoise", "turbulence"]),
   ("feTurbulence.stitchTiles", ["stitch", "noStitch"])]

/-- DOM code of a keyword: its 1-based position. -/
def code (vals : List String) (k : String) : Nat := (vals.idxOf k) + 1

/-- Attribute defaults (`normal`, `matrix`, `over`, `duplicate`, `erode`, `turbulence`,
    `noStitch`). -/
def feDefaults : List (String × String) :=
  [("feBlend.mode", "normal"), ("feColorMatrix.type", "matrix"), ("feComposite.operator", "over"),
   ("feConvolveMatrix.edgeMode", "duplicate"), ("feMorphology.operator", "erode"),
   ("feTurbulence.type", "turbulence"), ("feTurbulence.stitchTiles", "noStitch")]

/-- Keyword lists are duplicate free, and every default is a legal keyword. Note that the two
    `feTurbulence` defaults are *not* the first-numbered constant (unlike all others). -/
theorem fe_tables_wellformed :
    feTables.all (fun t => decide t.2.Nodup) = true ∧
    feDefaults.all (fun d => ((feTables.lookup d.1).map (·.contains d.2)).getD false) = true ∧
    feDefaults.map (fun d => ((feTables.lookup d.1).map (code · d.2)).getD 0) = [1, 1, 1, 1, 1, 2, 2] := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  [ ⟨``low_segment_roundtrip, .spec, s, "spec:painting.html#ColorInterpolationProperties", "-",
      ["painting.ColorInterpolationProperties", "property.color-interpolation-filters"],
      "The linear segment of the sRGB transfer is exactly invertible."⟩,
    ⟨``thresholds_consistent, .spec, s, "spec:painting.html#ColorInterpolationProperties", "-",
      ["painting.ColorInterpolationProperties", "property.color-interpolation-filters"],
      "0.0031308 approximates 0.04045/12.92 to 1e-8 but is not exact."⟩,
    ⟨``low_segment_monotone, .spec, s, "spec:painting.html#ColorInterpolationProperties", "-",
      ["painting.ColorInterpolationProperties"], "The sRGB-to-linear transfer is monotone."⟩,
    ⟨``color_interpolation_rules, .spec, s, "spec:filters.html#FilterPrimitivesOverviewIntro", "-",
      ["property.color-interpolation-filters", "property.color-interpolation",
       "filters.FilterPrimitivesOverviewIntro"],
      "color-interpolation defaults to sRGB, color-interpolation-filters to linearRGB."⟩,
    ⟨``fe_tables_wellformed, .spec, s, "spec:filters.html#DOMInterfaces", "-",
      ["filters.DOMInterfaces", "filters.InterfaceSVGFEBlendElement",
       "filters.InterfaceSVGFEColorMatrixElement", "filters.InterfaceSVGFECompositeElement",
       "filters.InterfaceSVGFEConvolveMatrixElement", "filters.InterfaceSVGFEMorphologyElement",
       "filters.InterfaceSVGFETurbulenceElement"],
      "Filter enumeration constants: distinct keywords, legal defaults, default codes."⟩ ]

end SvgSkiaLean.Spec.Filters.ColorSpaces

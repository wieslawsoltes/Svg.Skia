import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/TransformsService.cs — `ToDeviceValue` (units)

  Absolute unit conversion with `ppi = SvgDocument.PointsPerInch` and `cmInInch = 2.54`:
  `in → v·ppi`, `cm → v/2.54·ppi`, `mm → v/10/2.54·ppi`, `pt → v/72·ppi`, `pc → v·12/72·ppi`,
  `px/user → v`; `em → fontSize·v` (fallback `9pt`), `ex → 0.5·em`; percentages resolve
  against the bounds width/height (+offset) or the normalised diagonal.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.TransformsServiceUnits

inductive Unit' | user | px | inch | cm | mm | pt | pc
  deriving DecidableEq, Repr

def toDevice (ppi : Rat) (u : Unit') (v : Rat) : Rat :=
  match u with
  | .user => v
  | .px => v
  | .inch => v * ppi
  | .cm => v / (254 / 100) * ppi
  | .mm => v / 10 / (254 / 100) * ppi
  | .pt => v / 72 * ppi
  | .pc => v * 12 / 72 * ppi

/-- CSS absolute-unit relations hold exactly: `1in = 2.54cm = 25.4mm = 72pt = 6pc`. -/
theorem absolute_unit_relations (ppi : Rat) :
    toDevice ppi .inch 1 = toDevice ppi .cm (254 / 100) ∧
    toDevice ppi .inch 1 = toDevice ppi .mm (254 / 10) ∧
    toDevice ppi .inch 1 = toDevice ppi .pt 72 ∧
    toDevice ppi .inch 1 = toDevice ppi .pc 6 ∧
    toDevice ppi .pc 1 = toDevice ppi .pt 12 := by
  simp only [toDevice]; refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> grind

/-- Every unit conversion is linear in the value. -/
theorem to_device_linear (ppi : Rat) (u : Unit') (a b k : Rat) :
    toDevice ppi u (a + k * b) = toDevice ppi u a + k * toDevice ppi u b := by
  cases u <;> simp only [toDevice] <;> grind

/-- `em` with a known owner font size and the `ex ≈ 0.5em` approximation (CSS/SVG allowed). -/
def em (fontSize v : Rat) : Rat := fontSize * v
def ex (fontSize v : Rat) : Rat := fontSize * v * (1 / 2)

theorem ex_is_half_em (fs v : Rat) : ex fs v = em fs v / 2 := by
  simp only [ex, em]; grind

/-- Fallback `em` without owner: `9pt`, i.e. `12px` at 96ppi (CSS initial `medium` is 16px). -/
def emFallback (ppi v : Rat) : Rat := v * 9 / 72 * ppi

theorem em_fallback_at_96ppi : emFallback 96 1 = 12 := by
  simp only [emFallback]; grind

/-- Percentages: horizontal `w/100·v`, offset adds the origin; `Other` uses the normalised
    diagonal `sqrt(w²+h²)/sqrt 2`, compared here in squared form against SVG's
    `sqrt((w²+h²)/2)`. -/
def pctHorizontal (w v : Rat) : Rat := w / 100 * v
def pctHorizontalOffset (x w v : Rat) : Rat := w / 100 * v + x

theorem pct_offset_shift (x w v : Rat) : pctHorizontalOffset x w v = x + pctHorizontal w v := by
  simp only [pctHorizontalOffset, pctHorizontal]; grind

theorem pct_full_is_extent (w : Rat) : pctHorizontal w 100 = w := by
  simp only [pctHorizontal]; grind

/-- `(sqrt(w²+h²)/sqrt 2)² = (w²+h²)/2` — the implementation's diagonal equals SVG's
    normalised diagonal. -/
theorem normalized_diagonal_squared (w h d : Rat) (hd : d * d * 2 = w * w + h * h) :
    d * d = (w * w + h * h) / 2 := by grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/TransformsService/Units"
  let f := "src/Svg.Model/Services/TransformsService.cs"
  [ ⟨``absolute_unit_relations, .impl, s, f, "L12-L76", ["coords.Units", "types.BasicDataTypes", "types.InterfaceSVGLength"],
      "Absolute units satisfy 1in = 2.54cm = 25.4mm = 72pt = 6pc."⟩,
    ⟨``to_device_linear, .impl, s, f, "L12-L76", ["coords.Units"], "Unit conversion is linear."⟩,
    ⟨``ex_is_half_em, .impl, s, f, "L24-L46", ["coords.Units", "property.font-size"], "ex is approximated as 0.5em."⟩,
    ⟨``em_fallback_at_96ppi, .impl, s, f, "L24-L35", ["property.font-size"],
      "Owner-less em falls back to 9pt = 12px at 96 ppi (CSS medium is 16px)."⟩,
    ⟨``pct_offset_shift, .impl, s, f, "L78-L95", ["coords.Units"], "Offset percentages add the bounds origin."⟩,
    ⟨``pct_full_is_extent, .impl, s, f, "L78-L95", ["coords.Units"], "100% resolves to the full extent."⟩,
    ⟨``normalized_diagonal_squared, .impl, s, f, "L139-L142", ["coords.Units"],
      "Other-direction percentages use the normalised diagonal sqrt((w²+h²)/2)."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.TransformsServiceUnits

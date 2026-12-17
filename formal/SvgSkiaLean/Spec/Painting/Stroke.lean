import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Types.Numbers

/-!
  # SVG 1.1 §11.4 Stroke properties: width, caps, joins, miter limit

  * `stroke-width`: negative is an error, zero paints no stroke;
  * `stroke-linecap`: `butt` ends at the endpoint, `round`/`square` extend by `w/2`;
    zero-length subpaths are painted only for `round`/`square`;
  * `stroke-linejoin`/`stroke-miterlimit`: `miterLength / stroke-width = 1 / sin(θ/2)`.
    With `c = cos θ` this is exactly `(miterLength / w)² = 2 / (1 - c)`, so the miter is kept
    iff `2 ≤ L² (1 - c)` — a rational criterion. `miterlimit < 1` is an error.
-/

namespace SvgSkiaLean.Spec.Painting.Stroke
open SvgSkiaLean.Spec.Types.Numbers

inductive LineCap | butt | round | square
  deriving Repr, DecidableEq
inductive LineJoin | miter | round | bevel
  deriving Repr, DecidableEq

/-- Stroke width status: `none` = error, `some false` = nothing painted. -/
def strokeWidthStatus (w : Rat) : Option Bool := if w < 0 then none else some (decide (0 < w))

theorem stroke_width_status_spec (w : Rat) :
    (strokeWidthStatus w = none ↔ w < 0) ∧ (strokeWidthStatus 0 = some false) ∧
    (0 < w → strokeWidthStatus w = some true) := by
  refine ⟨?_, ?_, fun h => ?_⟩
  · unfold strokeWidthStatus; split <;> simp_all
  · simp [strokeWidthStatus]
  · have : ¬ w < 0 := by grind
    simp [strokeWidthStatus, this, h]

/-- How far the stroke outline extends past an open endpoint. -/
def capExtension (cap : LineCap) (w : Rat) : Rat :=
  match cap with
  | .butt => 0
  | .round | .square => w / 2

/-- Whether a zero-length subpath is painted (as a dot / square of side `w`). -/
def zeroLengthPainted (cap : LineCap) : Bool := cap != .butt

theorem cap_rules (w : Rat) :
    capExtension .butt w = 0 ∧ capExtension .round w = w / 2 ∧ capExtension .square w = w / 2 ∧
    zeroLengthPainted .butt = false ∧ zeroLengthPainted .round = true ∧
    zeroLengthPainted .square = true := by
  simp [capExtension, zeroLengthPainted]

/-- Stroke outline extent of a horizontal segment `[x0, x1]` (`x0 ≤ x1`) at height `y`:
    `(left, right, top, bottom)`. -/
def segmentOutline (cap : LineCap) (w x0 x1 y : Rat) : Rat × Rat × Rat × Rat :=
  (x0 - capExtension cap w, x1 + capExtension cap w, y - w / 2, y + w / 2)

/-- The outline is centred on the path: half the width on each side. -/
theorem outline_centered (cap : LineCap) (w x0 x1 y : Rat) :
    let o := segmentOutline cap w x0 x1 y
    o.2.2.2 - o.2.2.1 = w ∧ (o.2.2.1 + o.2.2.2) / 2 = y := by
  simp only [segmentOutline]; constructor <;> grind

/-- `(miterLength / strokeWidth)²` for joint angle `θ` with `c = cos θ`. -/
def miterRatioSq (c : Rat) : Rat := 2 / (1 - c)

/-- Join actually used: a miter whose ratio exceeds the limit becomes a bevel. -/
def effectiveJoin (j : LineJoin) (limit c : Rat) : LineJoin :=
  match j with
  | .miter => if 2 ≤ limit * limit * (1 - c) then .miter else .bevel
  | j => j

/-- `1/sin²(θ/2) = 2/(1 - cos θ)` and the miter criterion `ratio ≤ limit`. -/
theorem miter_criterion (limit c : Rat) (hc : c < 1) :
    (effectiveJoin .miter limit c = .miter ↔ miterRatioSq c ≤ limit * limit) := by
  simp only [effectiveJoin, miterRatioSq]
  have h1 : 0 < 1 - c := by grind
  constructor
  · intro h; split at h
    · rename_i hle
      have : 2 / (1 - c) * (1 - c) = 2 := Rat.div_mul_cancel (by grind)
      have hd := (Rat.div_lt_iff h1 (a := 2) (c := limit * limit))
      apply Classical.byContradiction; intro hn
      have := Rat.not_le.mp hn
      have := Rat.mul_lt_mul_of_pos_right this h1
      grind
    · cases h
  · intro h
    have : 2 ≤ limit * limit * (1 - c) := by
      have := Rat.mul_le_mul_of_nonneg_right h (Rat.le_of_lt h1)
      have e : 2 / (1 - c) * (1 - c) = 2 := Rat.div_mul_cancel (by grind)
      grind
    simp [this]

/-- The miter ratio is at least 1 (θ = 180°, `c = -1`, is the minimum). -/
theorem miter_ratio_ge_one (c : Rat) (h1 : -1 ≤ c) (h2 : c < 1) : 1 ≤ miterRatioSq c := by
  simp only [miterRatioSq]
  have hp : 0 < 1 - c := by grind
  have := (Rat.lt_div_iff hp (a := 1) (b := 2))
  apply Classical.byContradiction; intro hn
  have hlt := Rat.not_le.mp hn
  have := (Rat.div_lt_iff hp (a := 2) (c := 1)).mp hlt
  grind

/-- Sharper joins (larger `cos θ`) have longer miters. -/
theorem miter_ratio_monotone (c d : Rat) (hcd : c ≤ d) (hd : d < 1) :
    miterRatioSq c ≤ miterRatioSq d := by
  simp only [miterRatioSq]
  have hc1 : 0 < 1 - c := by grind
  have hd1 : 0 < 1 - d := by grind
  apply Classical.byContradiction; intro hn
  have hlt := Rat.not_le.mp hn
  have e1 : 2 / (1 - c) * (1 - c) = 2 := Rat.div_mul_cancel (by grind)
  have e2 : 2 / (1 - d) * (1 - d) = 2 := Rat.div_mul_cancel (by grind)
  have h3 := Rat.mul_le_mul_of_nonneg_left (show 1 - d ≤ 1 - c by grind)
    (Rat.le_of_lt (div_pos_rat (show (0:Rat) < 2 by grind) hd1))
  have h4 := Rat.mul_lt_mul_of_pos_right hlt hc1
  grind

/-- The specification's examples: a limit of 4 (the initial value) bevels exactly when
    `cos θ > 7/8` (θ ≈ 28.96°); a limit of 10 when `cos θ > 0.98` (θ ≈ 11.48°); and 1.414 already
    bevels at θ = 90° because `1.414 < √2`. -/
theorem miter_limit_examples :
    effectiveJoin .miter 4 (7 / 8) = .miter ∧ effectiveJoin .miter 4 (8 / 9) = .bevel ∧
    effectiveJoin .miter 10 (98 / 100) = .miter ∧ effectiveJoin .miter 10 (99 / 100) = .bevel ∧
    effectiveJoin .miter (1414 / 1000) 0 = .bevel ∧ effectiveJoin .miter (1415 / 1000) 0 = .miter := by
  simp only [effectiveJoin]
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> split <;> first | rfl | (exfalso; grind)

/-- `stroke-miterlimit` must be a number ≥ 1; other values are errors. -/
def miterLimitValid (l : Rat) : Bool := decide (1 ≤ l)

theorem miter_limit_valid_spec : miterLimitValid 4 = true ∧ miterLimitValid (1 / 2) = false := by
  simp only [miterLimitValid, decide_eq_true_eq, decide_eq_false_iff_not]; constructor <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Painting"
  let a := "spec:painting.html#StrokeProperties"
  [ ⟨``stroke_width_status_spec, .spec, s, a, "-",
      ["painting.StrokeProperties#6", "painting.StrokeProperties", "property.stroke-width"],
      "stroke-width: negative is an error, zero paints no stroke."⟩,
    ⟨``cap_rules, .spec, s, a, "-", ["painting.StrokeProperties#5", "painting.StrokeProperties", "property.stroke-linecap"],
      "butt ends at the endpoint, round/square extend w/2; zero-length subpaths need round/square."⟩,
    ⟨``outline_centered, .spec, s, a, "-", ["painting.StrokeProperties", "property.stroke"],
      "The stroke outline extends w/2 on each side of the path."⟩,
    ⟨``miter_criterion, .spec, s, a, "-",
      ["painting.StrokeProperties", "property.stroke-linejoin", "property.stroke-miterlimit"],
      "Miter kept iff (1/sin(θ/2))² = 2/(1-cos θ) <= miterlimit²; else bevel."⟩,
    ⟨``miter_ratio_ge_one, .spec, s, a, "-", ["property.stroke-miterlimit"],
      "The miter ratio is always at least 1."⟩,
    ⟨``miter_ratio_monotone, .spec, s, a, "-", ["property.stroke-miterlimit"],
      "Sharper joins have longer miters."⟩,
    ⟨``miter_limit_examples, .spec, s, a, "-",
      ["property.stroke-miterlimit", "property.stroke-linejoin"],
      "Limits 4 / 10 cut at cos θ = 7/8 / 0.98; 1.414 already bevels at 90 degrees."⟩,
    ⟨``miter_limit_valid_spec, .spec, s, a, "-", ["property.stroke-miterlimit"],
      "stroke-miterlimit values below 1 are errors."⟩ ]

end SvgSkiaLean.Spec.Painting.Stroke

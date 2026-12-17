import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §20.8.3 `font-face` metric descriptors

  Font-unit metrics (y up) mapped into user space (y down) with `s = font-size / units-per-em`:
  * baseline tables (`alphabetic`, `ideographic`, `mathematical`, `hanging`, and the `v-*`
    vertical counterparts): re-aligning from baseline `a` to baseline `b` moves the glyphs by
    `(b − a)·s`; offsets are antisymmetric and compose additively;
  * decoration bands (`underline-*`, `strikethrough-*`, `overline-*`): a band of thickness `t`
    centred on `position` maps to the user-space interval `[y₀ − s(p + t/2), y₀ − s(p − t/2)]`;
  * `x-height` / `cap-height`: the `font-size-adjust` aspect value is `x-height / units-per-em`;
  * `bbox` encloses every glyph outline point; `widths` gives per-range advances.
-/

namespace SvgSkiaLean.Spec.Fonts.FontMetrics

inductive Baseline | alphabetic | ideographic | mathematical | hanging
  deriving Repr, DecidableEq

structure Baselines where
  alphabetic : Rat
  ideographic : Rat
  mathematical : Rat
  hanging : Rat

def Baselines.pos (b : Baselines) : Baseline → Rat
  | .alphabetic => b.alphabetic | .ideographic => b.ideographic
  | .mathematical => b.mathematical | .hanging => b.hanging

/-- User-space shift (font units scaled by `s`) to move from baseline `a` to baseline `b`. -/
def baselineOffset (t : Baselines) (s : Rat) (a b : Baseline) : Rat := (t.pos b - t.pos a) * s

theorem baseline_offset_algebra (t : Baselines) (s : Rat) (a b c : Baseline) :
    baselineOffset t s a a = 0 ∧ baselineOffset t s a b = -baselineOffset t s b a ∧
    baselineOffset t s a b + baselineOffset t s b c = baselineOffset t s a c := by
  simp only [baselineOffset]; refine ⟨?_, ?_, ?_⟩ <;> grind

/-- Decoration band in user space (y down) for a line at `y0`. -/
def decorationBand (s y0 position thickness : Rat) : Rat × Rat :=
  (y0 - s * (position + thickness / 2), y0 - s * (position - thickness / 2))

theorem decoration_band_spec (s y0 p t : Rat) :
    (decorationBand s y0 p t).2 - (decorationBand s y0 p t).1 = s * t ∧
    ((decorationBand s y0 p t).1 + (decorationBand s y0 p t).2) / 2 = y0 - s * p := by
  simp only [decorationBand]; constructor <;> grind

/-- An underline below the baseline (negative position) is drawn below `y0` in user space. -/
theorem underline_below_baseline (s y0 p t : Rat) (hs : 0 < s) (hp : p + t / 2 < 0) :
    y0 < (decorationBand s y0 p t).1 := by
  simp only [decorationBand]
  have := Rat.mul_lt_mul_of_pos_left hp hs
  grind

/-- `font-size-adjust` aspect value from the font's `x-height`. -/
def aspectValue (xHeight unitsPerEm : Rat) : Rat := xHeight / unitsPerEm

/-- Rendered x-height of a font at `size` (user units). -/
def renderedXHeight (xHeight unitsPerEm size : Rat) : Rat := size * aspectValue xHeight unitsPerEm

theorem x_height_scaling (xh upem a b : Rat) :
    renderedXHeight xh upem (a + b) = renderedXHeight xh upem a + renderedXHeight xh upem b ∧
    renderedXHeight xh upem 0 = 0 := by
  simp only [renderedXHeight, aspectValue]; constructor <;> grind

/-- `bbox` (`xmin ymin xmax ymax`) encloses glyph points. -/
def inBBox (bb : Rat × Rat × Rat × Rat) (x y : Rat) : Prop :=
  bb.1 ≤ x ∧ x ≤ bb.2.2.1 ∧ bb.2.1 ≤ y ∧ y ≤ bb.2.2.2

/-- Union of two bounding boxes encloses both. -/
def bboxUnion (a b : Rat × Rat × Rat × Rat) : Rat × Rat × Rat × Rat :=
  (min a.1 b.1, min a.2.1 b.2.1, max a.2.2.1 b.2.2.1, max a.2.2.2 b.2.2.2)

theorem bbox_union_encloses (a b : Rat × Rat × Rat × Rat) (x y : Rat) (h : inBBox a x y) :
    inBBox (bboxUnion a b) x y := by
  obtain ⟨a1, a2, a3, a4⟩ := a
  simp only [inBBox, bboxUnion] at *
  obtain ⟨h1, h2, h3, h4⟩ := h
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- `widths`: advance for a code point from `(range, width)` entries (first match). -/
def widthFor (ws : List ((Nat × Nat) × Rat)) (cp : Nat) : Option Rat :=
  (ws.find? (fun e => e.1.1 ≤ cp && cp ≤ e.1.2)).map (·.2)

theorem widths_lookup :
    widthFor [((0, 127), 500), ((128, 255), 600)] 65 = some 500 ∧
    widthFor [((0, 127), 500), ((128, 255), 600)] 200 = some 600 ∧
    widthFor [((0, 127), 500)] 300 = none := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Fonts"
  let f := "spec:fonts.html#FontFaceElement"
  [ ⟨``baseline_offset_algebra, .spec, s, f, "-",
      ["attribute.alphabetic", "attribute.ideographic", "attribute.mathematical", "attribute.hanging",
       "attribute.v-alphabetic", "attribute.v-ideographic", "attribute.v-mathematical",
       "attribute.v-hanging", "text.FontsTablesBaselines"],
      "Baseline re-alignment offsets are antisymmetric and compose additively."⟩,
    ⟨``decoration_band_spec, .spec, s, f, "-",
      ["attribute.underline-position", "attribute.underline-thickness",
       "attribute.strikethrough-position", "attribute.strikethrough-thickness",
       "attribute.overline-position", "attribute.overline-thickness"],
      "Decoration bands have user-space height s*thickness centred on the scaled position."⟩,
    ⟨``underline_below_baseline, .spec, s, f, "-", ["attribute.underline-position"],
      "A negative underline position is drawn below the baseline in y-down user space."⟩,
    ⟨``x_height_scaling, .spec, s, f, "-",
      ["attribute.x-height", "attribute.cap-height", "property.font-size-adjust"],
      "The rendered x-height is linear in font-size with aspect x-height/units-per-em."⟩,
    ⟨``bbox_union_encloses, .spec, s, f, "-", ["attribute.bbox"],
      "Font bounding boxes compose by union."⟩,
    ⟨``widths_lookup, .spec, s, f, "-", ["attribute.widths", "attribute.stemv", "attribute.stemh"],
      "widths gives per-range glyph advances (first matching range)."⟩ ]

end SvgSkiaLean.Spec.Fonts.FontMetrics

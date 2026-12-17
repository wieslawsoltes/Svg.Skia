import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.7–10.9 Text layout direction, glyph orientation, alignment and baselines

  * `text-anchor` per text chunk: `start` shift 0, `middle` −advance/2, `end` −advance; with
    `direction: rtl` the start/end roles swap (the inline progression runs right to left);
  * `writing-mode`: `lr-tb | rl-tb | tb-rl | lr | rl | tb` (initial `lr-tb`); `tb*` is vertical;
  * `glyph-orientation-*` angles are restricted to `0, 90, 180, 270` (mod 360);
  * `baseline-shift`: `baseline` 0, percentages of the line height (= `font-size`), lengths;
    nested shifts add up; shifts never change the current text position (positive = up).
-/

namespace SvgSkiaLean.Spec.Text.Alignment

inductive Anchor | start | middle | stop
  deriving Repr, DecidableEq

/-- Shift applied to a text chunk of total advance `adv` (`rtl` flips start and end). -/
def textAnchorShift (a : Anchor) (rtl : Bool) (adv : Rat) : Rat :=
  match a, rtl with
  | .start, false => 0
  | .stop, false => -adv
  | .start, true => -adv
  | .stop, true => 0
  | .middle, _ => -adv / 2

/-- Extent `[left, right]` of a horizontal chunk anchored at `p`. -/
def chunkExtent (a : Anchor) (rtl : Bool) (p adv : Rat) : Rat × Rat :=
  let l := p + textAnchorShift a rtl adv
  (l, l + adv)

theorem anchor_extents (p adv : Rat) :
    chunkExtent .start false p adv = (p, p + adv) ∧
    chunkExtent .stop false p adv = (p - adv, p) ∧
    ((chunkExtent .middle false p adv).1 + (chunkExtent .middle false p adv).2) / 2 = p ∧
    chunkExtent .start true p adv = chunkExtent .stop false p adv := by
  simp only [chunkExtent, textAnchorShift, Prod.mk.injEq]
  refine ⟨⟨?_, ?_⟩, ⟨?_, ?_⟩, ?_, ?_⟩ <;> grind

/-- `middle` is independent of direction. -/
theorem middle_direction_independent (adv : Rat) :
    textAnchorShift .middle true adv = textAnchorShift .middle false adv := rfl

inductive WritingMode | lrTb | rlTb | tbRl | lr | rl | tb
  deriving Repr, DecidableEq

def isVertical : WritingMode → Bool | .tbRl | .tb => true | _ => false
def inlineRtl : WritingMode → Bool | .rlTb | .rl => true | _ => false

theorem writing_mode_rules :
    isVertical .lrTb = false ∧ isVertical .tb = true ∧ inlineRtl .rl = true ∧
    inlineRtl .lr = false := by decide

/-- Glyph orientation values: only multiples of 90° (normalised into `[0, 360)`). -/
def orientationValid (deg : Int) : Bool := deg % 90 == 0

def normalizeOrientation (deg : Int) : Int := deg % 360

theorem orientation_rules :
    orientationValid 270 = true ∧ orientationValid 45 = false ∧ normalizeOrientation (-90) = 270 ∧
    normalizeOrientation 450 = 90 := by decide

/-- Vertical text `glyph-orientation-vertical: auto`: fullwidth (ideographic) characters are
    upright (0°), other characters rotated 90°. -/
def autoVerticalOrientation (fullwidth : Bool) : Int := if fullwidth then 0 else 90

theorem auto_vertical : autoVerticalOrientation true = 0 ∧ autoVerticalOrientation false = 90 :=
  ⟨rfl, rfl⟩

inductive BaselineShift | baseline | percent (p : Rat) | length (l : Rat)
  deriving Repr, DecidableEq

/-- Shift amount (positive = towards the top) for a given `font-size` (line height). -/
def shiftAmount (fontSize : Rat) : BaselineShift → Rat
  | .baseline => 0
  | .percent p => p / 100 * fontSize
  | .length l => l

/-- Nested shifts add; the y coordinate of the glyph baseline (y-down) moves by `-total`. -/
def nestedShift (fontSizes : List Rat) (shifts : List BaselineShift) : Rat :=
  ((fontSizes.zip shifts).map (fun p => shiftAmount p.1 p.2)).sum

theorem baseline_shift_rules (fs : Rat) :
    shiftAmount fs .baseline = 0 ∧ shiftAmount 20 (.percent 50) = 10 ∧
    nestedShift [fs, 20] [.baseline, .length 3] = 3 ∧
    nestedShift [20, 10] [.percent 50, .percent 50] = 15 := by
  simp only [shiftAmount, nestedShift, List.zip_cons_cons, List.zip_nil_right, List.map_cons,
    List.map_nil, List.sum_cons, List.sum_nil]
  refine ⟨trivial, ?_, ?_, ?_⟩ <;> grind

/-- Baseline keywords of `dominant-baseline` / `alignment-baseline` (both default `auto`). -/
def baselineKeywords : List String :=
  ["auto", "baseline", "before-edge", "text-before-edge", "middle", "central", "after-edge",
   "text-after-edge", "ideographic", "alphabetic", "hanging", "mathematical"]

theorem baseline_keywords : baselineKeywords.length = 12 ∧ baselineKeywords.Nodup ∧
    baselineKeywords.head? = some "auto" := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  [ ⟨``anchor_extents, .spec, s, "spec:text.html#TextAlignmentProperties", "-",
      ["text.TextAlignmentProperties", "property.text-anchor", "property.direction"],
      "text-anchor start/middle/end place the chunk after/around/before the anchor; rtl swaps."⟩,
    ⟨``middle_direction_independent, .spec, s, "spec:text.html#TextAlignmentProperties", "-",
      ["property.text-anchor", "text.RelationshipWithBiDirectionality", "property.unicode-bidi"],
      "text-anchor middle does not depend on direction."⟩,
    ⟨``writing_mode_rules, .spec, s, "spec:text.html#SettingInlineProgressionDirection", "-",
      ["text.SettingInlineProgressionDirection#1", "text.SettingInlineProgressionDirection", "property.writing-mode"],
      "writing-mode selects horizontal/vertical and the inline progression direction."⟩,
    ⟨``orientation_rules, .spec, s, "spec:text.html#GlyphOrientation", "-",
      ["text.GlyphOrientation", "property.glyph-orientation-horizontal",
       "property.glyph-orientation-vertical"],
      "Glyph orientation angles are restricted to multiples of 90 degrees."⟩,
    ⟨``auto_vertical, .spec, s, "spec:text.html#GlyphOrientation", "-",
      ["text.GlyphOrientation", "property.glyph-orientation-vertical"],
      "Vertical auto orientation: fullwidth upright, others rotated 90 degrees."⟩,
    ⟨``baseline_shift_rules, .spec, s, "spec:text.html#BaselineAlignmentProperties", "-",
      ["text.BaselineAlignmentProperties", "property.baseline-shift"],
      "baseline-shift percentages use font-size; nested shifts add."⟩,
    ⟨``baseline_keywords, .spec, s, "spec:text.html#BaselineAlignmentProperties", "-",
      ["property.dominant-baseline", "property.alignment-baseline", "text.FontsTablesBaselines"],
      "dominant-/alignment-baseline keyword set (12 distinct, default auto)."⟩ ]

end SvgSkiaLean.Spec.Text.Alignment

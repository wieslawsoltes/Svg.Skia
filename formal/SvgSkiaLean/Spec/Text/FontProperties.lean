import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §10.10–10.12 Font properties, spacing properties, text decoration

  * `font-size`: absolute keywords scale by 1.2 around `medium`; percentages and `em` are relative
    to the parent's computed size, and the *computed* value is inherited;
  * `font-weight`: `normal = 400`, `bold = 700`; `bolder`/`lighter` pick the next darker/lighter
    available weight;
  * `font-family`: the first available family in the list is used;
  * `font` shorthand resets every font sub-property to its initial value before setting;
  * `font-size-adjust`: `size · (adjust / aspect)` keeps the x-height constant;
  * per-character advance: glyph advance + `letter-spacing` (+ `word-spacing` after a space);
    a `kerning` length disables auto-kerning and *adds* to `letter-spacing`;
  * `text-decoration` is not inherited but is drawn across descendants with the paint of the
    element that specified it.
-/

namespace SvgSkiaLean.Spec.Text.FontProperties

/-- Absolute size keywords, index 3 = `medium`. -/
def absoluteSizes : List String := ["xx-small", "x-small", "small", "medium", "large", "x-large", "xx-large"]

/-- Scale factor relative to `medium` (`1.2^k`). -/
def absoluteSizeFactor : Int → Rat
  | .ofNat k => (6 / 5) ^ k
  | .negSucc k => ((5 : Rat) / 6) ^ (k + 1)

theorem absolute_size_steps :
    absoluteSizes.length = 7 ∧ absoluteSizes.idxOf "medium" = 3 ∧
    absoluteSizeFactor 0 = 1 ∧ absoluteSizeFactor 1 = 6 / 5 ∧
    absoluteSizeFactor (Int.negSucc 0) = 5 / 6 := by
  refine ⟨by decide, by decide, ?_, ?_, ?_⟩ <;> simp only [absoluteSizeFactor, Rat.pow_succ, Rat.pow_zero] <;> grind

/-- Computed `font-size` from a specified percentage of the parent's computed size. -/
def fontSizePercent (parent p : Rat) : Rat := parent * p / 100

/-- The computed value is inherited: a child's `em` uses the parent's *computed* size, so a
    200% parent and a 50% child give back the grandparent's size. -/
theorem computed_size_inherited (g : Rat) :
    fontSizePercent (fontSizePercent g 200) 50 = g := by simp only [fontSizePercent]; grind

/-- `bolder` / `lighter` with the family's available weights. -/
def bolder (avail : List Nat) (w : Nat) : Nat := ((avail.filter (· > w)).min?).getD w
def lighter (avail : List Nat) (w : Nat) : Nat := ((avail.filter (· < w)).max?).getD w

theorem weight_rules :
    bolder [400, 700] 400 = 700 ∧ bolder [400, 700] 700 = 700 ∧ lighter [300, 400, 700] 700 = 400 ∧
    lighter [400] 400 = 400 := by decide

/-- First available family. -/
def selectFamily (available : String → Bool) (families : List String) : Option String :=
  families.find? available

theorem family_fallback :
    selectFamily (fun f => f == "serif") ["Verdana", "serif"] = some "serif" ∧
    selectFamily (fun _ => false) ["Verdana"] = none := by decide

structure FontProps where
  style : String := "normal"
  variant : String := "normal"
  weight : Nat := 400
  stretch : String := "normal"
  size : String := "medium"
  family : List String := []
  deriving Repr, DecidableEq

/-- `font` shorthand: unspecified sub-properties go back to their initial values. -/
def fontShorthand (size : String) (family : List String) (weight : Option Nat) : FontProps :=
  { size := size, family := family, weight := weight.getD 400 }

theorem font_shorthand_resets (p : FontProps) :
    (fontShorthand "12px" ["serif"] none).style = "normal" ∧
    (fontShorthand "12px" ["serif"] none).weight = 400 ∧
    fontShorthand "12px" ["serif"] (some p.weight) = { size := "12px", family := ["serif"], weight := p.weight } :=
  ⟨rfl, rfl, rfl⟩

/-- `font-size-adjust`: adjusted size keeps `size·aspect` equal to `fontSize·adjust`. -/
def adjustedSize (fontSize adjust aspect : Rat) : Rat := fontSize * (adjust / aspect)

theorem size_adjust_keeps_x_height (fs adj asp : Rat) (h : asp ≠ 0) :
    adjustedSize fs adj asp * asp = fs * adj := by
  simp only [adjustedSize]
  have := Rat.div_mul_cancel (a := adj) h
  grind

/-- Advance contributed by a character. -/
def charAdvance (glyphAdv letterSpacing wordSpacing : Rat) (kerning : Option Rat) (isSpace : Bool) : Rat :=
  glyphAdv + letterSpacing + (kerning.getD 0) + (if isSpace then wordSpacing else 0)

theorem spacing_rules (g l w k : Rat) :
    charAdvance g 0 0 none false = g ∧ charAdvance g l w none false = g + l ∧
    charAdvance g l w none true = g + l + w ∧ charAdvance g l w (some k) false = g + l + k := by
  simp only [charAdvance, Option.getD_none, Option.getD_some]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> simp <;> grind

/-- `text-decoration`: drawn for a descendant iff some element on its chain specifies it; the
    paint used is that of the nearest specifying element. -/
def decorationPaint {α : Type} : List (Option α) → Option α
  | [] => none
  | some p :: _ => some p
  | none :: rest => decorationPaint rest

theorem decoration_propagates {α : Type} (p q : α) :
    decorationPaint [none, none, some p] = some p ∧ decorationPaint [some q, some p] = some q ∧
    decorationPaint ([] : List (Option α)) = none := ⟨rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let f := "spec:text.html#FontPropertiesUsedBySVG"
  [ ⟨``absolute_size_steps, .spec, s, f, "-",
      ["text.FontPropertiesUsedBySVG", "property.font-size", "attribute.font-size"],
      "font-size keywords scale by 1.2 per step around medium."⟩,
    ⟨``computed_size_inherited, .spec, s, f, "-", ["property.font-size", "styling.Inheritance"],
      "The computed font-size is inherited."⟩,
    ⟨``weight_rules, .spec, s, f, "-", ["property.font-weight", "attribute.font-weight"],
      "bolder/lighter pick the next darker/lighter available weight."⟩,
    ⟨``family_fallback, .spec, s, f, "-", ["property.font-family", "attribute.font-family"],
      "The first available font family is used."⟩,
    ⟨``font_shorthand_resets, .spec, s, f, "-",
      ["property.font", "property.font-style", "property.font-variant", "property.font-stretch",
       "attribute.font-style", "attribute.font-variant", "attribute.font-stretch"],
      "The font shorthand resets unspecified sub-properties to their initial values."⟩,
    ⟨``size_adjust_keeps_x_height, .spec, s, f, "-", ["property.font-size-adjust"],
      "font-size-adjust keeps the x-height (size x aspect) constant."⟩,
    ⟨``spacing_rules, .spec, s, "spec:text.html#SpacingProperties", "-",
      ["text.SpacingProperties", "property.letter-spacing", "property.word-spacing",
       "property.kerning"],
      "letter-spacing, word-spacing and a kerning length add to the glyph advance."⟩,
    ⟨``decoration_propagates, .spec, s, "spec:text.html#TextDecorationProperties", "-",
      ["text.TextDecorationProperties", "property.text-decoration"],
      "text-decoration propagates to descendants with the specifying element's paint."⟩ ]

end SvgSkiaLean.Spec.Text.FontProperties

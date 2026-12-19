import SvgSkiaLean.Spec.Fonts.FontElement

/-!
  # SVG 1.1 §20.5 The `glyph` element: non-negative advances

  A glyph's `horiz-adv-x` (defaulting to the font's) is required to be non-negative even for
  right-to-left glyphs. With valid glyph and font advances every effective advance is
  non-negative, so a right-to-left run of glyphs moves the pen monotonically leftwards.
-/

namespace SvgSkiaLean.Spec.Fonts.GlyphElement

open SvgSkiaLean.Spec.Fonts.FontElement

/-- Effective advance: the glyph's own `horiz-adv-x`, else the font's. -/
def effectiveAdvance (fontAdv : Rat) (glyphAdv : Option Rat) : Rat := glyphAdv.getD fontAdv

def glyphsValid (fontAdv : Rat) (gs : List (Option Rat)) : Bool :=
  decide (0 ≤ fontAdv) && gs.all fun g => decide (0 ≤ g.getD 0)

theorem glyph_advances_nonnegative (fontAdv : Rat) (gs : List (Option Rat)) (x : Rat)
    (h : glyphsValid fontAdv gs = true) :
    advancesValid (gs.map (effectiveAdvance fontAdv)) = true ∧
    ∀ i (hi : i + 1 < (penPositions .rtl x (gs.map (effectiveAdvance fontAdv))).length),
      (penPositions .rtl x (gs.map (effectiveAdvance fontAdv)))[i + 1] ≤
        (penPositions .rtl x (gs.map (effectiveAdvance fontAdv)))[i] := by
  have hv : advancesValid (gs.map (effectiveAdvance fontAdv)) = true := by
    simp only [glyphsValid, Bool.and_eq_true, decide_eq_true_eq, List.all_eq_true] at h
    simp only [advancesValid, List.all_map, List.all_eq_true, Function.comp_apply,
      decide_eq_true_eq]
    intro g hg
    have := h.2 g hg
    cases g <;> simp_all [effectiveAdvance]
  exact ⟨hv, rtl_pen_monotone _ x hv⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``glyph_advances_nonnegative, .spec, "Spec/Fonts", "spec:fonts.html#GlyphElement", "-",
      ["fonts.GlyphElement#1", "element.glyph"],
      "Valid glyph advances are non-negative, so RTL glyph runs advance monotonically."⟩ ]

end SvgSkiaLean.Spec.Fonts.GlyphElement

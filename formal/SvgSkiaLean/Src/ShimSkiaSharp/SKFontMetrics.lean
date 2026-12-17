import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKFontMetrics.cs
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKFontMetrics

/-- `SKFontMetrics` (Skia convention: ascent/top negative, descent/bottom positive). -/
structure M where
  top : Rat
  ascent : Rat
  descent : Rat
  bottom : Rat
  leading : Rat

/-- Well-formed metrics as produced by a font: `top ≤ ascent ≤ 0 ≤ descent ≤ bottom`. -/
def M.WellFormed (m : M) : Prop := m.top ≤ m.ascent ∧ m.ascent ≤ 0 ∧ 0 ≤ m.descent ∧ m.descent ≤ m.bottom

/-- Line height used for text layout: `descent - ascent + leading`. -/
def M.lineHeight (m : M) : Rat := m.descent - m.ascent + m.leading

theorem line_height_nonneg (m : M) (h : m.WellFormed) (hl : 0 ≤ m.leading) : 0 ≤ m.lineHeight := by
  obtain ⟨_, h2, h3, _⟩ := h; unfold M.lineHeight; grind

/-- The ink extent `bottom - top` bounds the ascent/descent extent. -/
theorem ink_extent_ge_line (m : M) (h : m.WellFormed) : m.descent - m.ascent ≤ m.bottom - m.top := by
  obtain ⟨h1, _, _, h4⟩ := h; grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry := [
    ⟨``line_height_nonneg, .impl, "ShimSkiaSharp/SKFontMetrics", "src/ShimSkiaSharp/SKFontMetrics.cs", "L5-L24", ["text.FontSizeProperty"],
      "Line height from well-formed metrics is non-negative."⟩,
    ⟨``ink_extent_ge_line, .impl, "ShimSkiaSharp/SKFontMetrics", "src/ShimSkiaSharp/SKFontMetrics.cs", "L5-L24", [],
      "Top/Bottom ink extent encloses Ascent/Descent."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKFontMetrics

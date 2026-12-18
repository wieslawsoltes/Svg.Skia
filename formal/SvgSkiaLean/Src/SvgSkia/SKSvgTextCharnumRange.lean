import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.Model.cs — `charnum`/`nchars` range arithmetic for text selection DOM.

  `GetRequestedEndCharnum` saturates at `int.MaxValue` (computed in `long`), `GetBoundedEndCharnum`
  clamps to `NumberOfChars`, and `GetRequestedFocusCharnum` is the last selected index.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgTextCharnumRange

def intMax : Int := 2147483647

def requestedEnd (c n : Int) : Int := if n ≤ 0 then c else if c + n ≥ intMax then intMax else c + n

def boundedEnd (c n total : Int) : Int := if n ≤ 0 then c else if c + n ≥ total then total else c + n

def focus (c n : Int) : Int := if n ≤ 0 then c else requestedEnd c n - 1

/-- No 32-bit overflow: the requested end fits an `int` for in-range inputs. -/
theorem requested_end_fits_int (c n : Int) (hc : c ≤ intMax) : requestedEnd c n ≤ intMax := by
  unfold requestedEnd; split
  · exact hc
  · split <;> omega

theorem requested_end_not_before_start (c n : Int) (hc : c ≤ intMax) : c ≤ requestedEnd c n := by
  unfold requestedEnd; split
  · exact Int.le_refl c
  · split <;> omega

theorem bounded_end_within_text (c n total : Int) (hn : 0 < n) : boundedEnd c n total ≤ total := by
  unfold boundedEnd; split
  · omega
  · split <;> omega

theorem bounded_end_not_before_start (c n total : Int) (hc : c ≤ total) : c ≤ boundedEnd c n total := by
  unfold boundedEnd; split
  · exact Int.le_refl c
  · split <;> omega

theorem focus_before_end (c n : Int) (hn : 0 < n) : focus c n < requestedEnd c n := by
  unfold focus; split <;> omega

theorem empty_selection_focus_is_start (c n : Int) (hn : n ≤ 0) : focus c n = c ∧ requestedEnd c n = c := by
  simp [focus, requestedEnd, hn]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.Model"
  [
    ⟨``requested_end_fits_int, .impl, s, "src/Svg.Skia/SKSvg.Model.cs", "L398-L407", ["text.TextLayout"],
      "The requested selection end saturates instead of overflowing int."⟩,
    ⟨``requested_end_not_before_start, .impl, s, "src/Svg.Skia/SKSvg.Model.cs", "L398-L407", [],
      "The requested selection end is not before charnum."⟩,
    ⟨``bounded_end_within_text, .impl, s, "src/Svg.Skia/SKSvg.Model.cs", "L409-L418", [],
      "The bounded selection end never passes NumberOfChars."⟩,
    ⟨``bounded_end_not_before_start, .impl, s, "src/Svg.Skia/SKSvg.Model.cs", "L409-L418", [],
      "The bounded end is not before an in-range charnum."⟩,
    ⟨``focus_before_end, .impl, s, "src/Svg.Skia/SKSvg.Model.cs", "L420-L423", [],
      "The focus character precedes the requested end."⟩,
    ⟨``empty_selection_focus_is_start, .impl, s, "src/Svg.Skia/SKSvg.Model.cs", "L398-L423", [],
      "Empty selections focus their start."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgTextCharnumRange

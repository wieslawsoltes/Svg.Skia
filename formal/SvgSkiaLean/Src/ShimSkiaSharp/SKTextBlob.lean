import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKTextBlob.cs — positioned text runs.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKTextBlob

/-- A positioned blob is well formed when it has one position per glyph/char. -/
def wellFormed (glyphs points : Nat) : Bool := glyphs == points

/-- Positioned blobs pair the i-th glyph with the i-th point (zip preserves length on equal lengths). -/
theorem zip_length_of_well_formed {α β : Type} (gs : List α) (ps : List β) (h : gs.length = ps.length) :
    (gs.zip ps).length = gs.length := by
  simp [List.length_zip, h]

/-- Mismatched counts silently drop the excess (length = min). -/
theorem zip_length_min {α β : Type} (gs : List α) (ps : List β) :
    (gs.zip ps).length = min gs.length ps.length := List.length_zip

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKTextBlob"
  [
    ⟨``zip_length_of_well_formed, .impl, s, "src/ShimSkiaSharp/SKTextBlob.cs", "L18-L40", ["text.TextElement"],
      "Each glyph is paired with its position."⟩,
    ⟨``zip_length_min, .impl, s, "src/ShimSkiaSharp/SKTextBlob.cs", "L18-L40", [],
      "Excess glyphs/positions are dropped (length = min)."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKTextBlob

import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKColorFilter.cs — color matrix / table / blend / luma filters.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKColorFilter

/-- `ColorMatrixColorFilter`: 4×5 row-major matrix applied to `(r,g,b,a,1)`. -/
def applyRow (m : List Rat) (r g b a : Rat) : Rat :=
  match m with
  | [m0, m1, m2, m3, m4] => m0 * r + m1 * g + m2 * b + m3 * a + m4
  | _ => 0

def identityRows : List (List Rat) := [[1,0,0,0,0],[0,1,0,0,0],[0,0,1,0,0],[0,0,0,1,0]]

theorem identity_matrix_is_identity (r g b a : Rat) :
    identityRows.map (fun row => applyRow row r g b a) = [r, g, b, a] := by
  simp [identityRows, applyRow]; grind

/-- `TableColorFilter`: a 256-entry table indexed by the channel byte; out-of-range indices cannot
    occur because the index is a byte. -/
theorem table_index_in_range (t : List Nat) (h : t.length = 256) (c : Fin 256) : c.val < t.length := by
  rw [h]; exact c.isLt

/-- Luma (`CreateLumaColor`) coefficients sum to 1 (luminanceToAlpha). -/
theorem luma_coefficients_sum : (2126 : Rat) / 10000 + 7152 / 10000 + 722 / 10000 = 1 := by grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKColorFilter"
  [
    ⟨``identity_matrix_is_identity, .impl, s, "src/ShimSkiaSharp/SKColorFilter.cs", "L9-L69", ["filters.feColorMatrixElement", "element.feColorMatrix"],
      "Identity 4x5 color matrix leaves colors unchanged."⟩,
    ⟨``table_index_in_range, .impl, s, "src/ShimSkiaSharp/SKColorFilter.cs", "L9-L69", ["filters.feComponentTransferElement"],
      "Byte-indexed 256-entry tables are always in range."⟩,
    ⟨``luma_coefficients_sum, .impl, s, "src/ShimSkiaSharp/SKColorFilter.cs", "L9-L69", ["masking.Masking"],
      "Luma coefficients (Rec.709) sum to 1."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKColorFilter

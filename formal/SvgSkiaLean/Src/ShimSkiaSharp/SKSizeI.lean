import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKSizeI.cs
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKSizeI

/-- `SKSizeI` value struct. -/
structure V where
  width : Int
  height : Int
  deriving DecidableEq, Repr

/-- `SKSizeI.Empty = default`. -/
def V.empty : V := ⟨0, 0⟩

/-- `IsEmpty` compares every component with `default`. -/
def V.isEmpty (v : V) : Bool := v.width == 0 && v.height == 0

theorem is_empty_iff (v : V) : v.isEmpty = true ↔ v.width = 0 ∧ v.height = 0 := by
  cases v; simp [V.isEmpty]

theorem empty_is_empty : V.empty.isEmpty = true := by decide

/-- `IsEmpty` is exactly equality with `Empty` (no NaN in integer/exact model). -/
theorem is_empty_iff_eq_empty (v : V) : v.isEmpty = true ↔ v = V.empty := by
  cases v; simp [V.isEmpty, V.empty]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry := [
    ⟨``is_empty_iff, .impl, "ShimSkiaSharp/SKSizeI", "src/ShimSkiaSharp/SKSizeI.cs", "L1-L30", ["types.BasicDataTypes"],
      "SKSizeI.IsEmpty holds iff every component is zero."⟩,
    ⟨``empty_is_empty, .impl, "ShimSkiaSharp/SKSizeI", "src/ShimSkiaSharp/SKSizeI.cs", "L1-L30", [],
      "SKSizeI.Empty is empty."⟩,
    ⟨``is_empty_iff_eq_empty, .impl, "ShimSkiaSharp/SKSizeI", "src/ShimSkiaSharp/SKSizeI.cs", "L1-L30", [],
      "SKSizeI.IsEmpty coincides with equality to Empty."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKSizeI

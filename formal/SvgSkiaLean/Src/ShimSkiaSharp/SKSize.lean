import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKSize.cs
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKSize

/-- `SKSize` value struct. -/
structure V where
  width : Rat
  height : Rat
  deriving DecidableEq, Repr

/-- `SKSize.Empty = default`. -/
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
    ⟨``is_empty_iff, .impl, "ShimSkiaSharp/SKSize", "src/ShimSkiaSharp/SKSize.cs", "L1-L30", ["types.BasicDataTypes"],
      "SKSize.IsEmpty holds iff every component is zero."⟩,
    ⟨``empty_is_empty, .impl, "ShimSkiaSharp/SKSize", "src/ShimSkiaSharp/SKSize.cs", "L1-L30", [],
      "SKSize.Empty is empty."⟩,
    ⟨``is_empty_iff_eq_empty, .impl, "ShimSkiaSharp/SKSize", "src/ShimSkiaSharp/SKSize.cs", "L1-L30", [],
      "SKSize.IsEmpty coincides with equality to Empty."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKSize

import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKPoint.cs
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKPoint

/-- `SKPoint` value struct. -/
structure V where
  x : Rat
  y : Rat
  deriving DecidableEq, Repr

/-- `SKPoint.Empty = default`. -/
def V.empty : V := ⟨0, 0⟩

/-- `IsEmpty` compares every component with `default`. -/
def V.isEmpty (v : V) : Bool := v.x == 0 && v.y == 0

theorem is_empty_iff (v : V) : v.isEmpty = true ↔ v.x = 0 ∧ v.y = 0 := by
  cases v; simp [V.isEmpty]

theorem empty_is_empty : V.empty.isEmpty = true := by decide

/-- `IsEmpty` is exactly equality with `Empty` (no NaN in integer/exact model). -/
theorem is_empty_iff_eq_empty (v : V) : v.isEmpty = true ↔ v = V.empty := by
  cases v; simp [V.isEmpty, V.empty]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry := [
    ⟨``is_empty_iff, .impl, "ShimSkiaSharp/SKPoint", "src/ShimSkiaSharp/SKPoint.cs", "L1-L30", ["types.BasicDataTypes"],
      "SKPoint.IsEmpty holds iff every component is zero."⟩,
    ⟨``empty_is_empty, .impl, "ShimSkiaSharp/SKPoint", "src/ShimSkiaSharp/SKPoint.cs", "L1-L30", [],
      "SKPoint.Empty is empty."⟩,
    ⟨``is_empty_iff_eq_empty, .impl, "ShimSkiaSharp/SKPoint", "src/ShimSkiaSharp/SKPoint.cs", "L1-L30", [],
      "SKPoint.IsEmpty coincides with equality to Empty."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKPoint

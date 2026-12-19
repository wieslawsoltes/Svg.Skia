import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKPoint3.cs
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKPoint3

/-- `SKPoint3` value struct. -/
structure V where
  x : Rat
  y : Rat
  z : Rat
  deriving DecidableEq, Repr

/-- `SKPoint3.Empty = default`. -/
def V.empty : V := ⟨0, 0, 0⟩

/-- `IsEmpty` compares every component with `default`. -/
def V.isEmpty (v : V) : Bool := v.x == 0 && v.y == 0 && v.z == 0

theorem is_empty_iff (v : V) : v.isEmpty = true ↔ v.x = 0 ∧ v.y = 0 ∧ v.z = 0 := by
  cases v; simp [V.isEmpty, and_assoc]

theorem empty_is_empty : V.empty.isEmpty = true := by decide

/-- `IsEmpty` is exactly equality with `Empty` (no NaN in integer/exact model). -/
theorem is_empty_iff_eq_empty (v : V) : v.isEmpty = true ↔ v = V.empty := by
  cases v; simp [V.isEmpty, V.empty, and_assoc]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry := [
    ⟨``is_empty_iff, .impl, "ShimSkiaSharp/SKPoint3", "src/ShimSkiaSharp/SKPoint3.cs", "L1-L30", ["types.BasicDataTypes"],
      "SKPoint3.IsEmpty holds iff every component is zero."⟩,
    ⟨``empty_is_empty, .impl, "ShimSkiaSharp/SKPoint3", "src/ShimSkiaSharp/SKPoint3.cs", "L1-L30", [],
      "SKPoint3.Empty is empty."⟩,
    ⟨``is_empty_iff_eq_empty, .impl, "ShimSkiaSharp/SKPoint3", "src/ShimSkiaSharp/SKPoint3.cs", "L1-L30", [],
      "SKPoint3.IsEmpty coincides with equality to Empty."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKPoint3

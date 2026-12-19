import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/IsExternalInit.cs — `init` accessor polyfill (records).
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.IsExternalInit

/-- `init`-only properties: a record value is fixed after construction; `with` produces a copy. -/
structure R where
  a : Int
  b : Int
  deriving DecidableEq

def withA (r : R) (v : Int) : R := { r with a := v }

theorem with_copy_preserves_original (r : R) (v : Int) : (withA r v).b = r.b ∧ (withA r v).a = v := ⟨rfl, rfl⟩

theorem with_same_value_is_identity (r : R) : withA r r.a = r := by cases r; rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/IsExternalInit"
  [
    ⟨``with_copy_preserves_original, .impl, s, "src/ShimSkiaSharp/IsExternalInit.cs", "L1-L6", [],
      "Non-destructive `with` on init-only records."⟩,
    ⟨``with_same_value_is_identity, .impl, s, "src/ShimSkiaSharp/IsExternalInit.cs", "L1-L6", [],
      "`with` using the same value yields an equal record."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.IsExternalInit

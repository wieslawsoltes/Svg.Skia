import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/System/Runtime/CompilerServices/IsExternalInit.cs — `init` polyfill
-/

namespace SvgSkiaLean.Src.SvgModel.System.Runtime.CompilerServices.IsExternalInit

/-- Records with `init` accessors: non-destructive update leaves the original value intact. -/
structure R where
  a : Nat
  b : Nat

theorem with_is_non_destructive (r : R) (v : Nat) : ({ r with a := v }).b = r.b := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``with_is_non_destructive, .impl, "Svg.Model/IsExternalInit",
      "src/Svg.Model/System/Runtime/CompilerServices/IsExternalInit.cs", "L1-L6", [],
      "init-only records support non-destructive `with` updates."⟩ ]

end SvgSkiaLean.Src.SvgModel.System.Runtime.CompilerServices.IsExternalInit

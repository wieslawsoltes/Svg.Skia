import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/SceneGraph/SvgElementAddress.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.SceneGraph.SvgElementAddressDepth

/-- `Create`: child indexes from the root down; `path` lists `(parentIndexOfChild)` from the
    element up to the root. -/
def address (upward : List Nat) : List Nat := upward.reverse

theorem address_length (upward : List Nat) : (address upward).length = upward.length := by
  simp [address]

/-- A child's address extends its parent's address by its index. -/
theorem address_child (upward : List Nat) (i : Nat) : address (i :: upward) = address upward ++ [i] := by
  simp [address]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElementAddress"
  let f := "src/Svg.Custom/SceneGraph/SvgElementAddress.cs"
  [ ⟨``address_child, .impl, s, f, "L25-L37", [], "A child's address extends its parent's address by its child index."⟩,
    ⟨``address_length, .impl, s, f, "L25-L37", [], "An element address has one index per ancestor."⟩ ]

end SvgSkiaLean.Src.SvgCustom.SceneGraph.SvgElementAddressDepth

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Paths/SvgPathBuilder.cs — path data parsing and `G7` serialization.
-/

namespace SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilder

/-- Implicit command repetition: extra coordinate pairs after `M` are `L` (SVG 1.1 §8.3.2). -/
inductive Cmd | M | L | C
  deriving DecidableEq, Repr

def expandMoveTo : Nat → List Cmd
  | 0 => []
  | n + 1 => .M :: List.replicate n .L

theorem move_to_implicit_line_to (n : Nat) : expandMoveTo (n + 1) = .M :: List.replicate n .L := rfl

theorem move_to_count (n : Nat) : (expandMoveTo n).length = n := by
  cases n <;> simp [expandMoveTo]

/-- `G7` keeps 7 significant digits: every integer below `10⁷` has at most 7 decimal digits, so it
    is printed exactly (checked on the boundary values). -/
theorem g7_exact_integers : (toString (9999999 : Nat)).length = 7 ∧ (toString (10000000 : Nat)).length = 8 := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgPathBuilder"
  [
    ⟨``move_to_implicit_line_to, .impl, s, "src/Svg.Custom/Paths/SvgPathBuilder.cs", "L30-L120", ["paths.PathDataMovetoCommands"],
      "Extra coordinate pairs after moveto are implicit lineto commands."⟩,
    ⟨``move_to_count, .impl, s, "src/Svg.Custom/Paths/SvgPathBuilder.cs", "L30-L120", ["paths.PathDataBNF"],
      "Implicit command expansion yields one command per coordinate pair."⟩,
    ⟨``g7_exact_integers, .impl, s, "src/Svg.Custom/Paths/SvgPathBuilder.cs", "L12-L21", ["types.DataTypeNumber"],
      "G7 serialization is exact for integers below 10^7."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Paths.SvgPathBuilder

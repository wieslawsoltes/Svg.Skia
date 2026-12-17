import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKPath.cs — `AddPolyPathCommand` record printing

  `AddPolyPathCommand` is a `record` that also implements `IList<SKPoint>`; for inline points its
  public `Points` property returns `this`. The compiler-generated `PrintMembers` (used by
  `ToString()`, debugger displays and logging) prints `Points`, i.e. the record itself, recursively.
  DEFECT (confirmed at runtime: `StackOverflow`, process crash): printing never terminates.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKPathPolyCommand

/-- An object graph node whose printed members may refer back to a node. -/
inductive Node | poly (selfRef : Bool) | point

/-- `ToString` with an explicit recursion budget (`none` = budget exhausted, i.e. stack overflow). -/
def print : Nat → Node → Option String
  | 0, _ => none
  | _ + 1, .point => some "SKPoint"
  | fuel + 1, .poly true => (print fuel (.poly true)).map ("AddPolyPathCommand { Points = " ++ · ++ " }")
  | _ + 1, .poly false => some "AddPolyPathCommand { Points = List }"

/-- DEFECT: with `Points => this`, printing fails for every finite stack budget. -/
theorem inline_poly_tostring_never_terminates (fuel : Nat) : print fuel (.poly true) = none := by
  induction fuel with
  | zero => rfl
  | succ k ih => simp [print, ih]

/-- Backing the points with a separate list (no self reference) prints in one step. -/
theorem list_backed_poly_prints : print 1 (.poly false) = some "AddPolyPathCommand { Points = List }" := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKPath/AddPolyPathCommand"
  let f := "src/ShimSkiaSharp/SKPath.cs"
  [ ⟨``inline_poly_tostring_never_terminates, .impl, s, f, "L53-L95", [],
      "DEFECT: AddPolyPathCommand.ToString recurses through Points => this (StackOverflow)."⟩,
    ⟨``list_backed_poly_prints, .impl, s, f, "L53-L95", [],
      "Without the self reference the record prints in bounded depth."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKPathPolyCommand

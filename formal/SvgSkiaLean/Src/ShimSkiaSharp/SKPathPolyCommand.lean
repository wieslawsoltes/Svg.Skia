import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKPath.cs — `AddPolyPathCommand` record printing

  `AddPolyPathCommand` is a `record` that also implements `IList<SKPoint>`; for inline points its
  public `Points` property returns `this`. The compiler-generated `PrintMembers` (used by
  `ToString()`, debugger displays and logging) prints `Points`, i.e. the record itself, recursively.
  Before #591 this recursed without end (`StackOverflow`). The fixed `PrintMembers` prints the
  points by value (each `SKPoint` is a leaf), so printing finishes in two levels for every command.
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

/-- Witness (before #591): with `Points => this`, printing failed for every finite stack budget. -/
theorem inline_poly_tostring_never_terminates (fuel : Nat) : print fuel (.poly true) = none := by
  induction fuel with
  | zero => rfl
  | succ k ih => simp [print, ih]

/-- Backing the points with a separate list (no self reference) prints in one step. -/
theorem list_backed_poly_prints : print 1 (.poly false) = some "AddPolyPathCommand { Points = List }" := rfl

/-- Fixed `PrintMembers` (#591): the points are printed by value, never through `Points`. -/
def printFixed : Nat → List Node → Option String
  | 0, _ => none
  | _ + 1, [] => some "AddPolyPathCommand { Points = [] }"
  | fuel + 1, pts => (pts.mapM (print fuel)).map fun xs => "AddPolyPathCommand { Points = [" ++ ", ".intercalate xs ++ "] }"

theorem map_m_print_points (n : Nat) :
    (List.replicate n Node.point).mapM (print 1) = some (List.replicate n "SKPoint") := by
  induction n with
  | zero => rfl
  | succ j ih =>
    rw [List.replicate_succ, List.mapM_cons, ih, List.replicate_succ]
    rfl

/-- Every inline poly command prints with a stack budget of two, whatever its point count. -/
theorem fixed_print_terminates (n : Nat) : (printFixed 2 (List.replicate n .point)).isSome = true := by
  cases n with
  | zero => rfl
  | succ k =>
    rw [List.replicate_succ]
    show (Option.map _ ((Node.point :: List.replicate k Node.point).mapM (print 1))).isSome = true
    rw [← List.replicate_succ, map_m_print_points]
    rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKPath/AddPolyPathCommand"
  let f := "src/ShimSkiaSharp/SKPath.cs"
  [ ⟨``inline_poly_tostring_never_terminates, .impl, s, f, "L53-L122", [],
      "Witness: before #591 ToString recursed through Points => this (StackOverflow)."⟩,
    ⟨``fixed_print_terminates, .impl, s, f, "L93-L114", [],
      "Fixed (#591): PrintMembers prints the points by value and always terminates."⟩,
    ⟨``list_backed_poly_prints, .impl, s, f, "L53-L122", [],
      "Without the self reference the record prints in bounded depth."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKPathPolyCommand

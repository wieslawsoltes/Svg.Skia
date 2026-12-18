import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §8.2 The `path` element: animating `d`

  Path data animation interpolates each parameter of each command; this is only defined when
  every animation value has the same list of path data commands. Otherwise the animation
  specification is in error.
-/

namespace SvgSkiaLean.Spec.Paths.PathElement

/-- Path data: commands with their numeric parameters. -/
abbrev PathData := List (Char × List Rat)

def commands (d : PathData) : List (Char × Nat) := d.map fun c => (c.1, c.2.length)

inductive Outcome | ok | inError
  deriving DecidableEq, Repr

def checkPathAnimation : List PathData → Outcome
  | [] => .ok
  | v :: rest => if rest.all (commands · == commands v) then .ok else .inError

theorem path_animation_same_commands (v : PathData) (rest : List PathData) :
    (checkPathAnimation (v :: rest) = .ok ↔ ∀ w ∈ rest, commands w = commands v) ∧
    ((∃ w ∈ rest, commands w ≠ commands v) → checkPathAnimation (v :: rest) = .inError) := by
  have key : checkPathAnimation (v :: rest) = .ok ↔ ∀ w ∈ rest, commands w = commands v := by
    unfold checkPathAnimation
    split <;> simp_all
  refine ⟨key, fun ⟨w, hw, hne⟩ => ?_⟩
  cases h : checkPathAnimation (v :: rest)
  · exact absurd (key.mp h w hw) hne
  · rfl

/-- Linear interpolation of two structurally identical path data lists. -/
def interpolate (t : Rat) (a b : PathData) : PathData :=
  List.zipWith (fun x y => (x.1, List.zipWith (fun p q => p + t * (q - p)) x.2 y.2)) a b

theorem interpolation_endpoint (a : PathData) : interpolate 0 a a = a := by
  induction a with
  | nil => rfl
  | cons x xs ih =>
    simp only [interpolate, List.zipWith_cons_cons] at ih ⊢
    rw [ih]
    congr 1
    have : ∀ l : List Rat, List.zipWith (fun p q => p + 0 * (q - p)) l l = l := by
      intro l; induction l with
      | nil => rfl
      | cons y ys ihl => simp only [List.zipWith_cons_cons, ihl]; congr 1; grind
    rw [this]

theorem mismatch_example :
    checkPathAnimation [[('M', [0, 0]), ('L', [1, 1])], [('M', [0, 0]), ('C', [1, 1, 2, 2, 3, 3])]] =
      .inError ∧
    checkPathAnimation [[('M', [0, 0]), ('L', [1, 1])], [('M', [5, 5]), ('L', [9, 9])]] = .ok := by
  decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:paths.html#PathElement"
  [ ⟨``path_animation_same_commands, .spec, "Spec/Paths", a, "-", ["paths.PathElement#1", "attribute.d"],
      "A d animation is valid iff all values share the command list; otherwise it is in error."⟩,
    ⟨``interpolation_endpoint, .spec, "Spec/Paths", a, "-", ["paths.PathElement#1"],
      "Interpolation of matching path data starts at the first value."⟩,
    ⟨``mismatch_example, .spec, "Spec/Paths", a, "-", ["paths.PathElement#1"],
      "Animating between differing command lists is an error."⟩ ]

end SvgSkiaLean.Spec.Paths.PathElement

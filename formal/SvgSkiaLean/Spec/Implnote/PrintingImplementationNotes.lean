import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §F.8 Printing implementation notes: static-only devices

  On a static-only device the user agent ignores animation and scripting elements and renders
  the remaining graphics normally (Svg.Skia: `SvgProcessingMode.Static`).
-/

namespace SvgSkiaLean.Spec.Implnote.PrintingImplementationNotes

inductive Kind | graphics | animation | script
  deriving DecidableEq, Repr

def staticRender (els : List (Kind × Nat)) : List (Kind × Nat) := els.filter (·.1 == .graphics)

theorem static_ignores_animation_and_script (a b : List (Kind × Nat)) (k : Kind) (n : Nat)
    (hk : k ≠ .graphics) :
    staticRender (a ++ (k, n) :: b) = staticRender (a ++ b) ∧
    staticRender [(.graphics, n)] = [(.graphics, n)] := by
  refine ⟨?_, rfl⟩
  simp [staticRender, List.filter_append, hk]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``static_ignores_animation_and_script, .spec, "Spec/Implnote",
      "spec:implnote.html#PrintingImplementationNotes", "-",
      ["implnote.PrintingImplementationNotes#4"],
      "Static devices ignore animation and script elements and render the rest unchanged."⟩ ]

end SvgSkiaLean.Spec.Implnote.PrintingImplementationNotes

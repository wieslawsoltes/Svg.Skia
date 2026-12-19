import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §19.2.15 `animateColor`: clamp as late as possible

  Colour arithmetic (additive, `by`, accumulation) may leave the `[0, 255]` gamut; user agents
  should clamp only at the end. Late clamping keeps intermediate sums exact, so it is
  order-independent and preserves cancellation, unlike clamping after every step.
-/

namespace SvgSkiaLean.Spec.Animate.AnimateColorElement

def clamp (x : Int) : Int := max 0 (min 255 x)

/-- Late clamping: combine unclamped contributions, then clamp once. -/
def lateCombine (cs : List Int) : Int := clamp cs.sum

/-- Early clamping: clamp after every contribution. -/
def earlyCombine (cs : List Int) : Int := cs.foldl (fun acc c => clamp (acc + c)) 0

theorem late_clamp_properties (a b : Int) (l1 l2 : List Int) :
    (0 ≤ lateCombine l1 ∧ lateCombine l1 ≤ 255) ∧
    lateCombine (l1 ++ l2) = lateCombine (l2 ++ l1) ∧
    lateCombine [a, b, -b] = clamp a := by
  refine ⟨⟨?_, ?_⟩, ?_, ?_⟩
  · simp only [lateCombine, clamp]; omega
  · simp only [lateCombine, clamp]; omega
  · simp [lateCombine, List.sum_append, Int.add_comm]
  · simp [lateCombine, Int.add_right_neg]

theorem early_clamp_loses_information :
    earlyCombine [200, 100, -100] = 155 ∧ lateCombine [200, 100, -100] = 200 ∧
    earlyCombine [100, -150, 100] ≠ earlyCombine [100, 100, -150] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:animate.html#AnimateColorElement"
  [ ⟨``late_clamp_properties, .spec, "Spec/Animate", a, "-",
      ["animate.AnimateColorElement#1", "element.animateColor"],
      "Clamping once at the end stays in gamut, is order-independent and keeps cancellation."⟩,
    ⟨``early_clamp_loses_information, .spec, "Spec/Animate", a, "-",
      ["animate.AnimateColorElement#1"],
      "Clamping after every step loses information, hence clamp as late as possible."⟩ ]

end SvgSkiaLean.Spec.Animate.AnimateColorElement

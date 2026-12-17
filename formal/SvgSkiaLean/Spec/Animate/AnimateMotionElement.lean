import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §19.2.12 `animateMotion`: `keyPoints`

  `keyPoints` gives, for each `keyTimes` entry, the fraction of the path length reached at that
  time (linear in between); it must have exactly as many values as `keyTimes`, each in
  `[0, 1]`. `values` must be a list of `x, y` pairs.
-/

namespace SvgSkiaLean.Spec.Animate.AnimateMotionElement

/-- Piecewise-linear map from time fraction to path fraction. -/
def pathFraction : List (Rat × Rat) → Rat → Rat
  | [], _ => 0
  | [(_, p)], _ => p
  | (t0, p0) :: (t1, p1) :: rest, t =>
    if t ≤ t1 then p0 + (p1 - p0) * ((t - t0) / (t1 - t0)) else pathFraction ((t1, p1) :: rest) t

def keyPointsValid (keyTimes keyPoints : List Rat) : Bool :=
  keyPoints.length == keyTimes.length && keyPoints.all (fun p => decide (0 ≤ p ∧ p ≤ 1))

def pairsValid (coords : List Rat) : Bool := coords.length % 2 == 0

theorem key_points_rules :
    pathFraction [(0, 0), (1 / 2, 3 / 4), (1, 1)] (1 / 2) = 3 / 4 ∧
    pathFraction [(0, 0), (1 / 2, 3 / 4), (1, 1)] (1 / 4) = 3 / 8 ∧
    pathFraction [(0, 0), (1 / 2, 3 / 4), (1, 1)] 1 = 1 ∧
    keyPointsValid [0, 1] [0, 1] = true ∧ keyPointsValid [0, 1 / 2, 1] [0, 1] = false ∧
    keyPointsValid [0, 1] [0, 3 / 2] = false ∧ pairsValid [1, 2, 3] = false := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``key_points_rules, .spec, "Spec/Animate", "spec:animate.html#AnimateMotionElement", "-",
      ["animate.AnimateMotionElement#1", "animate.AnimateMotionElement#2",
       "animate.AnimateMotionElement#3", "animate.AnimateMotionElement#4", "attribute.keyPoints"],
      "keyPoints give the path fraction at each keyTime; counts must match, values in [0,1]."⟩ ]

end SvgSkiaLean.Spec.Animate.AnimateMotionElement

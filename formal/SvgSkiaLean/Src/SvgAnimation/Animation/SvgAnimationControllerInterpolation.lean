import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.cs, SvgAnimationSpline.cs — keySplines solver, discrete keyPoints, transform interpolation.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerInterpolation

open SvgSkiaLean.Core.Models.Rat

/-- `EvaluateCubicBezierComponent(c1, c2, t)` with endpoints 0 and 1. -/
def bez (c1 c2 t : Rat) : Rat := 3 * (1 - t) * (1 - t) * t * c1 + 3 * (1 - t) * t * t * c2 + t * t * t

theorem spline_endpoints (c1 c2 : Rat) : bez c1 c2 0 = 0 ∧ bez c1 c2 1 = 1 := by
  simp only [bez]; constructor <;> grind

/-- Bisection fallback: after `k` halvings the bracket width is `2⁻ᵏ`; the C# uses 12 iterations,
    so `t` is located within `1/4096`. -/
def width : Nat → Rat
  | 0 => 1
  | k + 1 => width k / 2

theorem bisection_width (k : Nat) : width k * ((2 ^ k : Nat) : Rat) = 1 := by
  induction k with
  | zero => simp [width]
  | succ k ih =>
      simp only [width, Nat.pow_succ]; push_cast
      have e : width k / 2 * ((2 ^ k : Nat) * 2) = width k * (2 ^ k : Nat) := by
        rw [Rat.div_def]; have := Rat.mul_inv_cancel (2 : Rat) (by decide); grind
      push_cast at e ih; rw [e, ih]

theorem twelve_iterations_precision : width 12 = 1 / 4096 := by
  have h := bisection_width 12
  have e : ((2 ^ 12 : Nat) : Rat) = 4096 := by norm_cast
  rw [e] at h; grind

/-- `Lerp(from, to, p)` hits both endpoints. -/
def lerp (a b p : Rat) : Rat := a + (b - a) * p

theorem lerp_endpoints (a b : Rat) : lerp a b 0 = a ∧ lerp a b 1 = b := by
  simp only [lerp]; constructor <;> grind

/-- `GetDefaultTransformValue` for `scale`: a single value `sx` is reused as `sy` (uniform scale). -/
def scaleDefault (src : List Rat) (i : Nat) : Rat := if src.length = 1 ∧ i = 1 then src[0]?.getD 1 else 1

theorem scale_single_value_uniform (sx : Rat) : scaleDefault [sx] 1 = sx := by simp [scaleDefault]

/-- `ParseMotionDiscreteProgress` without keyTimes: index `⌊p·n⌋` clamped to `n-1`. -/
def discreteIndex (n : Nat) (p : Rat) : Nat :=
  let i := (p * n).floor.toNat
  if i ≥ n then n - 1 else i

theorem discrete_index_in_range (n : Nat) (h : 0 < n) (p : Rat) : discreteIndex n p < n := by
  unfold discreteIndex; dsimp only; split <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationControllerInterpolation"
  [
    ⟨``spline_endpoints, .impl, s, "src/Svg.Animation/Animation/SvgAnimationSpline.cs", "L5-L20", ["animate.ValueAttributes", "attribute.keySplines"],
      "keySplines Bezier component maps 0->0 and 1->1."⟩,
    ⟨``bisection_width, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part07.cs", "L226-L277", ["animate.ValueAttributes", "attribute.calcMode"],
      "Bisection bracket halves each iteration."⟩,
    ⟨``twelve_iterations_precision, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part07.cs", "L252-L274", ["animate.ValueAttributes"],
      "12 bisection iterations locate t within 1/4096."⟩,
    ⟨``lerp_endpoints, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part05.cs", "L594-L607", ["animate.AnimateTransformElement", "element.animateTransform"],
      "Transform interpolation reaches both endpoints."⟩,
    ⟨``scale_single_value_uniform, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part06.cs", "L24-L47", ["coords.TransformAttribute"],
      "scale(sx) interpolates as uniform scale."⟩,
    ⟨``discrete_index_in_range, .impl, s, "src/Svg.Animation/Animation/SvgAnimationController.Part05.cs", "L536-L564", ["animate.AnimateMotionElement", "attribute.keyPoints"],
      "Discrete keyPoints index is always in range."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerInterpolation

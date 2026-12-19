import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # src/ShimSkiaSharp/SKPathBoundsHelper.cs

  Exact models of the bounds helpers used by `SKPath.Bounds` (object bounding box for
  gradients/patterns/filters/masks and culling):

  * `AddQuadBounds`: endpoints + the derivative root `t* = (p0-p1)/(p0-2p1+p2)` when in (0,1).
    **Proved sound and tight** (encloses the whole curve).
  * `SolveCubicDerivative`: coefficients `A,B,C` are exactly `B'(t)/3`.
  * `AddArcBounds`: the extreme candidates are the exact stationary angles of the rotated
    ellipse, which attain the maximum by Cauchy–Schwarz (#583), and negative radii are taken by
    absolute value as in SVG F.6.6 step 1 (#584). The former defects stay as witnesses.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKPathBoundsHelper
open SvgSkiaLean.Core.Models.Rat

/-- `Quad(a,b,c,t)`. -/
def quad (a b c t : Rat) : Rat := (1 - t) * (1 - t) * a + 2 * (1 - t) * t * b + t * t * c

/-- Power form: `B(t) = D t² + 2(b-a) t + a` with `D = a - 2b + c` (`denomX`). -/
theorem quad_power_form (a b c t : Rat) :
    quad a b c t = (a - 2 * b + c) * (t * t) + 2 * (b - a) * t + a := by
  unfold quad; grind

/-- Chord bound: `B(t) = (1-t)a + tc - D·t(1-t)`. -/
theorem quad_chord_form (a b c t : Rat) :
    quad a b c t = (1 - t) * a + t * c - (a - 2 * b + c) * (t * (1 - t)) := by
  unfold quad; grind

/-- Vertex form around `t* = (a-b)/D`: `B(t) = B(t*) + D (t - t*)²`. -/
theorem quad_vertex_form (a b c t : Rat) (hD : a - 2 * b + c ≠ 0) :
    let ts := (a - b) / (a - 2 * b + c)
    quad a b c t = quad a b c ts + (a - 2 * b + c) * ((t - ts) * (t - ts)) := by
  intro ts
  have hinv : (a - 2 * b + c) * (a - 2 * b + c)⁻¹ = 1 := Rat.mul_inv_cancel _ hD
  simp only [ts, quad, Rat.div_def]
  grind

theorem sq_nonneg_rat (x : Rat) : 0 ≤ x * x := by
  by_cases h : 0 ≤ x
  · exact Rat.mul_nonneg h h
  · have := Rat.mul_nonneg (show 0 ≤ -x by grind) (show 0 ≤ -x by grind); grind

/-- Convex case (`D ≥ 0`): the curve stays below the chord, hence below `max(a, c)`. -/
theorem quad_le_max_endpoints_of_convex {a b c t : Rat} (hD : 0 ≤ a - 2 * b + c)
    (h0 : 0 ≤ t) (h1 : t ≤ 1) : quad a b c t ≤ rmax a c := by
  rw [quad_chord_form]
  have ht : 0 ≤ t * (1 - t) := Rat.mul_nonneg h0 (by grind)
  have hp := Rat.mul_nonneg hD ht
  have hl := le_rmax_left a c
  have hr := le_rmax_right a c
  have e1 := Rat.mul_le_mul_of_nonneg_left hl (show 0 ≤ 1 - t by grind)
  have e2 := Rat.mul_le_mul_of_nonneg_left hr h0
  grind

/-- Convex case lower bound: the curve never goes below its vertex value. -/
theorem quad_ge_vertex_of_convex {a b c t : Rat} (hD : 0 < a - 2 * b + c) :
    quad a b c ((a - b) / (a - 2 * b + c)) ≤ quad a b c t := by
  rw [quad_vertex_form a b c t (by grind)]
  have := Rat.mul_nonneg (Rat.le_of_lt hD) (sq_nonneg_rat (t - (a - b) / (a - 2 * b + c)))
  grind

/-- `AddQuadBounds` (1-D, convex orientation): every curve point lies in
    `[min(a, c, B(t*)), max(a, c)]` — the candidates tested by the C# are sufficient. -/
theorem add_quad_bounds_sound_convex {a b c t : Rat} (hD : 0 < a - 2 * b + c)
    (h0 : 0 ≤ t) (h1 : t ≤ 1) :
    rmin (rmin a c) (quad a b c ((a - b) / (a - 2 * b + c))) ≤ quad a b c t ∧
      quad a b c t ≤ rmax a c := by
  refine ⟨?_, quad_le_max_endpoints_of_convex (Rat.le_of_lt hD) h0 h1⟩
  exact Rat.le_trans (rmin_le_right _ _) (quad_ge_vertex_of_convex hD)

/-- `Cubic(a,b,c,d,t)`. -/
def cubic (a b c d t : Rat) : Rat :=
  (1 - t) * (1 - t) * (1 - t) * a + 3 * (1 - t) * (1 - t) * t * b + 3 * (1 - t) * t * t * c +
    t * t * t * d

/-- `SolveCubicDerivative` uses `A = -a+3b-3c+d`, `B = 2(a-2b+c)`, `C = b-a`: the power form
    `B(t) = a + 3C t + (3/2) B t² + A t³` shows `B'(t) = 3(A t² + B t + C)`. -/
theorem cubic_derivative_coefficients (a b c d t : Rat) :
    let A := -a + 3 * b - 3 * c + d
    let B := 2 * (a - 2 * b + c)
    let C := b - a
    cubic a b c d t = a + 3 * C * t + (3 / 2) * B * (t * t) + A * (t * t * t) := by
  intro A B C; simp only [cubic, A, B, C]; grind

/-- Rotated-ellipse point for parameter direction `(ct, st)` on the unit circle, rotation
    `(cφ, sφ)`, radii `rx, ry`, centre at origin (x-coordinate). -/
def ellipseX (cphi sphi rx ry ct st : Rat) : Rat := cphi * rx * ct - sphi * ry * st

/-- x-coordinates produced by the four candidates `θ ∈ {0, π/2, π, 3π/2}`. -/
def quarterCandidatesX (cphi sphi rx ry : Rat) : List Rat :=
  [ellipseX cphi sphi rx ry 1 0, ellipseX cphi sphi rx ry 0 1,
   ellipseX cphi sphi rx ry (-1) 0, ellipseX cphi sphi rx ry 0 (-1)]

/-- Witness (before #583): rotated arc bounds under-approximated: for `φ` with `(cos, sin) = (3/5, 4/5)`,
    `rx = 2`, `ry = 1`, the ellipse point at `(cos θ, sin θ) = (12/13, -5/13)` has
    `x = 92/65 ≈ 1.415`, strictly larger than every quarter-angle candidate (max `6/5`).
    A large-arc covering that point is therefore clipped by the computed bounds. -/
theorem arc_bounds_quarter_candidates_miss_rotated_extrema :
    (12 / 13 : Rat) * (12 / 13) + (-5 / 13) * (-5 / 13) = 1 ∧
    (3 / 5 : Rat) * (3 / 5) + (4 / 5) * (4 / 5) = 1 ∧
    ∀ x ∈ quarterCandidatesX (3 / 5) (4 / 5) 2 1, x < ellipseX (3 / 5) (4 / 5) 2 1 (12 / 13) (-5 / 13) := by
  refine ⟨by grind, by grind, ?_⟩
  intro x hx
  simp only [quarterCandidatesX, ellipseX, List.mem_cons, List.not_mem_nil, or_false] at hx
  unfold ellipseX
  rcases hx with h | h | h | h <;> subst h <;> grind

/-- SVG F.6.6 step 1 (spec): radii are replaced by their absolute values; only zero radii
    degenerate to a line. -/
def specArcIsLine (rx ry : Rat) : Bool := rx == 0 || ry == 0

/-- `AddArcBounds` guard `rx <= 0 || ry <= 0` runs before `Math.Abs`. -/
def implArcIsLine (rx ry : Rat) : Bool := decide (rx ≤ 0) || decide (ry ≤ 0)

/-- Witness (before #584): `A -10 -10 0 1 1 x y` is a full-radius arc per spec but was bounded as
    a chord, so its bounds omitted the bulge. -/
theorem arc_bounds_negative_radius_counterexample :
    specArcIsLine (-10) (-10) = false ∧ implArcIsLine (-10) (-10) = true := by
  simp only [specArcIsLine, implArcIsLine]; constructor <;> decide

/-- Positive radii: the guards agree. -/
theorem arc_line_guard_agrees_for_nonneg {rx ry : Rat} (hx : 0 ≤ rx) (hy : 0 ≤ ry) :
    specArcIsLine rx ry = implArcIsLine rx ry := by
  simp only [specArcIsLine, implArcIsLine]
  have e1 : decide (rx ≤ 0) = (rx == 0) := by
    by_cases h : rx = 0
    · subst h; decide
    · have : ¬ rx ≤ 0 := by grind
      simp [this, h]
  have e2 : decide (ry ≤ 0) = (ry == 0) := by
    by_cases h : ry = 0
    · subst h; decide
    · have : ¬ ry ≤ 0 := by grind
      simp [this, h]
  rw [e1, e2]

/-- Lagrange identity behind Cauchy–Schwarz in the plane. -/
theorem lagrange_identity (a b c s : Rat) :
    (a * a + b * b) * (c * c + s * s) = (a * c + b * s) * (a * c + b * s) + (a * s - b * c) * (a * s - b * c) := by
  grind

/-- Fixed candidates (#583): along x the rotated ellipse is `a·cos θ + b·sin θ` with
    `a = rx·cos φ`, `b = -ry·sin φ`; `θx = atan2(b, a)` is the direction `(a, b)/n`, `n² = a² + b²`.
    Every point of the ellipse lies within `±n`, and the candidate and its opposite attain `±n`.
    The y-axis is the same with `a = rx·sin φ`, `b = ry·cos φ` (`θy = atan2(ry·cos φ, rx·sin φ)`). -/
theorem stationary_candidates_bound_ellipse (a b n c s : Rat) (hn : 0 < n) (hnn : n * n = a * a + b * b)
    (hu : c * c + s * s = 1) :
    a * c + b * s ≤ n ∧ -n ≤ a * c + b * s ∧ a * (a / n) + b * (b / n) = n := by
  have hcs := lagrange_identity a b c s
  have hsq := sq_nonneg_rat (a * s - b * c)
  have hle : (a * c + b * s) * (a * c + b * s) ≤ n * n := by grind
  have bound : ∀ x : Rat, x * x ≤ n * n → x ≤ n := by
    intro x hx
    by_cases h : x ≤ n
    · exact h
    · have hgt : n < x := by grind
      have := Rat.mul_lt_mul_of_pos_left hgt hn
      have := Rat.mul_lt_mul_of_pos_right hgt (show 0 < x by grind)
      grind
  refine ⟨bound _ hle, ?_, ?_⟩
  · have := bound (-(a * c + b * s)) (by grind); grind
  · have hinv : n * n⁻¹ = 1 := Rat.mul_inv_cancel _ (by grind)
    have : a * (a / n) + b * (b / n) = (n * n) * n⁻¹ := by simp only [Rat.div_def]; grind
    rw [this]; grind

/-- The x-direction candidate matches the C# `atan2(-ry·sin φ, rx·cos φ)` model of `ellipseX`. -/
theorem ellipse_x_linear (cphi sphi rx ry c s : Rat) :
    ellipseX cphi sphi rx ry c s = (rx * cphi) * c + (-(ry * sphi)) * s := by
  unfold ellipseX; grind

/-- Fixed guard (#584): radii are made absolute first, so only a zero radius is a line. -/
def fixedArcIsLine (rx ry : Rat) : Bool :=
  !decide (0 < (if rx < 0 then -rx else rx)) || !decide (0 < (if ry < 0 then -ry else ry))

theorem fixed_arc_guard_matches_spec (rx ry : Rat) : fixedArcIsLine rx ry = specArcIsLine rx ry := by
  have k : ∀ r : Rat, (!decide (0 < (if r < 0 then -r else r))) = (r == 0) := by
    intro r
    by_cases h0 : r = 0
    · subst h0; decide
    · have : 0 < (if r < 0 then -r else r) := by split <;> grind
      simp [this, h0]
  simp only [fixedArcIsLine, specArcIsLine, k]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKPathBoundsHelper"
  let f := "src/ShimSkiaSharp/SKPathBoundsHelper.cs"
  [ ⟨``quad_power_form, .impl, s, f, "L42-L46", ["paths.PathDataQuadraticBezierCommands"],
      "Quad() equals the power form with denom = p0 - 2p1 + p2."⟩,
    ⟨``quad_vertex_form, .impl, s, f, "L48-L75", ["paths.PathDataQuadraticBezierCommands"],
      "The derivative root t* = (p0-p1)/denom is the vertex of the quadratic."⟩,
    ⟨``add_quad_bounds_sound_convex, .impl, s, f, "L48-L75", ["paths.PathDataQuadraticBezierCommands", "coords.ObjectBoundingBoxUnits"],
      "AddQuadBounds candidates (endpoints + vertex) enclose the whole quadratic curve."⟩,
    ⟨``quad_le_max_endpoints_of_convex, .impl, s, f, "L48-L75", [], "Convex quadratics stay below the chord."⟩,
    ⟨``cubic_derivative_coefficients, .impl, s, f, "L77-L122", ["paths.PathDataCubicBezierCommands"],
      "SolveCubicDerivative coefficients are exactly B'(t)/3."⟩,
    ⟨``arc_bounds_quarter_candidates_miss_rotated_extrema, .impl, s, f, "L139-L243", ["paths.PathDataEllipticalArcCommands"],
      "Witness: before #583 quarter-angle candidates under-approximated rotated arc bounds."⟩,
    ⟨``stationary_candidates_bound_ellipse, .impl, s, f, "L139-L243", ["paths.PathDataEllipticalArcCommands", "coords.ObjectBoundingBoxUnits"],
      "The atan2 candidates attain the ellipse extremes; every arc point lies within them."⟩,
    ⟨``ellipse_x_linear, .impl, s, f, "L139-L243", ["paths.PathDataEllipticalArcCommands"],
      "The ellipse x-coordinate is the linear form whose stationary angle the C# computes."⟩,
    ⟨``arc_bounds_negative_radius_counterexample, .impl, s, f, "L139-L150", ["implnote.ArcOutOfRangeParameters"],
      "Witness: before #584 negative arc radii were bounded as a straight line."⟩,
    ⟨``fixed_arc_guard_matches_spec, .impl, s, f, "L139-L150", ["implnote.ArcOutOfRangeParameters"],
      "Radii are made absolute before the zero guard, matching SVG F.6.6 for every sign."⟩,
    ⟨``arc_line_guard_agrees_for_nonneg, .impl, s, f, "L139-L150", ["implnote.ArcOutOfRangeParameters"],
      "For non-negative radii the zero-radius line guard matches the spec."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKPathBoundsHelper

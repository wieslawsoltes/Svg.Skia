import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part35.cs — path length estimation and arcs

  `EstimatePathLength` (segments before the first move are ignored), the polyline curve length
  approximations `ApproximateQuadraticLength` / `ApproximateCubicLength`, `ApproximateArcLength`
  (chord fallback), `TryAppendArcSamples`, `AppendArcSamples` and `TryGetArcParameters` (radius
  validation, center sign choice and sweep normalisation).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPathLengths

/-- `EstimatePathLength`: commands reduced to moves and measured segments. -/
inductive Cmd where
  | move
  | segment (length : Rat)

def estimate : Bool → List Cmd → Rat
  | _, [] => 0
  | _, .move :: cs => estimate true cs
  | started, .segment l :: cs => (if started then l else 0) + estimate started cs

theorem estimate_nonneg (cs : List Cmd) (h : ∀ l, Cmd.segment l ∈ cs → 0 ≤ l) : ∀ b, 0 ≤ estimate b cs := by
  induction cs with
  | nil => intro; simp [estimate]
  | cons c cs ih =>
    intro b
    have ih' := ih (fun l hl => h l (by simp [hl]))
    cases c with
    | move => exact ih' true
    | segment l =>
      have hl := h l (by simp)
      have := ih' b
      simp only [estimate]; split <;> grind

theorem estimate_needs_move (ls : List Rat) : estimate false (ls.map Cmd.segment) = 0 := by
  induction ls with
  | nil => rfl
  | cons l ls ih => simp only [List.map_cons, estimate, Bool.false_eq_true, ite_false, ih]; grind

/-- `ApproximateQuadraticLength` / `ApproximateCubicLength`: sum of the sampled chord lengths. -/
def polyline (dist : Rat → Rat → Rat) : List Rat → Rat
  | a :: b :: rest => dist a b + polyline dist (b :: rest)
  | _ => 0

theorem polyline_nonneg (dist : Rat → Rat → Rat) (h : ∀ a b, 0 ≤ dist a b) : ∀ ps : List Rat, 0 ≤ polyline dist ps
  | a :: b :: rest => by
    have := polyline_nonneg dist h (b :: rest)
    have := h a b
    simp only [polyline]; grind
  | [_] => by simp [polyline]
  | [] => by simp [polyline]

/-- Along a monotone straight run the sampled length telescopes to the end-to-end distance. -/
theorem polyline_telescopes : ∀ (a : Rat) (rest : List Rat),
    polyline (fun x y => y - x) (a :: rest) = (rest.getLast?.getD a) - a
  | a, [] => by simp [polyline]; grind
  | a, b :: rest => by
    have ih := polyline_telescopes b rest
    simp only [polyline] at ih ⊢
    rw [ih]
    cases rest with
    | nil => simp; grind
    | cons c cs => simp; grind

/-- Sample counts: 24 quadratic steps and 32 cubic steps. -/
def quadSteps : Nat := 24

def cubicSteps : Nat := 32

theorem sample_params (t : Nat) (h : t ≤ quadSteps) : (t : Rat) / 24 ≤ 1 := by
  unfold quadSteps at *
  have : (t : Rat) ≤ 24 := by exact_mod_cast h
  grind

theorem cubic_last_param : ((cubicSteps : Rat) / cubicSteps) = 1 := by decide +kernel

/-- `ApproximateArcLength` / `TryAppendArcSamples`: invalid arcs fall back to the chord / fail. -/
def arcLength (params : Option Rat) (chord : Rat) : Rat := params.getD chord

theorem arc_length_chord (c : Rat) : arcLength none c = c := rfl

def appendOk (params : Option Rat) : Bool := params.isSome

theorem append_invalid_arc : appendOk none = false := rfl

/-- `AppendArcSamples`: the last sample is at `start + delta`. -/
def theta (start delta : Rat) (i steps : Nat) : Rat := start + delta * i / steps

theorem theta_last (a d : Rat) (n : Nat) (h : 0 < n) : theta a d n n = a + d := by
  unfold theta
  have : (n : Rat) ≠ 0 := by exact_mod_cast (Nat.pos_iff_ne_zero.mp h)
  grind

/-- `TryGetArcParameters`: zero radii or coincident endpoints give no arc. -/
def arcValid (rx ry : Rat) (sameEnds : Bool) : Bool := decide (0 < max rx (-rx)) && decide (0 < max ry (-ry)) && !sameEnds

theorem arc_zero_radius (ry : Rat) (s : Bool) : arcValid 0 ry s = false := by
  unfold arcValid; rw [show max (0 : Rat) (-0) = 0 by decide +kernel]; simp

theorem arc_same_ends (rx ry : Rat) : arcValid rx ry true = false := by simp [arcValid]

/-- The center sign: `-1` when the large-arc flag matches the sweep flag. -/
def centerSign (large clockwise : Bool) : Rat := if large == clockwise then -1 else 1

theorem center_sign_values : centerSign true true = -1 ∧ centerSign false true = 1 := by decide +kernel

/-- Sweep normalisation: clockwise arcs get a non-negative delta, counter-clockwise ones a
    non-positive delta. -/
def adjustDelta (clockwise : Bool) (d full : Rat) : Rat :=
  if !clockwise && 0 < d then d - full else if clockwise && d < 0 then d + full else d

theorem adjust_delta_clockwise (d full : Rat) (h : -full ≤ d) : 0 ≤ adjustDelta true d full := by
  unfold adjustDelta
  simp only [Bool.not_true, Bool.false_and, Bool.true_and, Bool.false_eq_true, ite_false, decide_eq_true_eq]
  split <;> grind

theorem adjust_delta_counter (d full : Rat) (h : d ≤ full) : adjustDelta false d full ≤ 0 := by
  unfold adjustDelta
  simp only [Bool.not_false, Bool.true_and, Bool.false_and, decide_eq_true_eq, Bool.false_eq_true, ite_false]
  split <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part35.cs"
  let tp := ["element.textPath"]
  let arc := ["element.path"]
  [ ⟨``estimate_nonneg, .impl, s, f, "L190-L254", tp, "Estimated path lengths are non-negative."⟩,
    ⟨``estimate_needs_move, .impl, s, f, "L190-L254", tp, "Segments before the first move are not measured."⟩,
    ⟨``polyline_nonneg, .impl, s, f, "L256-L271", arc, "Sampled quadratic lengths are non-negative."⟩,
    ⟨``sample_params, .impl, s, f, "L256-L271", arc, "Quadratic sample parameters stay within the curve."⟩,
    ⟨``polyline_telescopes, .impl, s, f, "L273-L288", arc, "Straight sampled curves measure their end-to-end length."⟩,
    ⟨``cubic_last_param, .impl, s, f, "L273-L288", arc, "The last cubic sample is the curve end."⟩,
    ⟨``arc_length_chord, .impl, s, f, "L290-L311", arc, "Invalid arcs are measured as chords."⟩,
    ⟨``append_invalid_arc, .impl, s, f, "L313-L323", arc, "Invalid arcs are not sampled."⟩,
    ⟨``theta_last, .impl, s, f, "L325-L337", arc, "The last arc sample is at the end angle."⟩,
    ⟨``arc_zero_radius, .impl, s, f, "L346-L420", arc, "Zero radius arcs have no parameters."⟩,
    ⟨``arc_same_ends, .impl, s, f, "L346-L420", arc, "Arcs between equal points have no parameters."⟩,
    ⟨``center_sign_values, .impl, s, f, "L346-L420", arc, "The center sign follows the arc flags."⟩,
    ⟨``adjust_delta_clockwise, .impl, s, f, "L346-L420", arc, "Clockwise arcs sweep forwards."⟩,
    ⟨``adjust_delta_counter, .impl, s, f, "L346-L420", arc, "Counter-clockwise arcs sweep backwards."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPathLengths

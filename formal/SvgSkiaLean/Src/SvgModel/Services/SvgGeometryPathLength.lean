import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgGeometryService.cs — path length estimation and `pathLength`

  `PathLengthNormalization` scales author distances by `actual / pathLength` when both are
  positive (SVG 1.1 §8.3.? `pathLength`, distance along a path). `EstimatePathLength` sums
  segment lengths: lines exactly, curves by 24/32-chord polylines, arcs by 6-360 chords from the
  endpoint-to-center conversion (§F.6.5), closing segments back to the figure start, and the
  perimeters of added rectangles, round rectangles, ovals, circles and polygons.

  Square roots, distances and trigonometry are parameters; the laws are about the bookkeeping.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgGeometryPathLength

/-! ## PathLengthNormalization (L15-L32) and CreatePathLengthNormalization (L495-L498) -/

structure Norm where
  actual : Rat
  specified : Rat

def Norm.isSpecified (n : Norm) : Bool := decide (0 < n.specified) && decide (0 < n.actual)

def Norm.authorToActual (n : Norm) : Rat := if n.isSpecified then n.actual / n.specified else 1

def Norm.actualToAuthor (n : Norm) : Rat := if n.isSpecified then n.specified / n.actual else 1

def Norm.toActual (n : Norm) (d : Rat) : Rat := if n.isSpecified then d * n.authorToActual else d

def Norm.toAuthor (n : Norm) (d : Rat) : Rat := if n.isSpecified then d * n.actualToAuthor else d

theorem is_specified_needs_both (a : Rat) : (Norm.mk a 0).isSpecified = false ∧ (Norm.mk 0 a).isSpecified = false := by
  simp [Norm.isSpecified]

theorem unspecified_scales_one (n : Norm) (h : n.isSpecified = false) :
    n.authorToActual = 1 ∧ n.actualToAuthor = 1 := by simp [Norm.authorToActual, Norm.actualToAuthor, h]

theorem unspecified_distances_kept (n : Norm) (h : n.isSpecified = false) (d : Rat) :
    n.toActual d = d ∧ n.toAuthor d = d := by simp [Norm.toActual, Norm.toAuthor, h]

theorem scales_inverse (n : Norm) (h : n.isSpecified = true) : n.authorToActual * n.actualToAuthor = 1 := by
  simp only [Norm.authorToActual, Norm.actualToAuthor, h, ite_true]
  simp only [Norm.isSpecified, Bool.and_eq_true, decide_eq_true_eq] at h
  have h1 : n.specified ≠ 0 := by intro e; rw [e] at h; exact absurd h.1 (by decide +kernel)
  have h2 : n.actual ≠ 0 := by intro e; rw [e] at h; exact absurd h.2 (by decide +kernel)
  grind

/-- Converting to actual distance and back is the identity. -/
theorem to_actual_to_author (n : Norm) (d : Rat) : n.toAuthor (n.toActual d) = d := by
  unfold Norm.toAuthor Norm.toActual Norm.authorToActual Norm.actualToAuthor
  by_cases h : n.isSpecified = true
  · simp only [h, ite_true]
    simp only [Norm.isSpecified, Bool.and_eq_true, decide_eq_true_eq] at h
    have h1 : n.specified ≠ 0 := by intro e; rw [e] at h; exact absurd h.1 (by decide +kernel)
    have h2 : n.actual ≠ 0 := by intro e; rw [e] at h; exact absurd h.2 (by decide +kernel)
    grind
  · simp only [Bool.not_eq_true] at h; simp [h]

/-- `CreatePathLengthNormalization`: a null path has actual length 0, so `pathLength` is ignored. -/
def createNorm (pathLength : Option Rat) (specified : Rat) : Norm := ⟨pathLength.getD 0, specified⟩

theorem null_path_unspecified (s : Rat) : (createNorm none s).isSpecified = false := by
  simp [createNorm, Norm.isSpecified]

/-! ## GetSpecifiedPathLength (L604-L617), GetRectPerimeter (L619-L624) -/

/-- `geometry = false` for elements other than path/rect/circle/ellipse/line/polyline/polygon. -/
def specifiedPathLength (geometry : Bool) (pathLength : Rat) : Rat :=
  if geometry && decide (0 < pathLength) then pathLength else 0

theorem specified_path_length_nonpositive (g : Bool) (p : Rat) (h : p ≤ 0) : specifiedPathLength g p = 0 := by
  have : ¬ 0 < p := by grind
  simp [specifiedPathLength, this]

theorem specified_path_length_other (p : Rat) : specifiedPathLength false p = 0 := by simp [specifiedPathLength]

def rectPerimeter (w h : Rat) : Rat := if w ≤ 0 || h ≤ 0 then 0 else 2 * (w + h)

theorem rect_perimeter_degenerate (h : Rat) : rectPerimeter 0 h = 0 := by simp [rectPerimeter]

theorem rect_perimeter_nonneg (w h : Rat) : 0 ≤ rectPerimeter w h := by
  unfold rectPerimeter; split
  · exact Rat.le_refl
  · simp_all; grind

/-! ## GetPolylineLength (L644-L658), GetEllipseCircumference (L660-L671) -/

def chords {P : Type} (d : P → P → Rat) : P → List P → Rat
  | _, [] => 0
  | a, b :: bs => d a b + chords d b bs

def lastOf {P : Type} : P → List P → P
  | p, [] => p
  | _, b :: bs => lastOf b bs

def polylineLength {P : Type} (d : P → P → Rat) (pts : List P) (close : Bool) : Rat :=
  match pts with
  | [] => 0
  | [_] => 0
  | a :: bs => chords d a bs + (if close then d (lastOf a bs) a else 0)

theorem polyline_single_zero {P : Type} (d : P → P → Rat) (p : P) (c : Bool) : polylineLength d [p] c = 0 := rfl

theorem polyline_closed_adds_closing {P : Type} (d : P → P → Rat) (a b : P) (bs : List P) :
    polylineLength d (a :: b :: bs) true = polylineLength d (a :: b :: bs) false + d (lastOf b bs) a := by
  simp [polylineLength, lastOf, Rat.add_zero]

/-- Ramanujan's approximation with `sqrt` and `π` as parameters; degenerate radii give 0. -/
def ellipseCircumference (pi : Rat) (sqrt : Rat → Rat) (rx ry : Rat) : Rat :=
  let a := max rx (-rx)
  let b := max ry (-ry)
  if a ≤ 0 || b ≤ 0 then 0
  else
    let h := (a - b) * (a - b) / ((a + b) * (a + b))
    pi * (a + b) * (1 + 3 * h / (10 + sqrt (4 - 3 * h)))

theorem ellipse_degenerate_zero (pi : Rat) (s : Rat → Rat) (ry : Rat) : ellipseCircumference pi s 0 ry = 0 := by
  have : max (0 : Rat) 0 = 0 := by decide +kernel
  simp [ellipseCircumference, this]

theorem ellipse_sign_invariant (pi : Rat) (s : Rat → Rat) (rx ry : Rat) :
    ellipseCircumference pi s (-rx) ry = ellipseCircumference pi s rx ry := by
  have : max (-rx) (- -rx) = max rx (-rx) := by rw [Rat.neg_neg, Rat.max_def, Rat.max_def]; split <;> split <;> grind
  simp only [ellipseCircumference, this]

/-- Circles: `h = 0`, so the formula is `π · 2r`. -/
theorem ellipse_circle (pi : Rat) (s : Rat → Rat) : ellipseCircumference pi s 1 1 = pi * 2 := by
  have e1 : max (1 : Rat) (-1) = 1 := by decide +kernel
  have e2 : (1 : Rat) - 1 = 0 := by decide +kernel
  have e3 : (1 : Rat) + 1 = 2 := by decide +kernel
  have e4 : ¬ (1 : Rat) ≤ 0 := by decide +kernel
  have z : (0 : Rat) / (2 * 2) = 0 := by decide +kernel
  simp only [ellipseCircumference, e1, e2, e3, e4, Rat.mul_zero, z, decide_false, Bool.or_false, ite_false,
    Bool.false_eq_true]
  rw [Rat.div_def (0 : Rat), Rat.zero_mul, Rat.add_zero, Rat.mul_one]

/-! ## Curve and arc chords (L673-L729) -/

/-- Chord approximation with `steps` samples at `t = i / steps`. -/
def curveLength {P : Type} (d : P → P → Rat) (eval : Rat → P) (start : P) (steps : Nat) : Rat :=
  chords d start ((List.range steps).map fun i => eval (((i + 1 : Nat) : Rat) / steps))

theorem chords_degenerate {P : Type} (d : P → P → Rat) (p : P) (hd : d p p = 0) (ps : List P) (hp : ∀ q ∈ ps, q = p) :
    chords d p ps = 0 := by
  induction ps with
  | nil => rfl
  | cons q qs ih =>
    have := hp q (by simp); subst this
    simp [chords, hd, ih (fun r hr => hp r (by simp [hr])), Rat.add_zero]

/-- `ApproximateQuadraticLength` (24 chords): a point-like curve has length 0. -/
theorem quadratic_point_zero {P : Type} (d : P → P → Rat) (p : P) (hd : d p p = 0) :
    curveLength d (fun _ => p) p 24 = 0 := chords_degenerate d p hd _ (by simp)

/-- `ApproximateCubicLength` (32 chords). -/
theorem cubic_point_zero {P : Type} (d : P → P → Rat) (p : P) (hd : d p p = 0) :
    curveLength d (fun _ => p) p 32 = 0 := chords_degenerate d p hd _ (by simp)

/-- `ClampSteps` (L838-L846). -/
def clampSteps (v lo hi : Int) : Int := if v < lo then lo else if v > hi then hi else v

theorem clamp_steps_range (v lo hi : Int) (h : lo ≤ hi) : lo ≤ clampSteps v lo hi ∧ clampSteps v lo hi ≤ hi := by
  unfold clampSteps; split <;> (try split) <;> omega

/-- `ApproximateArcLength`: no arc parameters → the straight distance; else 6..360 chords. -/
def arcChordCount (hasParams : Bool) (raw : Int) : Nat := if hasParams then (clampSteps raw 6 360).toNat else 1

theorem arc_length_fallback (raw : Int) : arcChordCount false raw = 1 := rfl

theorem arc_chord_range (raw : Int) : 6 ≤ arcChordCount true raw ∧ arcChordCount true raw ≤ 360 := by
  have := clamp_steps_range raw 6 360 (by decide)
  simp [arcChordCount]; omega

/-! ## TryGetArcParameters (L731-L805), NearlyEquals (L848-L852) -/

def arcRejected (rx ry : Rat) (startNearEnd : Bool) : Bool :=
  decide (max rx (-rx) ≤ 0) || decide (max ry (-ry) ≤ 0) || startNearEnd

theorem arc_rejections (rx ry : Rat) : arcRejected rx ry true = true ∧ arcRejected 0 ry false = true := by
  have : decide (max (0 : Rat) (-0) ≤ 0) = true := by decide +kernel
  simp only [arcRejected, Bool.or_true, true_and]; rw [this]; rfl

def normalizeDelta (clockwise : Bool) (full d : Rat) : Rat :=
  if !clockwise && 0 < d then d - full else if clockwise && d < 0 then d + full else d

theorem arc_delta_direction (full d : Rat) (h1 : -full < d) (h2 : d < full) :
    0 ≤ normalizeDelta true full d ∧ normalizeDelta false full d ≤ 0 := by
  unfold normalizeDelta
  constructor <;> split <;> (try split) <;> simp_all <;> grind

def nearlyEquals (a b : Rat × Rat) : Bool :=
  decide (a.1 - b.1 ≤ 1 / 1000 ∧ b.1 - a.1 ≤ 1 / 1000) && decide (a.2 - b.2 ≤ 1 / 1000 ∧ b.2 - a.2 ≤ 1 / 1000)

theorem nearly_equals_examples :
    nearlyEquals (0, 0) (1 / 2000, 0) = true ∧ nearlyEquals (0, 0) (1 / 100, 0) = false := by decide +kernel

/-! ## EstimatePathLength (L505-L602) -/

/-- `curve len e`: a quad/cubic/arc whose length from the current point is `len`;
    `shape len c s`: an added rect/oval/circle/polygon with its perimeter and new points. -/
inductive Cmd (P : Type) where
  | moveTo (p : P)
  | lineTo (p : P)
  | curve (len : P → Rat) (e : P)
  | close
  | shape (len : Rat) (current start : P)

structure LenSt (P : Type) where
  total : Rat
  current : P
  start : P
  hasCurrent : Bool

def stepLen {P : Type} (d : P → P → Rat) (st : LenSt P) : Cmd P → LenSt P
  | .moveTo p => { st with current := p, start := p, hasCurrent := true }
  | .lineTo p => if st.hasCurrent then { st with total := st.total + d st.current p, current := p } else st
  | .curve len e => if st.hasCurrent then { st with total := st.total + len st.current, current := e } else st
  | .close => if st.hasCurrent then { st with total := st.total + d st.current st.start, current := st.start } else st
  | .shape len c s => { total := st.total + len, current := c, start := s, hasCurrent := true }

def estimate {P : Type} (d : P → P → Rat) (origin : P) (cmds : List (Cmd P)) : Rat :=
  (cmds.foldl (stepLen d) ⟨0, origin, origin, false⟩).total

theorem estimate_empty {P : Type} (d : P → P → Rat) (o : P) : estimate d o [] = 0 := rfl

theorem estimate_without_current {P : Type} (d : P → P → Rat) (o p : P) (len : P → Rat) :
    estimate d o [.lineTo p, .curve len p, .close] = 0 := rfl

/-- A closed triangle measures its three sides, the last one back to the figure start. -/
theorem estimate_closed_triangle {P : Type} (d : P → P → Rat) (o a b c : P) :
    estimate d o [.moveTo a, .lineTo b, .lineTo c, .close] = d a b + d b c + d c a := by
  simp [estimate, stepLen, Rat.zero_add]

theorem estimate_shapes_add {P : Type} (d : P → P → Rat) (o p q : P) (l1 l2 : Rat) :
    estimate d o [.shape l1 p p, .shape l2 q q] = l1 + l2 := by
  simp [estimate, stepLen, Rat.zero_add]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgGeometryService"
  let f := "src/Svg.Model/Services/SvgGeometryService.cs"
  [ ⟨``is_specified_needs_both, .impl, s, f, "L17-L17", ["attribute.pathLength"], "pathLength needs both lengths positive."⟩,
    ⟨``unspecified_scales_one, .impl, s, f, "L19-L19", ["attribute.pathLength"], "Unspecified author scale is 1."⟩,
    ⟨``scales_inverse, .impl, s, f, "L21-L21", ["attribute.pathLength"], "The two scales are inverse."⟩,
    ⟨``to_actual_to_author, .impl, s, f, "L23-L26", ["attribute.pathLength", "paths.DistanceAlongAPath"], "Author and actual distances round-trip."⟩,
    ⟨``unspecified_distances_kept, .impl, s, f, "L28-L31", ["attribute.pathLength"], "Unspecified distances are kept."⟩,
    ⟨``null_path_unspecified, .impl, s, f, "L495-L498", ["attribute.pathLength"], "A null path ignores pathLength."⟩,
    ⟨``estimate_empty, .impl, s, f, "L505-L602", ["paths.DistanceAlongAPath"], "Empty paths have length 0."⟩,
    ⟨``estimate_without_current, .impl, s, f, "L505-L602", ["paths.DistanceAlongAPath"], "Segments without a current point add 0."⟩,
    ⟨``estimate_closed_triangle, .impl, s, f, "L505-L602", ["paths.PathDataClosePathCommand"], "Close adds the closing segment."⟩,
    ⟨``estimate_shapes_add, .impl, s, f, "L505-L602", ["paths.DistanceAlongAPath"], "Added shapes contribute perimeters."⟩,
    ⟨``specified_path_length_nonpositive, .impl, s, f, "L604-L617", ["attribute.pathLength"], "Non-positive pathLength is ignored."⟩,
    ⟨``specified_path_length_other, .impl, s, f, "L604-L617", ["attribute.pathLength"], "Other elements have no pathLength."⟩,
    ⟨``rect_perimeter_degenerate, .impl, s, f, "L619-L624", ["shapes.RectElement"], "Degenerate rectangles have no perimeter."⟩,
    ⟨``rect_perimeter_nonneg, .impl, s, f, "L619-L624", ["shapes.RectElement"], "Perimeters are non-negative."⟩,
    ⟨``polyline_single_zero, .impl, s, f, "L644-L658", ["shapes.PolylineElement"], "A single point has length 0."⟩,
    ⟨``polyline_closed_adds_closing, .impl, s, f, "L644-L658", ["shapes.PolygonElement"], "Closed polylines add the closing side."⟩,
    ⟨``ellipse_degenerate_zero, .impl, s, f, "L660-L671", ["shapes.EllipseElement"], "Zero radii give circumference 0."⟩,
    ⟨``ellipse_sign_invariant, .impl, s, f, "L660-L671", ["shapes.EllipseElement"], "Radius signs do not matter."⟩,
    ⟨``ellipse_circle, .impl, s, f, "L660-L671", ["shapes.CircleElement"], "A unit circle measures 2π."⟩,
    ⟨``quadratic_point_zero, .impl, s, f, "L673-L687", ["paths.PathDataQuadraticBezierCommands"], "Point-like quadratics have length 0."⟩,
    ⟨``cubic_point_zero, .impl, s, f, "L689-L703", ["paths.PathDataCubicBezierCommands"], "Point-like cubics have length 0."⟩,
    ⟨``arc_length_fallback, .impl, s, f, "L705-L729", ["implnote.ArcOutOfRangeParameters"], "Degenerate arcs measure the chord."⟩,
    ⟨``arc_chord_range, .impl, s, f, "L705-L729", ["paths.PathDataEllipticalArcCommands"], "Arcs use 6 to 360 chords."⟩,
    ⟨``arc_rejections, .impl, s, f, "L731-L805", ["implnote.ArcOutOfRangeParameters"], "Zero radii or equal ends give no arc."⟩,
    ⟨``arc_delta_direction, .impl, s, f, "L731-L805", ["implnote.ArcConversionEndpointToCenter"], "The sweep flag fixes the direction."⟩,
    ⟨``clamp_steps_range, .impl, s, f, "L838-L846", ["paths.DistanceAlongAPath"], "Step counts stay within bounds."⟩,
    ⟨``nearly_equals_examples, .impl, s, f, "L848-L852", ["paths.DistanceAlongAPath"], "Points within 0.001 are equal."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgGeometryPathLength

import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/GeometryHitTestService.Part01.cs — arcs, distances, segments

  `TryGetArcParameters` is the SVG endpoint-to-center arc conversion (SVG 1.1 §F.6.5) with
  out-of-range radii correction (§F.6.6). `DistanceToSegment` projects the point on the segment
  with the parameter clamped to `[0, 1]`. `SegmentIntersectsRect` and `SegmentsIntersect` are
  the orientation-based segment tests used by `IntersectsPath` (§16.6 hit-testing).

  Square roots and trigonometry are left out: the arc laws state the algebraic parts, and
  distances are compared squared. `float.Epsilon` is modelled as 0.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestArcSegments

abbrev Pt := Rat × Rat

/-! ## TryGetArcParameters (L359-L434) -/

/-- The early rejections: a zero radius or coincident end points draw a straight line. -/
def arcRejected (rx ry : Rat) (startEqualsEnd : Bool) : Bool :=
  decide (max rx (-rx) ≤ 0) || decide (max ry (-ry) ≤ 0) || startEqualsEnd

theorem arc_zero_radius_rejected (ry : Rat) (b : Bool) : arcRejected 0 ry b = true := by
  have : decide (max (0 : Rat) (-0) ≤ 0) = true := by decide +kernel
  unfold arcRejected; rw [this]; rfl

theorem arc_same_endpoints_rejected (rx ry : Rat) : arcRejected rx ry true = true := by
  simp [arcRejected]

/-- `lambda = x1p²/rx² + y1p²/ry²`; when it exceeds 1 both squared radii are scaled by it. -/
def lambda (x2 y2 rx2 ry2 : Rat) : Rat := x2 / rx2 + y2 / ry2

/-- After the correction the end points lie exactly on the scaled ellipse (`lambda = 1`). -/
theorem arc_radii_correction (x2 y2 rx2 ry2 : Rat) (hx : rx2 ≠ 0) (hy : ry2 ≠ 0)
    (h : 1 < lambda x2 y2 rx2 ry2) :
    lambda x2 y2 (rx2 * lambda x2 y2 rx2 ry2) (ry2 * lambda x2 y2 rx2 ry2) = 1 := by
  have hl : lambda x2 y2 rx2 ry2 ≠ 0 := by intro e; rw [e] at h; exact absurd h (by decide +kernel)
  revert hl; unfold lambda; intro hl
  grind

/-- Centre sign: `-1` when the large-arc flag equals the sweep flag, `+1` otherwise. -/
def centerSign (large clockwise : Bool) : Int := if large == clockwise then -1 else 1

theorem center_sign_table :
    centerSign true true = -1 ∧ centerSign false false = -1 ∧ centerSign true false = 1 ∧
    centerSign false true = 1 := by decide

/-- The radicand is clamped at zero before the square root. -/
theorem radicand_nonneg (sq : Rat) : 0 ≤ max sq 0 := by rw [Rat.max_def]; split <;> grind

/-- Sweep normalisation of `deltaAngle` by a full turn `full`. -/
def normalizeDelta (clockwise : Bool) (full d : Rat) : Rat :=
  if !clockwise && 0 < d then d - full
  else if clockwise && d < 0 then d + full
  else d

/-- Clockwise arcs sweep forwards, counter-clockwise arcs backwards. -/
theorem delta_direction (full d : Rat) (h1 : -full < d) (h2 : d < full) :
    0 ≤ normalizeDelta true full d ∧ normalizeDelta false full d ≤ 0 := by
  unfold normalizeDelta
  constructor <;> split <;> (try split) <;> simp_all <;> grind

/-! ## DistanceToSegment (L464-L491) -/

def dot (a b : Pt) : Rat := a.1 * b.1 + a.2 * b.2

def sub (a b : Pt) : Pt := (a.1 - b.1, a.2 - b.2)

/-- Projection parameter clamped to `[0, 1]`. -/
def clamp01 (t : Rat) : Rat := if t < 0 then 0 else if t > 1 then 1 else t

theorem clamp01_range (t : Rat) : 0 ≤ clamp01 t ∧ clamp01 t ≤ 1 := by
  unfold clamp01; split <;> (try split) <;> grind

/-- Squared `DistanceToSegment`; a degenerate segment uses the distance to `a`. -/
def distSqToSegment (p a b : Pt) : Rat :=
  let v := sub b a
  let u := sub p a
  let len := dot v v
  if len ≤ 0 then dot u u
  else
    let t := clamp01 (dot u v / len)
    let q : Pt := (a.1 + t * v.1, a.2 + t * v.2)
    dot (sub p q) (sub p q)

theorem distance_degenerate_segment (p a : Pt) : distSqToSegment p a a = dot (sub p a) (sub p a) := by
  have : dot (sub a a) (sub a a) ≤ 0 := by simp [dot, sub, Rat.sub_self, Rat.add_zero]
  simp [distSqToSegment, this]

/-- Perpendicular foot inside the segment, and clamping to either end point. -/
theorem distance_examples :
    distSqToSegment (1, 1) (0, 0) (2, 0) = 1 ∧ distSqToSegment (3, 0) (0, 0) (2, 0) = 1 ∧
    distSqToSegment (-1, 0) (0, 0) (2, 0) = 1 ∧ distSqToSegment (2, 0) (0, 0) (2, 0) = 0 := by
  decide +kernel

/-! ## SegmentsIntersect (L522-L538) and SegmentIntersectsRect (L504-L520) -/

def orientation (a b c : Pt) : Nat :=
  let v := (b.2 - a.2) * (c.1 - b.1) - (b.1 - a.1) * (c.2 - b.2)
  if v = 0 then 0 else if 0 < v then 1 else 2

def onSegment (a b c : Pt) : Bool :=
  decide (b.1 ≤ max a.1 c.1) && decide (b.1 ≥ min a.1 c.1) && decide (b.2 ≤ max a.2 c.2) && decide (b.2 ≥ min a.2 c.2)

def segmentsIntersect (p1 p2 q1 q2 : Pt) : Bool :=
  let o1 := orientation p1 p2 q1
  let o2 := orientation p1 p2 q2
  let o3 := orientation q1 q2 p1
  let o4 := orientation q1 q2 p2
  if o1 != o2 && o3 != o4 then true
  else (o1 == 0 && onSegment p1 q1 p2) || (o2 == 0 && onSegment p1 q2 p2) ||
    (o3 == 0 && onSegment q1 p1 q2) || (o4 == 0 && onSegment q1 p2 q2)

/-- The test does not depend on which segment comes first. -/
theorem segments_intersect_symm (p1 p2 q1 q2 : Pt) :
    segmentsIntersect p1 p2 q1 q2 = segmentsIntersect q1 q2 p1 p2 := by
  unfold segmentsIntersect
  generalize orientation p1 p2 q1 = o1
  generalize orientation p1 p2 q2 = o2
  generalize orientation q1 q2 p1 = o3
  generalize orientation q1 q2 p2 = o4
  cases h1 : (o1 != o2) <;> cases h2 : (o3 != o4) <;> simp <;> grind

/-- Segments sharing an end point intersect. -/
theorem segments_shared_endpoint (a b c : Pt) : segmentsIntersect a b a c = true := by
  have : orientation a b a = 0 := by simp [orientation]; grind
  have hs : onSegment a a b = true := by
    simp only [onSegment, ge_iff_le, Bool.and_eq_true, decide_eq_true_eq]
    simp only [Rat.max_def, Rat.min_def]
    refine ⟨⟨⟨?_, ?_⟩, ?_⟩, ?_⟩ <;> split <;> grind
  simp only [segmentsIntersect, this, hs]
  split <;> simp

theorem segments_examples :
    segmentsIntersect (0, 0) (2, 2) (0, 2) (2, 0) = true ∧
    segmentsIntersect (0, 0) (1, 0) (0, 1) (1, 1) = false ∧
    segmentsIntersect (0, 0) (2, 0) (1, 0) (3, 0) = true := by decide +kernel

structure Rect where
  l : Rat
  t : Rat
  r : Rat
  b : Rat

def Rect.contains (rc : Rect) (p : Pt) : Bool :=
  decide (rc.l ≤ p.1) && decide (p.1 < rc.r) && decide (rc.t ≤ p.2) && decide (p.2 < rc.b)

def segmentIntersectsRect (a b : Pt) (rc : Rect) : Bool :=
  rc.contains a || rc.contains b ||
    segmentsIntersect a b (rc.l, rc.t) (rc.r, rc.t) || segmentsIntersect a b (rc.r, rc.t) (rc.r, rc.b) ||
    segmentsIntersect a b (rc.r, rc.b) (rc.l, rc.b) || segmentsIntersect a b (rc.l, rc.b) (rc.l, rc.t)

theorem segment_rect_endpoint (a b : Pt) (rc : Rect) (h : rc.contains a = true) :
    segmentIntersectsRect a b rc = true := by simp [segmentIntersectsRect, h]

/-- A segment passing through the rectangle hits it even with both end points outside. -/
theorem segment_rect_examples :
    segmentIntersectsRect (-1, 1) (3, 1) ⟨0, 0, 2, 2⟩ = true ∧
    segmentIntersectsRect (-1, 5) (3, 5) ⟨0, 0, 2, 2⟩ = false := by decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/GeometryHitTestService"
  let f := "src/Svg.Model/Services/GeometryHitTestService.Part01.cs"
  [ ⟨``arc_zero_radius_rejected, .impl, s, f, "L359-L434", ["implnote.ArcOutOfRangeParameters"], "Zero radii give no arc."⟩,
    ⟨``arc_same_endpoints_rejected, .impl, s, f, "L359-L434", ["implnote.ArcOutOfRangeParameters"], "Coincident end points give no arc."⟩,
    ⟨``arc_radii_correction, .impl, s, f, "L359-L434", ["implnote.ArcCorrectionOutOfRangeRadii"], "Scaled radii reach the end points."⟩,
    ⟨``center_sign_table, .impl, s, f, "L359-L434", ["implnote.ArcConversionEndpointToCenter"], "Centre sign follows fA and fS."⟩,
    ⟨``radicand_nonneg, .impl, s, f, "L359-L434", ["implnote.ArcConversionEndpointToCenter"], "The radicand is clamped at zero."⟩,
    ⟨``delta_direction, .impl, s, f, "L359-L434", ["implnote.ArcConversionEndpointToCenter"], "The sweep flag fixes the arc direction."⟩,
    ⟨``clamp01_range, .impl, s, f, "L464-L491", ["interact.hit-testing"], "The projection parameter is in [0, 1]."⟩,
    ⟨``distance_degenerate_segment, .impl, s, f, "L464-L491", ["interact.hit-testing"], "Degenerate segments use point distance."⟩,
    ⟨``distance_examples, .impl, s, f, "L464-L491", ["interact.hit-testing"], "Segment distance examples."⟩,
    ⟨``segment_rect_endpoint, .impl, s, f, "L504-L520", ["interact.hit-testing"], "An end point inside hits the rectangle."⟩,
    ⟨``segment_rect_examples, .impl, s, f, "L504-L520", ["interact.hit-testing"], "Crossing segments hit the rectangle."⟩,
    ⟨``segments_intersect_symm, .impl, s, f, "L522-L538", ["interact.hit-testing"], "Segment intersection is symmetric."⟩,
    ⟨``segments_shared_endpoint, .impl, s, f, "L522-L538", ["interact.hit-testing"], "Touching segments intersect."⟩,
    ⟨``segments_examples, .impl, s, f, "L522-L538", ["interact.hit-testing"], "Crossing, parallel, overlapping segments."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestArcSegments

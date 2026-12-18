import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/GeometryHitTestService.Part01.cs — segment primitives

  `Orientation(a, b, c)` classifies the turn of three points from the sign of the cross product
  (with an epsilon dead band), and `OnSegment(a, b, c)` tests that `b` lies in the bounding box
  of `a`/`c`. Both feed the segment-intersection test used by stroke hit testing
  (SVG 1.1 §16.5 hit-testing). Coordinates are modelled as integers: the laws are about the
  classification, not float rounding.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestSegments

/-- The cross value `(b.Y - a.Y) * (c.X - b.X) - (b.X - a.X) * (c.Y - b.Y)`. -/
def cross (ax ay bx bY cx cy : Int) : Int := (bY - ay) * (cx - bx) - (bx - ax) * (cy - bY)

/-- `Orientation` with dead band `eps`: 0 collinear, 1 clockwise, 2 counter-clockwise. -/
def classify (eps v : Int) : Nat :=
  if (if v < 0 then -v else v) ≤ eps then 0 else if 0 < v then 1 else 2

def orientation (eps ax ay bx bY cx cy : Int) : Nat := classify eps (cross ax ay bx bY cx cy)

/-- Swapping `b` and `c` negates the cross value. -/
theorem cross_swap (ax ay bx bY cx cy : Int) : cross ax ay cx cy bx bY = -cross ax ay bx bY cx cy := by
  unfold cross; grind

/-- Clockwise ↔ counter-clockwise; collinear stays. -/
def flip : Nat → Nat
  | 1 => 2
  | 2 => 1
  | n => n

/-- Negating the cross value swaps clockwise and counter-clockwise and keeps collinear. -/
theorem classify_neg (eps v : Int) (he : 0 ≤ eps) : classify eps (-v) = flip (classify eps v) := by
  unfold classify
  by_cases h0 : (if v < 0 then -v else v) ≤ eps
  · have : (if -v < 0 then - -v else -v) ≤ eps := by split <;> split at h0 <;> omega
    simp only [h0, this, ite_true]; rfl
  · have : ¬(if -v < 0 then - -v else -v) ≤ eps := by split <;> split at h0 <;> omega
    simp only [h0, this, ite_false]
    by_cases hv : 0 < v
    · have : ¬0 < -v := by omega
      simp only [hv, this, ite_true, ite_false]; rfl
    · have : 0 < -v := by split at h0 <;> omega
      simp only [hv, this, ite_true, ite_false]; rfl

/-- Reversing the last two points reverses a turn. -/
theorem orientation_swap (eps ax ay bx bY cx cy : Int) (he : 0 ≤ eps) :
    orientation eps ax ay cx cy bx bY = flip (orientation eps ax ay bx bY cx cy) := by
  unfold orientation; rw [cross_swap]; exact classify_neg eps _ he

/-- Degenerate triangles (repeated point) are collinear. -/
theorem repeated_point_collinear (eps ax ay cx cy : Int) (h : 0 ≤ eps) :
    orientation eps ax ay ax ay cx cy = 0 := by
  simp [orientation, cross, classify]; omega

/-- The classification is always one of the three turn classes. -/
theorem orientation_range (eps ax ay bx bY cx cy : Int) : orientation eps ax ay bx bY cx cy ≤ 2 := by
  grind [orientation, classify]

/-- `OnSegment`: `b` is in the axis-aligned bounding box of `a` and `c`. -/
def onSegment (ax ay bx bY cx cy : Int) : Bool :=
  decide (bx ≤ max ax cx) && decide (min ax cx ≤ bx) && decide (bY ≤ max ay cy) && decide (min ay cy ≤ bY)

theorem endpoints_on_segment (ax ay cx cy : Int) :
    onSegment ax ay ax ay cx cy = true ∧ onSegment ax ay cx cy cx cy = true := by
  simp [onSegment]; omega

theorem on_segment_symmetric (ax ay bx bY cx cy : Int) :
    onSegment ax ay bx bY cx cy = onSegment cx cy bx bY ax ay := by
  simp [onSegment, Int.max_comm, Int.min_comm]

theorem on_segment_in_box (ax ay bx bY cx cy : Int) (h : onSegment ax ay bx bY cx cy = true) :
    (ax ≤ bx ∨ cx ≤ bx) ∧ (bx ≤ ax ∨ bx ≤ cx) := by
  simp [onSegment] at h; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/Services/GeometryHitTestService"
  [ ⟨``orientation_swap, .impl, s, "src/Svg.Model/Services/GeometryHitTestService.Part01.cs", "L540-L549", ["interact.hit-testing"],
      "Orientation reverses the turn when the last two points are swapped."⟩,
    ⟨``repeated_point_collinear, .impl, s, "src/Svg.Model/Services/GeometryHitTestService.Part01.cs", "L540-L549", ["interact.hit-testing"],
      "Orientation is collinear (0) for a repeated point."⟩,
    ⟨``orientation_range, .impl, s, "src/Svg.Model/Services/GeometryHitTestService.Part01.cs", "L540-L549", ["interact.hit-testing"],
      "Orientation returns only 0, 1 or 2."⟩,
    ⟨``endpoints_on_segment, .impl, s, "src/Svg.Model/Services/GeometryHitTestService.Part01.cs", "L551-L557", ["interact.hit-testing"],
      "Both endpoints satisfy OnSegment."⟩,
    ⟨``on_segment_symmetric, .impl, s, "src/Svg.Model/Services/GeometryHitTestService.Part01.cs", "L551-L557", ["interact.hit-testing"],
      "OnSegment does not depend on the direction of the segment."⟩,
    ⟨``on_segment_in_box, .impl, s, "src/Svg.Model/Services/GeometryHitTestService.Part01.cs", "L551-L557", ["interact.hit-testing"],
      "OnSegment implies the point is between the endpoints on x."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestSegments

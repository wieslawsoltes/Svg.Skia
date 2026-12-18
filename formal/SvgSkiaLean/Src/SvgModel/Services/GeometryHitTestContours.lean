import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/GeometryHitTestService.cs — flattened-contour tests

  After `FlattenPath`, hit testing works on contours (point lists with a closed flag):
  `IntersectsPath` looks for a vertex inside the rectangle or an edge crossing it,
  `ContainsStroke` compares segment distances with the tolerance, `ContainsTransformedStroke`
  maps the points first, `ContainsFillLocal` dispatches on the fill rule and `CrossingCount`
  counts ray crossings for the even-odd rule (SVG 1.1 §11.3 fill-rule, §16.6 hit-testing).
-/

namespace SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestContours

abbrev Pt := Rat × Rat

structure Contour where
  pts : List Pt
  closed : Bool

/-! ## IntersectsPath (L196-L250) -/

/-- The edge loop: every new vertex is tested, then the edge from the previous one. -/
def edgesHit (inRect : Pt → Bool) (segHit : Pt → Pt → Bool) : Pt → List Pt → Bool
  | _, [] => false
  | prev, c :: cs => inRect c || segHit prev c || edgesHit inRect segHit c cs

def lastOr : Pt → List Pt → Pt
  | p, [] => p
  | _, c :: cs => lastOr c cs

def contourHits (inRect : Pt → Bool) (segHit : Pt → Pt → Bool) (c : Contour) : Bool :=
  match c.pts with
  | [] => false
  | [p] => inRect p
  | p :: ps => inRect p || edgesHit inRect segHit p ps || (c.closed && segHit (lastOr p ps) p)

def intersectsPath (inRect : Pt → Bool) (segHit : Pt → Pt → Bool) (cs : List Contour) : Bool :=
  cs.any (contourHits inRect segHit)

theorem intersects_path_empty (r : Pt → Bool) (g : Pt → Pt → Bool) : intersectsPath r g [] = false := rfl

theorem edges_vertex_hit (r : Pt → Bool) (g : Pt → Pt → Bool) (q : Pt) (ps : List Pt) (prev : Pt)
    (hq : q ∈ ps) (hr : r q = true) : edgesHit r g prev ps = true := by
  induction ps generalizing prev with
  | nil => simp at hq
  | cons c cs ih =>
    simp only [edgesHit]
    rcases List.mem_cons.mp hq with h | h
    · subst h; simp [hr]
    · simp [ih c h]

/-- Any flattened vertex inside the rectangle makes the path intersect it. -/
theorem intersects_path_vertex_inside (r : Pt → Bool) (g : Pt → Pt → Bool) (cs : List Contour)
    (c : Contour) (hc : c ∈ cs) (q : Pt) (hq : q ∈ c.pts) (hr : r q = true) :
    intersectsPath r g cs = true := by
  apply List.any_eq_true.mpr
  refine ⟨c, hc, ?_⟩
  unfold contourHits
  split
  · next h => rw [h] at hq; simp at hq
  · next p h => rw [h] at hq; simp at hq; subst hq; exact hr
  · next p ps _ h =>
    rw [h] at hq
    rcases List.mem_cons.mp hq with e | e
    · subst e; simp [hr]
    · simp [edges_vertex_hit r g q ps p e hr]

/-- The closing edge of a closed contour is tested; an open contour skips it. -/
theorem closing_edge_tested (r : Pt → Bool) (g : Pt → Pt → Bool) (a b : Pt) :
    contourHits r g ⟨[a, b], true⟩ = (r a || (r b || g a b) || g b a) ∧
    contourHits r g ⟨[a, b], false⟩ = (r a || (r b || g a b)) := by
  simp [contourHits, edgesHit, lastOr]

/-! ## ContainsFillLocal (L252-L265) -/

inductive FillType where
  | winding
  | evenOdd
  | inverseWinding
  | inverseEvenOdd
  deriving DecidableEq

def containsFillLocal (evenOdd winding : List Contour → Bool) (ft : FillType) (cs : List Contour) : Bool :=
  if cs.isEmpty then false
  else if ft = .evenOdd then evenOdd cs else winding cs

theorem fill_local_empty (e w : List Contour → Bool) (ft : FillType) : containsFillLocal e w ft [] = false := by
  simp [containsFillLocal]

/-- Only `EvenOdd` uses the crossing parity; every other fill type (inverse ones included)
    falls back to the nonzero winding rule. -/
theorem fill_local_dispatch (e w : List Contour → Bool) (c : Contour) (cs : List Contour) :
    containsFillLocal e w .evenOdd (c :: cs) = e (c :: cs) ∧
    containsFillLocal e w .winding (c :: cs) = w (c :: cs) ∧
    containsFillLocal e w .inverseEvenOdd (c :: cs) = w (c :: cs) := by
  simp [containsFillLocal]

/-! ## ContainsStroke over contours (L288-L328) and ContainsTransformedStroke (L273-L286) -/

def segsNear (sd : Pt → Pt → Pt → Rat) (p : Pt) (tol : Rat) : Pt → List Pt → Bool
  | _, [] => false
  | a, b :: bs => decide (sd p a b ≤ tol) || segsNear sd p tol b bs

def contourNear (d : Pt → Pt → Rat) (sd : Pt → Pt → Pt → Rat) (p : Pt) (tol : Rat) (c : Contour) : Bool :=
  match c.pts with
  | [] => false
  | [a] => decide (d a p ≤ tol)
  | a :: bs => segsNear sd p tol a bs || (c.closed && decide (sd p (lastOr a bs) a ≤ tol))

def containsStroke (d : Pt → Pt → Rat) (sd : Pt → Pt → Pt → Rat) (cs : List Contour) (p : Pt) (tol : Rat) : Bool :=
  cs.any (contourNear d sd p tol)

theorem stroke_contours_empty (d : Pt → Pt → Rat) (sd : Pt → Pt → Pt → Rat) (p : Pt) (t : Rat) :
    containsStroke d sd [] p t = false := rfl

theorem segs_near_mono (sd : Pt → Pt → Pt → Rat) (p : Pt) (t1 t2 : Rat) (h : t1 ≤ t2) (a : Pt) (bs : List Pt)
    (hn : segsNear sd p t1 a bs = true) : segsNear sd p t2 a bs = true := by
  induction bs generalizing a with
  | nil => simp [segsNear] at hn
  | cons b bs ih =>
    simp only [segsNear, Bool.or_eq_true, decide_eq_true_eq] at hn ⊢
    rcases hn with hn | hn
    · exact Or.inl (Rat.le_trans hn h)
    · exact Or.inr (ih b hn)

/-- A larger tolerance never loses a stroke hit. -/
theorem stroke_tolerance_mono (d : Pt → Pt → Rat) (sd : Pt → Pt → Pt → Rat) (cs : List Contour) (p : Pt)
    (t1 t2 : Rat) (h : t1 ≤ t2) (hs : containsStroke d sd cs p t1 = true) : containsStroke d sd cs p t2 = true := by
  obtain ⟨c, hc, hn⟩ := List.any_eq_true.mp hs
  apply List.any_eq_true.mpr
  refine ⟨c, hc, ?_⟩
  unfold contourNear at hn ⊢
  split at hn
  · simp at hn
  · next a _ => simp only [decide_eq_true_eq] at hn ⊢; exact Rat.le_trans hn h
  · next a bs _ _ =>
    simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq] at hn ⊢
    rcases hn with hn | ⟨hc, hn⟩
    · exact Or.inl (segs_near_mono sd p t1 t2 h a bs hn)
    · exact Or.inr ⟨hc, Rat.le_trans hn h⟩

/-- `ContainsTransformedStroke`: map every flattened point, then run the local stroke test. -/
def containsTransformedStroke (m : Pt → Pt) (d : Pt → Pt → Rat) (sd : Pt → Pt → Pt → Rat)
    (cs : List Contour) (p : Pt) (tol : Rat) : Bool :=
  containsStroke d sd (cs.map fun c => ⟨c.pts.map m, c.closed⟩) p tol

theorem transformed_stroke_identity (d : Pt → Pt → Rat) (sd : Pt → Pt → Pt → Rat) (cs : List Contour)
    (p : Pt) (t : Rat) : containsTransformedStroke id d sd cs p t = containsStroke d sd cs p t := by
  simp [containsTransformedStroke]

/-! ## CrossingCount (L365-L380) -/

/-- Edge `a → b` crosses the horizontal ray to the right of `p`. -/
def crosses (p a b : Pt) : Bool :=
  ((decide (a.2 > p.2)) != (decide (b.2 > p.2))) && decide (p.1 < (b.1 - a.1) * (p.2 - a.2) / (b.2 - a.2) + a.1)

/-- Edges `points[i] → points[(i + 1) % n]`. -/
def edges (pts : List Pt) : List (Pt × Pt) := pts.zip (pts.drop 1 ++ pts.take 1)

def crossingCount (pts : List Pt) (p : Pt) : Nat := (edges pts).countP fun e => crosses p e.1 e.2

theorem crossing_count_le (pts : List Pt) (p : Pt) : crossingCount pts p ≤ pts.length := by
  unfold crossingCount edges
  exact Nat.le_trans (List.countP_le_length) (by simp; omega)

def square : List Pt := [(0, 0), (2, 0), (2, 2), (0, 2)]

/-- Inside the square the ray crosses once; to the left twice; to the right never. -/
theorem crossing_count_square :
    crossingCount square (1, 1) = 1 ∧ crossingCount square (-1, 1) = 2 ∧ crossingCount square (3, 1) = 0 := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/GeometryHitTestService"
  let f := "src/Svg.Model/Services/GeometryHitTestService.cs"
  [ ⟨``intersects_path_empty, .impl, s, f, "L196-L250", ["interact.hit-testing"], "No contours never intersect."⟩,
    ⟨``intersects_path_vertex_inside, .impl, s, f, "L196-L250", ["interact.hit-testing"], "A vertex inside the rectangle intersects."⟩,
    ⟨``closing_edge_tested, .impl, s, f, "L196-L250", ["interact.hit-testing", "paths.PathDataClosePathCommand"], "Closed contours test the closing edge."⟩,
    ⟨``fill_local_empty, .impl, s, f, "L252-L265", ["property.fill-rule"], "An empty flattened path contains nothing."⟩,
    ⟨``fill_local_dispatch, .impl, s, f, "L252-L265", ["property.fill-rule"], "Only EvenOdd uses the parity rule."⟩,
    ⟨``transformed_stroke_identity, .impl, s, f, "L273-L286", ["interact.hit-testing"], "Mapping by identity keeps the stroke test."⟩,
    ⟨``stroke_contours_empty, .impl, s, f, "L288-L328", ["interact.hit-testing"], "No contours never hit the stroke."⟩,
    ⟨``stroke_tolerance_mono, .impl, s, f, "L288-L328", ["interact.hit-testing", "property.stroke-width"], "Stroke hits are monotone in tolerance."⟩,
    ⟨``crossing_count_le, .impl, s, f, "L365-L380", ["property.fill-rule"], "At most one crossing per edge."⟩,
    ⟨``crossing_count_square, .impl, s, f, "L365-L380", ["property.fill-rule"], "Square ray-crossing examples."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.GeometryHitTestContours

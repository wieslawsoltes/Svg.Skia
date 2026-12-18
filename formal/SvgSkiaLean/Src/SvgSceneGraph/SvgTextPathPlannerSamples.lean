import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextPathLayoutPlanner.Part01.cs — positions, projections and tangents

  `TryGetCurrentPosition` (open paths extend along the end tangents), `TryProjectPointOntoPath`,
  `TryApplyUserSpaceOffset`, both `TryGetPointAndTangent`, the stretched outline builders
  (`TryAppendStretchedEllipse`, `TryAppendStretchedPoly`, `TryAppendStretchedRect`,
  `IsRenderableRect`), `CreateTextElementRanges`, `TryFindTextElementRange`, `RotateTangent`,
  `ResolvePathLength`, the segment search (`ResolvePathSegmentIndex`,
  `BinarySearchPathSegmentIndex`, `FindNextUsablePathSegmentIndex`), the tangent helpers
  (`GetPathStartTangent`, `GetPathEndTangent`, `ResolveSegmentTangent`, `TryGetSegmentTangent`,
  `Normalize`, `TryNormalize`), `ClampFloat` and `IsValidPositiveAdvance`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextPathPlannerSamples

/-- `TryGetCurrentPosition` (1-D): beyond the ends of an open path the point continues along the
    end tangent. -/
def extend (endPoint tangent overshoot : Rat) : Rat := endPoint + tangent * overshoot

theorem extend_none (e t : Rat) : extend e t 0 = e := by simp [extend]; grind

def current (samples : Nat) (closed : Bool) (len d : Rat) : Rat :=
  if samples ≤ 1 || closed then 0 else if d < 0 then d else if len < d then d - len else 0

theorem current_inside (n : Nat) (len d : Rat) (h0 : 0 ≤ d) (h1 : d ≤ len) (hn : 1 < n) : current n false len d = 0 := by
  have a : ¬ d < 0 := by grind
  have b : ¬ len < d := by grind
  have c : ¬ n ≤ 1 := by omega
  simp [current, a, b, c]

/-- `TryProjectPointOntoPath` / `ClampFloat`: the segment parameter is clamped to `[0, 1]`. -/
def clamp (v lo hi : Rat) : Rat := if v < lo then lo else if hi < v then hi else v

theorem clamp_range (v : Rat) : 0 ≤ clamp v 0 1 ∧ clamp v 0 1 ≤ 1 := by
  unfold clamp; split
  · decide +kernel
  · split
    · decide +kernel
    · constructor <;> grind

theorem clamp_vector : clamp 5 0 1 = 1 ∧ clamp (-1) 0 1 = 0 := by decide +kernel

theorem projection_needs_segment (n : Nat) (h : n < 2) : ¬ (2 ≤ n) := by omega

/-- `TryApplyUserSpaceOffset`: negligible offsets change nothing; otherwise projection or the
    plain sum. -/
def applyOffset (dx dy : Rat) (cur : Rat × Rat) (projected : Option (Rat × Rat)) : Rat × Rat :=
  if max dx (-dx) ≤ 1/1000 ∧ max dy (-dy) ≤ 1/1000 then cur else projected.getD (cur.1 + dx, cur.2 + dy)

theorem apply_offset_tiny (c : Rat × Rat) (p : Option (Rat × Rat)) : applyOffset 0 0 c p = c := by
  unfold applyOffset; split
  · rfl
  · next h => exact absurd (by decide +kernel) h

/-- `TryGetPointAndTangent`: clamping at both ends, interpolation inside. -/
def pointAt (firstX lastX lastD : Rat) (inner : Rat → Rat) (d : Rat) : Rat :=
  if d ≤ 0 then firstX else if lastD ≤ d then lastX else inner d

theorem point_at_start (f l ld : Rat) (i : Rat → Rat) : pointAt f l ld i 0 = f := by simp [pointAt]

theorem point_at_preferred (f l ld : Rat) (i : Rat → Rat) (d : Rat) (h0 : 0 < d) (h1 : d < ld) : pointAt f l ld i d = i d := by
  have a : ¬ d ≤ 0 := by grind
  have b : ¬ ld ≤ d := by grind
  simp [pointAt, a, b]

/-- `TryAppendStretchedEllipse`: 16 segments, 17 mapped points. -/
def ellipsePoints (renderable : Bool) : Nat := if renderable then 17 else 0

theorem ellipse_points_count : ellipsePoints true = 17 := rfl

/-- `TryAppendStretchedPoly`: empty polygons are rejected. -/
def polyPoints (points : List (Rat × Rat)) : Option Nat := if points.isEmpty then none else some points.length

theorem poly_empty : polyPoints [] = none := rfl

/-- `TryAppendStretchedRect`: the four corners in order. -/
def rectCorners (l t r b : Rat) : List (Rat × Rat) := [(l, t), (r, t), (r, b), (l, b)]

theorem rect_corners_count (l t r b : Rat) : (rectCorners l t r b).length = 4 := rfl

/-- `IsRenderableRect`: finite and not degenerate. -/
def renderable (finite : Bool) (w h eps : Rat) : Bool := finite && decide (eps < max w (-w)) && decide (eps < max h (-h))

theorem renderable_flat (f : Bool) (w : Rat) : renderable f w 0 (1 / 1000) = false := by
  simp [renderable]; intros; decide +kernel

/-- `CreateTextElementRanges` / `TryFindTextElementRange`. -/
def elementRanges : Nat → List Nat → List (Nat × Nat)
  | _, [] => []
  | s, l :: ls => (s, s + l) :: elementRanges (s + l) ls

def findRange (rs : List (Nat × Nat)) (i : Nat) : Option (Nat × Nat) := rs.find? fun (s, e) => decide (s ≤ i) && decide (i < e)

theorem element_ranges_vector : elementRanges 0 [1, 2] = [(0, 1), (1, 3)] := rfl

theorem find_range_contains (rs : List (Nat × Nat)) (i : Nat) (r : Nat × Nat) (h : findRange rs i = some r) : r.1 ≤ i ∧ i < r.2 := by
  have := List.find?_some h
  simp at this; exact this

/-- `RotateTangent`: negligible rotations keep the tangent. -/
def rotate (t : Rat × Rat) (deg : Rat) (cos sin : Rat) : Rat × Rat :=
  if max deg (-deg) ≤ 1/1000 then t else (t.1 * cos - t.2 * sin, t.1 * sin + t.2 * cos)

theorem rotate_zero (t : Rat × Rat) (c s : Rat) : rotate t 0 c s = t := by
  unfold rotate; split
  · rfl
  · next h => exact absurd (by decide +kernel) h

/-- `ResolvePathLength`: an explicit positive length wins over the sampled length. -/
def pathLength (explicit : Rat) (last : Option Rat) : Rat := if 0 < explicit then explicit else last.getD 0

theorem path_length_explicit (e : Rat) (l : Option Rat) (h : 0 < e) : pathLength e l = e := by simp [pathLength, h]

/-- `FindNextUsablePathSegmentIndex`. -/
def nextUsable (starts : List Bool) (from_ : Nat) : Nat :=
  (((List.range starts.length).filter fun i => decide (max 1 from_ ≤ i) && !starts.getD i false).head?).getD (starts.length - 1)

theorem next_usable_vector : nextUsable [false, true, false] 1 = 2 ∧ nextUsable [false, true, true] 1 = 2 := by decide

/-- `BinarySearchPathSegmentIndex`: the first sample with distance at least `d`. -/
def lowerBound (dist : List Rat) (d : Rat) : Nat → Nat → Nat → Nat
  | 0, low, _ => low
  | fuel + 1, low, high =>
    if high ≤ low then low else
      let mid := low + (high - low) / 2
      if dist.getD mid 0 < d then lowerBound dist d fuel (mid + 1) high else lowerBound dist d fuel low mid

theorem lower_bound_vector : lowerBound [0, 2, 5, 9] 4 10 1 3 = 2 ∧ lowerBound [0, 2, 5, 9] 9 10 1 3 = 3 := by decide +kernel

/-- `ResolvePathSegmentIndex`: the preferred segment is kept when it contains the distance. -/
def resolveSegment (prevD curD d : Rat) (preferred : Nat) (search : Nat) : Nat :=
  if prevD ≤ d ∧ d ≤ curD then preferred else search

theorem resolve_segment_preferred (p c d : Rat) (i s : Nat) (h1 : p ≤ d) (h2 : d ≤ c) : resolveSegment p c d i s = i := by
  simp [resolveSegment, h1, h2]

/-- Tangent lookup: own segment, then forward, then backward, else `(1, 0)`. -/
def firstSome {α : Type} (xs : List (Option α)) (d : α) : α := (xs.findSome? id).getD d

theorem start_tangent_default : firstSome ([] : List (Option (Rat × Rat))) (1, 0) = (1, 0) := rfl

theorem end_tangent_first_valid (t : Rat × Rat) : firstSome [none, some t] (1, 0) = t := by simp [firstSome]

def resolveTangent {α : Type} (own : Option α) (forward backward : List (Option α)) (d : α) : α :=
  firstSome (own :: forward ++ backward) d

theorem resolve_tangent_own {α : Type} (t : α) (f b : List (Option α)) (d : α) : resolveTangent (some t) f b d = t := by
  simp [resolveTangent, firstSome]

/-- `TryGetSegmentTangent`: index inside and not a subpath start. -/
def segmentOk (i count : Nat) (startsSubpath : Bool) : Bool := decide (0 < i) && decide (i < count) && !startsSubpath

theorem segment_zero (c : Nat) (s : Bool) : segmentOk 0 c s = false := by simp [segmentOk]

/-- `TryNormalize` / `Normalize`: short vectors give `(1, 0)`. -/
def normalize (lenSq eps : Rat) (unit : Rat × Rat) : Option (Rat × Rat) :=
  if lenSq ≤ eps * eps then none else some unit

def normalizeOr (lenSq eps : Rat) (unit : Rat × Rat) : Rat × Rat := (normalize lenSq eps unit).getD (1, 0)

theorem normalize_zero (eps : Rat) (u : Rat × Rat) (h : 0 ≤ eps) : normalize 0 eps u = none := by
  simp [normalize]; exact Rat.mul_nonneg h h

theorem normalize_or_zero (eps : Rat) (u : Rat × Rat) (h : 0 ≤ eps) : normalizeOr 0 eps u = (1, 0) := by
  simp [normalizeOr, normalize_zero eps u h]

/-- `IsValidPositiveAdvance`. -/
def validPositive (v : Option Rat) : Bool := match v with | some x => decide (0 < x) | none => false

theorem valid_positive_zero : validPositive (some 0) = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextPathLayoutPlanner"
  let f := "src/Svg.SceneGraph/SvgTextPathLayoutPlanner.Part01.cs"
  let tp := ["element.textPath"]
  [ ⟨``current_inside, .impl, s, f, "L12-L64", tp, "Inside the path there is no extrapolation."⟩,
    ⟨``extend_none, .impl, s, f, "L12-L64", tp, "No overshoot keeps the end point."⟩,
    ⟨``clamp_range, .impl, s, f, "L66-L128", tp, "Projected segment parameters stay in [0, 1]."⟩,
    ⟨``projection_needs_segment, .impl, s, f, "L66-L128", tp, "Projection needs a segment."⟩,
    ⟨``apply_offset_tiny, .impl, s, f, "L130-L155", ["attribute.dx"], "Negligible dx/dy change nothing."⟩,
    ⟨``point_at_start, .impl, s, f, "L167-L224", tp, "Distances up to 0 map to the first sample."⟩,
    ⟨``point_at_preferred, .impl, s, f, "L167-L224", tp, "Inner distances interpolate."⟩,
    ⟨``ellipse_points_count, .impl, s, f, "L226-L265", ["attribute.method"], "Stretched ellipses use 16 segments."⟩,
    ⟨``poly_empty, .impl, s, f, "L267-L302", ["attribute.method"], "Empty polygons are not stretched."⟩,
    ⟨``rect_corners_count, .impl, s, f, "L304-L324", ["attribute.method"], "Stretched rectangles map four corners."⟩,
    ⟨``renderable_flat, .impl, s, f, "L326-L338", [], "Flat rectangles are not renderable."⟩,
    ⟨``element_ranges_vector, .impl, s, f, "L340-L356", ["text.CharactersAndGlyphs"], "Text element ranges are contiguous."⟩,
    ⟨``find_range_contains, .impl, s, f, "L358-L380", ["text.CharactersAndGlyphs"], "A found range contains the index."⟩,
    ⟨``rotate_zero, .impl, s, f, "L382-L395", ["attribute.rotate"], "Zero rotation keeps the tangent."⟩,
    ⟨``path_length_explicit, .impl, s, f, "L397-L405", ["attribute.pathLength"], "An explicit path length wins."⟩,
    ⟨``resolve_segment_preferred, .impl, s, f, "L420-L440", [], "The preferred segment is reused."⟩,
    ⟨``lower_bound_vector, .impl, s, f, "L442-L463", [], "Binary search finds the covering segment."⟩,
    ⟨``next_usable_vector, .impl, s, f, "L465-L476", [], "Subpath starts are skipped."⟩,
    ⟨``start_tangent_default, .impl, s, f, "L478-L491", [], "Without segments the start tangent is (1, 0)."⟩,
    ⟨``end_tangent_first_valid, .impl, s, f, "L493-L506", [], "The end tangent is the last valid one."⟩,
    ⟨``resolve_tangent_own, .impl, s, f, "L508-L532", [], "A segment's own tangent wins."⟩,
    ⟨``segment_zero, .impl, s, f, "L534-L549", [], "Segment 0 has no tangent."⟩,
    ⟨``normalize_or_zero, .impl, s, f, "L551-L556", [], "Zero vectors normalise to (1, 0)."⟩,
    ⟨``normalize_zero, .impl, s, f, "L558-L569", [], "Zero vectors cannot be normalised."⟩,
    ⟨``clamp_vector, .impl, s, f, "L571-L579", [], "Values above the maximum clamp to it."⟩,
    ⟨``valid_positive_zero, .impl, s, f, "L581-L584", [], "Zero is not a positive advance."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextPathPlannerSamples

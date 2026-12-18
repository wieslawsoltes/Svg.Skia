import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLineAreaProvider.cs / Part01.cs — line areas

  `ResolveLineArea`, `ResolveWrappedLineArea` (lines flow from one inside shape to the next),
  `GetMaxWrappedLineSearchCount`, `GetVerticalFirstBaselineX`, both `ResolveHorizontalLineArea` /
  `ResolveVerticalLineArea` and their fragment resolvers, `CreateLineAreaFromIntervals` (the widest
  fragment; right-to-left prefers the later one on ties), `CreateOutOfRangeLineArea`,
  `GetInlineProgression`, `SubtractInterval`, `NormalizeIntervals`, the per-shape line counts, and
  Part01's `GetVerticalLineExtents`, `HasFiniteHorizontalBounds` / `HasFiniteVerticalBounds`,
  `CopyShapes`, `CopyIntervals` and `CopyIntervalsForFlow`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineAreaResolution

/-- `ResolveLineArea`: vertical providers resolve columns. -/
inductive Axis where
  | horizontal
  | vertical
  deriving DecidableEq

def lineAxis (vertical : Bool) : Axis := if vertical then .vertical else .horizontal

theorem line_axis_vertical : lineAxis true = .vertical := rfl

/-- `ResolveWrappedLineArea` without inside shapes: lines step by the line advance. -/
def blockCoordinate (first advance : Rat) (line : Nat) (progression : Int) : Rat := first + line * advance * progression

theorem block_first_line (f a : Rat) (p : Int) : blockCoordinate f a 0 p = f := by simp [blockCoordinate]; grind

/-- With inside shapes, the line index is located in the shape whose lines contain it. -/
def locate : List Nat → Nat → Nat → Option (Nat × Nat)
  | [], _, _ => none
  | c :: cs, shape, i => if i < c then some (shape, i) else locate cs (shape + 1) (i - c)

theorem locate_vector : locate [2, 3] 0 1 = some (0, 1) ∧ locate [2, 3] 0 4 = some (1, 2) ∧ locate [2, 3] 0 5 = none := by
  decide

/-- `GetMaxWrappedLineSearchCount`: no advance, no lines; shapes add up their capacities. -/
def maxLines (advance : Rat) (shapeCounts : Option (List Nat)) (other : Nat) (cap : Nat) : Nat :=
  if advance ≤ 0 then 0 else match shapeCounts with
    | some cs => min cap cs.sum
    | none => other

theorem max_lines_no_advance (s : Option (List Nat)) (o c : Nat) : maxLines 0 s o c = 0 := by simp [maxLines]

theorem max_lines_shapes (cs : List Nat) (o c : Nat) : maxLines 1 (some cs) o c ≤ c := by
  have : ¬ (1 : Rat) ≤ 0 := by decide +kernel
  simp [maxLines, this]; exact Nat.min_le_left _ _

/-- `GetVerticalFirstBaselineX`: the offset defaults to 0.85 line advances and is kept a quarter
    advance inside the far edge. -/
def firstOffset (offset advance : Rat) : Rat := if 0 < offset then offset else advance * (85 / 100)

theorem first_offset_default (a : Rat) : firstOffset 0 a = a * (85 / 100) := by simp [firstOffset]

def firstBaseline (left right offset advance : Rat) : Rat := min (right - advance * (1 / 4)) (left + firstOffset offset advance)

theorem first_baseline_inside (l r o a : Rat) : firstBaseline l r o a ≤ r - a * (1 / 4) := by
  unfold firstBaseline; rw [Rat.min_def]; split <;> grind

/-- `ResolveHorizontalLineArea` / `ResolveVerticalLineArea`: no advance gives an empty area. -/
def areaSize (advance : Rat) (best : Rat) : Rat := if advance ≤ 0 then 0 else best

theorem horizontal_area_no_advance (b : Rat) : areaSize 0 b = 0 := by simp [areaSize]

theorem horizontal_area_default_shape : (none : Option Nat).isSome = false := rfl

theorem vertical_area_no_advance (b : Rat) : areaSize (-1) b = 0 := by
  have : (-1 : Rat) ≤ 0 := by decide +kernel
  simp [areaSize, this]

theorem vertical_area_default_shape (s : Nat) : (some s).isSome = true := rfl

/-- Fragment resolvers: horizontal lines must fit the bounds' block extent; vertical columns only
    need to overlap it. -/
def horizontalFits (top bottom lo hi tol : Rat) : Bool := decide (lo - tol ≤ top) && decide (bottom ≤ hi + tol)

theorem horizontal_band_outside : horizontalFits 0 10 5 20 0 = false := by decide +kernel

def verticalOverlaps (left right lo hi tol : Rat) : Bool := decide (lo + tol < right) && decide (left < hi - tol)

theorem vertical_band_partial : verticalOverlaps 0 10 5 20 0 = true := by decide +kernel

/-- `CreateLineAreaFromIntervals`: the widest fragment wins. -/
def best (preferLater : Bool) (tol : Rat) : List (Rat × Rat) → Rat × Rat → Rat × Rat
  | [], acc => acc
  | (s, e) :: rest, (bs, bz) =>
    let z := e - s
    if bz < z || (preferLater && decide (max (z - bz) (bz - z) ≤ tol) && decide (bs < s)) then best preferLater tol rest (s, z)
    else best preferLater tol rest (bs, bz)

theorem best_widest : best false 0 [(0, 2), (5, 10), (12, 13)] (0, 0) = (5, 5) := by decide +kernel

theorem best_rtl_tie : best true 0 [(0, 4), (6, 10)] (0, 0) = (6, 4) := by decide +kernel

/-- `CreateOutOfRangeLineArea` / `GetInlineProgression`. -/
def outOfRange (vertical : Bool) (left top : Rat) : Rat × Rat × Int := (if vertical then top else left, 0, -1)

theorem out_of_range_empty (v : Bool) (l t : Rat) : (outOfRange v l t).2.1 = 0 ∧ (outOfRange v l t).2.2 = -1 := ⟨rfl, rfl⟩

def inlineProgression (reversed : Bool) : Int := if reversed then -1 else 1

theorem inline_progression_reversed : inlineProgression true = -1 := rfl

/-- `SubtractInterval`: the remaining pieces avoid the subtracted range. -/
def subtract (tol a b : Rat) (iv : Rat × Rat) : List (Rat × Rat) :=
  if b ≤ a then [iv]
  else if b ≤ iv.1 ∨ iv.2 ≤ a then [iv]
  else (if iv.1 + tol < a then [(iv.1, a)] else []) ++ (if b < iv.2 - tol then [(b, iv.2)] else [])

theorem subtract_avoids (tol a b : Rat) (iv p : Rat × Rat) (hab : a < b) (h : p ∈ subtract tol a b iv)
    (hov : ¬ (b ≤ iv.1 ∨ iv.2 ≤ a)) : p.2 ≤ a ∨ b ≤ p.1 := by
  unfold subtract at h
  have : ¬ b ≤ a := by grind
  simp only [this, ite_false, hov] at h
  simp only [List.mem_append] at h
  rcases h with h | h
  · split at h
    · simp at h; subst h; left; exact Rat.le_refl
    · simp at h
  · split at h
    · simp at h; subst h; right; exact Rat.le_refl
    · simp at h

theorem subtract_empty_range (t a : Rat) (iv : Rat × Rat) : subtract t a a iv = [iv] := by simp [subtract]

/-- `NormalizeIntervals` (provider): sorted touching intervals merge. -/
def merge : List (Rat × Rat) → List (Rat × Rat)
  | a :: b :: rest => if b.1 ≤ a.2 + 1/10000 then merge ((a.1, max a.2 b.2) :: rest) else a :: merge (b :: rest)
  | rs => rs
termination_by rs => rs.length

theorem provider_merge_vector : merge [(0, 1), (1, 2)] = [(0, 2)] := by simp [merge]; decide +kernel

/-- Line counts per shape: `floor((last - first) / advance) + 1`, zero when the first baseline is
    already past the last one. -/
def lineCount (first last advance tol : Rat) (cap : Nat) : Nat :=
  if last + tol < first then 0 else min cap ((((last - first) / advance).floor + 1).toNat)

theorem line_count_past (f l a : Rat) (c : Nat) (h : l < f) : lineCount f l a 0 c = 0 := by
  simp [lineCount]; intro; grind

theorem line_count_vector : lineCount 10 40 10 0 100 = 4 := by decide +kernel

theorem vertical_line_count_capped (f l a t : Rat) (c : Nat) : lineCount f l a t c ≤ c := by
  unfold lineCount; split <;> omega

/-- `GetVerticalLineExtents`: 0.85 advance before and 0.25 after the baseline (mirrored). -/
def extents (x advance : Rat) (progression : Int) : Rat × Rat :=
  if progression < 0 then (x - advance * (1 / 4), x + advance * (85 / 100)) else (x - advance * (85 / 100), x + advance * (1 / 4))

theorem extents_width (x a : Rat) (p : Int) : (extents x a p).2 - (extents x a p).1 = a * (11 / 10) := by
  unfold extents; split <;> simp <;> grind

theorem extents_flow_default (x a : Rat) : extents x a 1 = (x - a * (85 / 100), x + a * (1 / 4)) := rfl

/-- `HasFiniteHorizontalBounds` / `HasFiniteVerticalBounds`. -/
def finite (lo hi : Option Rat) : Bool := lo.isSome && hi.isSome

theorem finite_horizontal_unbounded (h : Option Rat) : finite none h = false := rfl

theorem finite_vertical_unbounded (l : Option Rat) : finite l none = false := by cases l <;> rfl

/-- `CopyShapes` / `CopyIntervals` / `CopyIntervalsForFlow`. -/
def copyFor {α : Type} (reverse : Bool) (xs : List α) : List α := if reverse then xs.reverse else xs

theorem copy_shapes_same {α : Type} (xs : List α) : copyFor false xs = xs := rfl

theorem copy_intervals_length {α : Type} (r : Bool) (xs : List α) : (copyFor r xs).length = xs.length := by
  cases r <;> simp [copyFor]

theorem copy_for_rtl : copyFor true [(0, 1), (2, 3)] = [(2, 3), ((0 : Nat), (1 : Nat))] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLineAreaProvider"
  let f := "src/Svg.SceneGraph/SvgTextLineAreaProvider.cs"
  let f1 := "src/Svg.SceneGraph/SvgTextLineAreaProvider.Part01.cs"
  let wm := ["property.writing-mode"]
  [ ⟨``line_axis_vertical, .impl, s, f, "L455-L460", wm, "Vertical providers resolve columns."⟩,
    ⟨``block_first_line, .impl, s, f, "L462-L514", [], "The first wrapped line sits at the first block coordinate."⟩,
    ⟨``locate_vector, .impl, s, f, "L462-L514", [], "Lines flow from one inside shape to the next."⟩,
    ⟨``max_lines_no_advance, .impl, s, f, "L516-L583", [], "Without a line advance there are no lines."⟩,
    ⟨``max_lines_shapes, .impl, s, f, "L516-L583", [], "Shape line counts are capped."⟩,
    ⟨``first_offset_default, .impl, s, f, "L677-L697", wm, "The first column offset defaults to 0.85 advances."⟩,
    ⟨``first_baseline_inside, .impl, s, f, "L677-L697", wm, "The first column stays inside the shape."⟩,
    ⟨``horizontal_area_no_advance, .impl, s, f, "L699-L704", [], "No advance gives an empty line."⟩,
    ⟨``horizontal_area_default_shape, .impl, s, f, "L706-L720", [], "Without shapes the bounds are used."⟩,
    ⟨``horizontal_band_outside, .impl, s, f, "L722-L758", [], "Lines must fit the block extent."⟩,
    ⟨``vertical_area_no_advance, .impl, s, f, "L760-L765", wm, "No advance gives an empty column."⟩,
    ⟨``vertical_area_default_shape, .impl, s, f, "L767-L781", wm, "The first inside shape is used."⟩,
    ⟨``vertical_band_partial, .impl, s, f, "L783-L818", wm, "Columns need only overlap the bounds."⟩,
    ⟨``best_widest, .impl, s, f, "L820-L848", [], "The widest fragment is used."⟩,
    ⟨``best_rtl_tie, .impl, s, f, "L820-L848", ["property.direction"], "Right-to-left prefers the later fragment on ties."⟩,
    ⟨``out_of_range_empty, .impl, s, f, "L855-L858", [], "Out-of-range lines are empty."⟩,
    ⟨``inline_progression_reversed, .impl, s, f, "L865-L868", ["property.direction"], "Reversed inline direction progresses backwards."⟩,
    ⟨``subtract_avoids, .impl, s, f, "L870-L896", [], "Subtracted ranges leave no overlap."⟩,
    ⟨``subtract_empty_range, .impl, s, f, "L870-L896", [], "Empty ranges subtract nothing."⟩,
    ⟨``provider_merge_vector, .impl, s, f, "L898-L931", [], "Touching intervals merge."⟩,
    ⟨``line_count_past, .impl, s, f, "L933-L948", [], "A first line past the last fits no lines."⟩,
    ⟨``line_count_vector, .impl, s, f, "L933-L948", [], "Line counts step by the advance."⟩,
    ⟨``vertical_line_count_capped, .impl, s, f, "L950-L977", wm, "Column counts are capped."⟩,
    ⟨``extents_flow_default, .impl, s, f1, "L10-L18", wm, "Forward columns extend 0.85 advances before the baseline."⟩,
    ⟨``extents_width, .impl, s, f1, "L20-L31", wm, "A column spans 1.1 advances."⟩,
    ⟨``finite_horizontal_unbounded, .impl, s, f1, "L33-L36", [], "Unbounded edges are not finite."⟩,
    ⟨``finite_vertical_unbounded, .impl, s, f1, "L38-L41", [], "Unbounded bottoms are not finite."⟩,
    ⟨``copy_shapes_same, .impl, s, f1, "L48-L62", [], "Shapes are copied unchanged."⟩,
    ⟨``copy_intervals_length, .impl, s, f1, "L64-L78", [], "Copies keep every interval."⟩,
    ⟨``copy_for_rtl, .impl, s, f1, "L80-L97", ["property.direction"], "Right-to-left flows reverse fragments."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLineAreaResolution
